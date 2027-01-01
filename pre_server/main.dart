import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/buffer_store.dart';
import 'package:pre_server/download_monitor.dart';
import 'package:pre_server/download_store.dart';
import 'package:pre_server/https_config.dart';
import 'package:pre_server/job_handlers.dart';
import 'package:pre_server/job_manager.dart';
import 'package:pre_server/job_store.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/server_logger.dart';
import 'package:pre_server/sync.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';

ServerContext globalContext = ServerContext();

/// 当前 HTTP(S) 服务器实例，关闭流程结束时用于停止监听。
HttpServer? _httpServer;

/// config.toml 里的 `[https]` 配置；null 表示按 HTTP 监听（默认）。
HttpsConfig? _https;

/// 由 [_https] 构造的 TLS 上下文，非空时 `serve` 会用 HTTPS 监听。
SecurityContext? _securityContext;

/// pcli 控制通道（IPC）：仅当由 pcli 启动（环境变量 PCLI_CONTROL=1）时启用。
/// 只监听本机回环地址，并通过随机令牌认证，其他进程无法直接触发。
HttpServer? _controlServer;
String _controlToken = '';

/// 防止关闭流程被多次触发（stdin 命令与信号可能同时到达）。
bool _shuttingDown = false;

Future<void> init(InternetAddress address, int port) async {
  globalContext.startedAt = DateTime.now();
  IndexerDatabase indexer;
  final blobStore = BlobStore('base')..cleanupTemporaryFiles();
  // 下载历史：按天累计次数和流量；进行中的下载只存在内存里。
  final downloadStore = DownloadStore('base')..open();
  final downloadMonitor = DownloadMonitor(store: downloadStore);
  final config = await loadConfig(context: globalContext);
  // 先校验并加载 TLS 配置：配错了就在碰 base/ 里的数据之前失败。
  _https = HttpsConfig.fromConfig(config);
  _securityContext = _https?.toSecurityContext();
  if (!checkBaseInitialized()) {
    indexer = IndexerDatabase('base')..init();
    // 首次启动可能还没有 config.toml：loadConfig 补出来的默认配置里
    // minecraftDir 是空的，没有可扫的目录就先不建版本，等配置好再走 copy_from。
    if (_hasMinecraftDir(config)) {
      final date = DateTime.now();
      final version = indexer.newVersionId();
      final name = indexer.newVersionName(
        'copy-${date.toIso8601String()}',
      );
      final created = await copyFrom(
        store: blobStore,
        indexer: indexer,
        config: config,
        version: version,
        name: name,
      );
      if (created) {
        indexer
          ..currentVersion = version
          // copyFrom 内部写盘时 current 还没定，这里补一次，免得首次初始化
          // 留下空 current。
          ..saveVersionData();
      }
    }
  } else {
    indexer = IndexerDatabase('base')..open();
  }
  // 上传缓冲区与版本索引共用同一个 SQLite 连接：发布事务可以把
  // 「写索引 + 写版本树 + 清缓冲区」原子提交。旧 buffer.db 会在打开时迁入。
  final bufferStore = BufferStore.fromIndexer(indexer)..open();
  globalContext
    ..config = config
    ..addData('blob', blobStore)
    ..addData('buffer', bufferStore)
    ..addData('downloads', downloadMonitor)
    ..addData('indexer', indexer);
  // 后台任务：先把未完成任务标成中断，再挂上 copy_from / publish / push 的
  // 处理器。任务状态落在 base/indexer/jobs.db，跨重启仍可查询。
  final jobStore = JobStore('base')..open();
  final jobs = JobManager(jobStore)..recoverInterrupted();
  registerDefaultJobHandlers(jobs, globalContext);
  globalContext.addData('jobs', jobs);
  serverLogger.log(
    'server initialized on port $port (${_https == null ? 'http' : 'https'})',
  );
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
  // securityContext 非空时，dart_frog 的 serve 会调用 HttpServer.bindSecure，
  // 同一个端口直接说 HTTPS；为空则保持原来的 HTTP 行为。
  final server = await serve(
    serverHandler,
    address,
    port,
    securityContext: _securityContext,
  );
  _httpServer = server;
  serverLogger.log(
    '${_https == null ? 'HTTP' : 'HTTPS'} listening on port ${server.port}',
  );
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
/// 端口和令牌由 pcli 通过环境变量传入（名字见 `WireControl`）：
/// - PCLI_CONTROL_PORT   控制服务监听的回环端口（缺失则独立运行，不启动控制通道）
/// - PCLI_CONTROL_TOKEN  关闭指令的认证令牌
/// 接口（路径见 `WireEndpoint`）：
/// - GET /health    探活
/// - POST /shutdown 触发优雅关闭（需 `Authorization: Bearer <token>`）
Future<void> _startControlChannel() async {
  final portText = Platform.environment[WireControl.portEnv];
  if (portText == null || portText.isEmpty) return;
  final port = int.tryParse(portText);
  if (port == null) {
    throw StateError('Invalid ${WireControl.portEnv}: $portText');
  }
  _controlToken = Platform.environment[WireControl.tokenEnv] ?? '';
  if (_controlToken.isEmpty) {
    throw StateError('${WireControl.tokenEnv} is required');
  }
  _controlServer = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  _controlServer!.listen((request) async {
    if (request.uri.path == WireEndpoint.health) {
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write('{"${WireKey.ok}":true}');
      await request.response.close();
      return;
    }
    if (request.uri.path == WireEndpoint.shutdown && request.method == 'POST') {
      if (_bearerOf(request) != _controlToken) {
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

/// 取 `Authorization: Bearer <token>` 里的 token（控制通道与业务接口同一个方案）。
String? _bearerOf(HttpRequest request) {
  final raw = request.headers.value(Wire.authHeader);
  if (raw == null) {
    return null;
  }
  final value = raw.trim();
  final scheme = Wire.authScheme.toLowerCase();
  if (!value.toLowerCase().startsWith(scheme)) {
    return null;
  }
  final token = value.substring(scheme.length).trim();
  return token.isEmpty ? null : token;
}

/// 关闭钩子：pcli 执行 exit（或 Ctrl+C）时，服务器会先运行这里的代码，
/// 然后关闭 HTTP 服务并退出进程。需要收尾的逻辑写在这里。
Future<void> onShutdown(ServerContext context) async {
  // 0. 未完成的后台任务记为中断，关闭任务库；放最前面，避免任务继续写索引。
  final jobs = context.data['jobs'] as JobManager?;
  jobs?.shutdown();

  // 1. 保存版本树记录并关闭索引数据库。
  //    写盘形状交给 IndexerDatabase（读写的唯一实现），这里不再自己拼 JSON——
  //    以前这里写裸数组，而加载端要求 {versions, current}，关服一次就把 current 弄丢。
  final indexer = context.data['indexer'] as IndexerDatabase?;
  if (indexer != null) {
    indexer
      ..saveVersionData()
      ..close();
  }

  // 2. 关闭上传缓冲区（未发布的改动留在 buffer.db 里，下次启动还能继续发布）。
  final buffer = context.data['buffer'] as BufferStore?;
  buffer?.close();

  // 2.5 关闭下载统计库；进行中的下载记录随进程结束自然消失。
  final downloads = context.data['downloads'] as DownloadMonitor?;
  downloads?.close();

  // 3. 刷新并关闭日志文件。
  serverLogger.close();
  // 4. 保存状态、释放其他资源等...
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

/// config 里的 `minecraftDir` 是否指向一个真实存在的目录。
///
/// 首次启动生成的默认配置里这一项是空串，空目录不能扫（`copyFrom` 会报错），
/// 所以建初始版本前先确认一下。
bool _hasMinecraftDir(Map<String, dynamic> config) {
  final value = config[WireConfig.minecraftDir];
  return value is String && value.isNotEmpty && Directory(value).existsSync();
}
