import 'dart:async';
import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:path/path.dart' as p;
import 'package:pre_server/auth.dart';
import 'package:pre_server/config_writer.dart';
import 'package:pre_server/protocol.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/sync.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';

/// `POST /api/advanced` —— 需要二次输入管理员密码的高级操作。
///
/// 鉴权分两层：
/// 1. `/api/*` 中间件检查登录 token（普通 admin）；
/// 2. 这里的命令额外检查 `elevatedToken`，它只能用密码调 `reauth` 换取，
///    默认 10 分钟过期，并只存在内存里。
///
/// 支持的命令：
/// - `reauth`：密码换短期提权 token；
/// - `info`：读取 Minecraft 目录、coveredDirs、线程数和 HTTPS 状态；
/// - `add_covered_dir` / `remove_covered_dir`：维护 coveredDirs 并写回 config.toml；
/// - `set_minecraft_dir`：修改 Minecraft 目录并写回 config.toml；
/// - `copy_from`：按当前配置执行一次扫描，生成新版本；
/// - `lock`：立即作废提权 token。
Future<Response> onRequest(RequestContext context) =>
    handleWire(() => _handle(context));

/// 配置写入和 copyFrom 串行执行，避免两个高级操作同时改 config/索引。
Future<void> _tail = Future<void>.value();

Future<T> _serialized<T>(Future<T> Function() action) {
  final previous = _tail;
  final gate = Completer<void>();
  _tail = gate.future;
  return previous.then((_) => action()).whenComplete(gate.complete);
}

Future<Response> _handle(RequestContext context) async {
  final request = await WireRequest.read(context);
  final serverContext = context.read<ServerContext>();

  switch (request.command) {
    case WireCommand.advancedReauth:
      return _reauth(request, serverContext);
    case WireCommand.advancedInfo:
      _requireElevation(request, serverContext);
      return _info(serverContext);
    case WireCommand.advancedAddCoveredDir:
      _requireElevation(request, serverContext);
      return _addCoveredDir(request, serverContext);
    case WireCommand.advancedRemoveCoveredDir:
      _requireElevation(request, serverContext);
      return _removeCoveredDir(request, serverContext);
    case WireCommand.advancedSetMinecraftDir:
      _requireElevation(request, serverContext);
      return _setMinecraftDir(request, serverContext);
    case WireCommand.advancedCopyFrom:
      _requireElevation(request, serverContext);
      return _copyFrom(request, serverContext);
    case WireCommand.advancedLock:
      return _lock(request, serverContext);
    default:
      throw WireException.invalidCommand('Unknown command: ${request.command}');
  }
}

Response _reauth(WireRequest request, ServerContext context) {
  final password = request.requiredString(WireKey.password);
  if (password != context.config[WireConfig.password]) {
    throw WireException(
      HttpStatus.unauthorized,
      WireError.invalidCredentials,
      'Invalid credentials.',
    );
  }

  final now = DateTime.now().toUtc();
  context.elevationTokens.removeWhere(
    (_, expiresAt) => !expiresAt.isAfter(now),
  );

  final token = generateToken();
  final expiresAt = now.add(const Duration(minutes: 10));
  context.elevationTokens[token] = expiresAt;
  return wireOk({
    WireKey.elevatedToken: token,
    WireKey.elevationExpiresAt: expiresAt.toIso8601String(),
  });
}

Response _info(ServerContext context) {
  final indexer = context.data['indexer'] as IndexerDatabase?;
  return wireOk({
    WireKey.minecraftDir: context.config[WireConfig.minecraftDir],
    WireKey.coveredDirs: _coveredDirs(context),
    WireKey.copyThreadCount: context.config[WireConfig.copyThreadCount] ?? 4,
    WireKey.httpsEnabled: _httpsEnabled(context.config),
    WireKey.currentVersion: indexer?.currentVersion ?? '',
  });
}

Future<Response> _addCoveredDir(
  WireRequest request,
  ServerContext context,
) async {
  final dir = _normalizeCoveredDir(
    request.requiredString(WireKey.coveredDir),
  );
  final current = _coveredDirs(context);
  if (current.contains(dir)) {
    return wireOk({WireKey.coveredDirs: current, WireKey.created: false});
  }

  _requireMinecraftSubdirectory(context, dir);

  final next = [...current, dir];
  await _serialized(() async {
    await updateConfigFile(
      path: _configPath(context),
      coveredDirs: next,
    );
    context.config[WireConfig.coveredDirs] = next;
  });
  return wireOk({WireKey.coveredDirs: next, WireKey.created: true});
}

