import 'dart:convert';
import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/server_logger.dart';
import 'package:pre_server/sync.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';

ServerContext globalContext = ServerContext();

/// 当前 HTTP 服务器实例，关闭流程结束时用于停止监听。
HttpServer? _httpServer;

/// pcli 控制通道（IPC）：仅当由 pcli 启动（环境变量 PCLI_CONTROL=1）时启用。
/// 只监听本机回环地址，并通过随机令牌认证，其他进程无法直接触发。
HttpServer? _controlServer;
String _controlToken = '';

/// 防止关闭流程被多次触发（stdin 命令与信号可能同时到达）。
bool _shuttingDown = false;

Future<void> init(InternetAddress address, int port) async {
  IndexerDatabase indexer;
  final blobStore = BlobStore('base');
  final config = loadConfig();
  if (!checkBaseInitialized()) {
    indexer = IndexerDatabase('base')..init();
    final date = DateTime.now();
    await copyFrom(
      store: blobStore,
      indexer: indexer,
      config: config,
      version: 'copy-${date.toIso8601String()}',
    );
    indexer.currentVersion = 'copy-${date.toIso8601String()}';
  } else {
    indexer = IndexerDatabase('base')..open();
  }
  globalContext
    ..config = config
    ..addData('syncManager', SyncModeManager())
    ..addData('blob', blobStore)
    ..addData('indexer', indexer);
  serverLogger.log('server initialized on port $port');
  _watchSignals();
  await _startControlChannel();
}

Future<HttpServer> run(
  Handler handler,
  InternetAddress address,
  int port,
) async {
  final serverHandler = handler.use(
    provider<ServerContext>((_) => globalContext),
  );
  final server = await serve(serverHandler, address, port);
  _httpServer = server;
  return server;
}

/// 监听 SIGINT / SIGTERM（Ctrl+C 或 kill），触发优雅关闭。
void _watchSignals() {
  final signals = <ProcessSignal>[ProcessSignal.sigint];
  if (!Platform.isWindows) {
    // Windows 不支持 SIGTERM，监听会抛出 SignalException。
    signals.add(ProcessSignal.sigterm);
  }
  for (final signal in signals) {
    try {
      signal.watch().listen(
        (_) {
          print('[server] received $signal, shutting down');
          _shutdown();
        },
        onError: (Object error) {
          serverLogger.insideLog('signal listener failed', error: error);
        },
      );
    } catch (_) {
      // 当前平台不支持该信号时忽略。
    }
  }
}

/// 启动 pcli 控制服务（进程间通信）。
/// 端口和令牌由 pcli 通过环境变量传入：
/// - PCLI_CONTROL_PORT   控制服务监听的回环端口（缺失则独立运行，不启动控制通道）
/// - PCLI_CONTROL_TOKEN  关闭指令的认证令牌
/// 接口：
/// - GET /health    探活
/// - POST /shutdown 触发优雅关闭（需 x-pcli-token 请求头）
Future<void> _startControlChannel() async {
  final portText = Platform.environment['PCLI_CONTROL_PORT'];
  if (portText == null || portText.isEmpty) return;
  final port = int.tryParse(portText);
  if (port == null) {
    throw StateError('Invalid PCLI_CONTROL_PORT: $portText');
  }
  _controlToken = Platform.environment['PCLI_CONTROL_TOKEN'] ?? '';
  if (_controlToken.isEmpty) {
    throw StateError('PCLI_CONTROL_TOKEN is required');
  }
  _controlServer = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  _controlServer!.listen((request) async {
    if (request.uri.path == '/health') {
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write('{"ok":true}');
      await request.response.close();
      return;
    }
    if (request.uri.path == '/shutdown' && request.method == 'POST') {
      if (request.headers.value('x-pcli-token') != _controlToken) {
        request.response.statusCode = HttpStatus.forbidden;
        await request.response.close();
        return;
      }
      request.response.statusCode = HttpStatus.ok;
      await request.response.close();
      await _shutdown();
      return;
    }
    request.response.statusCode = HttpStatus.notFound;
    await request.response.close();
  });
}

/// 关闭钩子：pcli 执行 exit（或 Ctrl+C）时，服务器会先运行这里的代码，
/// 然后关闭 HTTP 服务并退出进程。需要收尾的逻辑写在这里。
Future<void> onShutdown(ServerContext context) async {
  // 示例清理逻辑，按需修改/补充：
  // 1. 关闭索引数据库。
  final indexer = context.data['indexer'] as IndexerDatabase?;
  if (indexer != null) {
    await File(
      'base/indexer/versions.json',
    ).writeAsString(jsonEncode(indexer.versionData));
    indexer.close();
  }

  // 2. 刷新并关闭日志文件。
  serverLogger.close();
  // 3. 保存状态、释放其他资源等...
  print('[server] shutdown hook finished');
}

/// 执行关闭流程：运行 [onShutdown] 钩子 -> 关闭 HTTP 服务 -> 退出进程。
Future<void> _shutdown() async {
  if (_shuttingDown) return;
  _shuttingDown = true;
  print('[server] shutting down...');
  serverLogger.log('server shutting down');
  try {
    await onShutdown(globalContext);
  } catch (error, stackTrace) {
    serverLogger.insideLog(
      'shutdown hook failed',
      error: error,
      stackTrace: stackTrace,
    );
  }
  await _httpServer?.close();
  await _controlServer?.close(force: true);
  print('[server] bye');
  exit(0);
}

bool checkBaseInitialized() {
  final result =
      File('base/indexer/indexer.db').existsSync() &&
      Directory('base/blob').existsSync();
  return result;
}