Future<Response> _removeCoveredDir(
  WireRequest request,
  ServerContext context,
) async {
  final dir = _normalizeCoveredDir(
    request.requiredString(WireKey.coveredDir),
  );
  final current = _coveredDirs(context);
  if (!current.contains(dir)) {
    throw WireException.notFound('Covered directory not found: $dir');
  }
  if (current.length <= 1) {
    throw WireException.invalidArgument(
      'Keep at least one covered directory.',
    );
  }

  final next = [
    for (final item in current)
      if (item != dir) item,
  ];
  await _serialized(() async {
    await updateConfigFile(
      path: _configPath(context),
      coveredDirs: next,
    );
    context.config[WireConfig.coveredDirs] = next;
  });
  return wireOk({WireKey.coveredDirs: next});
}

Future<Response> _setMinecraftDir(
  WireRequest request,
  ServerContext context,
) async {
  final value = _normalizeMinecraftDir(
    request.requiredString(WireKey.minecraftDir),
  );
  if (!Directory(value).existsSync()) {
    throw WireException.invalidArgument(
      'Minecraft directory not found: $value',
    );
  }

  await _serialized(() async {
    await updateConfigFile(
      path: _configPath(context),
      minecraftDir: value,
    );
    context.config[WireConfig.minecraftDir] = value;
  });
  return wireOk({WireKey.minecraftDir: value});
}

Future<Response> _copyFrom(
  WireRequest request,
  ServerContext context,
) async {
  final blob = context.data['blob'];
  final indexer = context.data['indexer'];
  if (blob is! BlobStore || indexer is! IndexerDatabase) {
    throw WireException(
      HttpStatus.internalServerError,
      WireError.notConfigured,
      'Blob store or indexer is not available.',
    );
  }

  final minecraftDir = context.config[WireConfig.minecraftDir];
  if (minecraftDir is! String || !Directory(minecraftDir).existsSync()) {
    throw WireException.invalidArgument(
      'Minecraft directory not found: $minecraftDir',
    );
  }
  if (_coveredDirs(context).isEmpty) {
    throw WireException.invalidArgument(
      'Add at least one covered directory first.',
    );
  }

  final version =
      request.optionalString(WireKey.version) ??
      'copy-${DateTime.now().toIso8601String()}';
  final created = await _serialized(
    () => copyFrom(
      store: blob,
      indexer: indexer,
      config: context.config,
      version: version,
    ),
  );
  return wireOk({WireKey.version: version, WireKey.created: created});
}

Response _lock(WireRequest request, ServerContext context) {
  final token = request.optionalString(WireKey.elevatedToken);
  if (token != null) {
    context.elevationTokens.remove(token);
  }
  return wireOk(const <String, Object?>{});
}

/// 校验提权 token；过期或缺失统一回 401 `reauth_required`。
void _requireElevation(WireRequest request, ServerContext context) {
  final token = request.optionalString(WireKey.elevatedToken);
  if (token == null) {
    throw WireException(
      HttpStatus.unauthorized,
      WireError.reauthRequired,
      'Re-authentication required.',
    );
  }
  final expiresAt = context.elevationTokens[token];
  if (expiresAt == null || !expiresAt.isAfter(DateTime.now())) {
    context.elevationTokens.remove(token);
    throw WireException(
      HttpStatus.unauthorized,
      WireError.reauthRequired,
      'Re-authentication required.',
    );
  }
}

List<String> _coveredDirs(ServerContext context) {
  final value = context.config[WireConfig.coveredDirs];
  if (value is! List) {
    return const [];
  }
  return [
    for (final item in value)
      if (item is String) item,
  ];
}

String _normalizeCoveredDir(String raw) {
  try {
    return normalizeCoveredDir(raw);
  } on FormatException catch (error) {
    throw WireException.invalidArgument(error.message);
  }
}

String _normalizeMinecraftDir(String raw) {
  try {
    return normalizeMinecraftDir(raw);
  } on FormatException catch (error) {
    throw WireException.invalidArgument(error.message);
  }
}

void _requireMinecraftSubdirectory(ServerContext context, String dir) {
  final minecraftDir = context.config[WireConfig.minecraftDir];
  if (minecraftDir is! String || minecraftDir.trim().isEmpty) {
    throw WireException(
      HttpStatus.internalServerError,
      WireError.notConfigured,
      'minecraftDir is not configured.',
    );
  }
  final target = p.joinAll([minecraftDir, ...dir.split('/')]);
  if (!Directory(target).existsSync()) {
    throw WireException.invalidArgument(
      'Directory not found under minecraftDir: $dir',
    );
  }
}

String _configPath(ServerContext context) {
  final value = context.data['configPath'];
  return value is String && value.isNotEmpty ? value : defaultConfigPath;
}

bool _httpsEnabled(Map<String, dynamic> config) {
  final section = config[WireConfig.https];
  return section is Map && section[WireConfig.enabled] == true;
}
