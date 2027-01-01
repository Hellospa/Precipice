import 'dart:async';
import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:path/path.dart' as p;
import 'package:pre_server/auth.dart';
import 'package:pre_server/config_writer.dart';
import 'package:pre_server/covered_dirs.dart';
import 'package:pre_server/job_guard.dart';
import 'package:pre_server/job_manager.dart';
import 'package:pre_server/protocol.dart';
import 'package:pre_server/server_context.dart';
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
/// - `scan_covered_dirs`：扫描 Minecraft 目录，给出建议同步的目录和模式；
/// - `set_password`：改管理员密码并写回 config.toml（现有凭据全部作废）；
/// - `complete_setup`：首次配置做完，之后登录不再引导配置；
/// - `copy_from`：入队后台任务（HTTP 202 + `{job}`），任务完成后 result 是
///   `{version, created}`；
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
    case WireCommand.advancedScanCoveredDirs:
      _requireElevation(request, serverContext);
      return _scanCoveredDirs(request, serverContext);
    case WireCommand.advancedSetPassword:
      _requireElevation(request, serverContext);
      return _setPassword(request, serverContext);
    case WireCommand.advancedCompleteSetup:
      _requireElevation(request, serverContext);
      return _completeSetup(serverContext);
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
    WireKey.passwordIsDefault: context.passwordIsDefault,
    WireKey.currentVersion: indexer?.currentVersion ?? '',
    WireKey.currentVersionName: indexer?.currentVersionName ?? '',
  });
}

Future<Response> _addCoveredDir(
  WireRequest request,
  ServerContext context,
) async {
  ensureNoActiveJob(context);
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
    await writeConfig(
      {WireConfig.coveredDirs: next},
      path: configPathOf(context),
    );
    context.config[WireConfig.coveredDirs] = next;
  });
  return wireOk({WireKey.coveredDirs: next, WireKey.created: true});
}

Future<Response> _removeCoveredDir(
  WireRequest request,
  ServerContext context,
) async {
  ensureNoActiveJob(context);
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
    await writeConfig(
      {WireConfig.coveredDirs: next},
      path: configPathOf(context),
    );
    context.config[WireConfig.coveredDirs] = next;
  });
  return wireOk({WireKey.coveredDirs: next});
}

Future<Response> _setMinecraftDir(
  WireRequest request,
  ServerContext context,
) async {
  ensureNoActiveJob(context);
  final value = _normalizeMinecraftDir(
    request.requiredString(WireKey.minecraftDir),
  );
  if (!Directory(value).existsSync()) {
    throw WireException.invalidArgument(
      'Minecraft directory not found: $value',
    );
  }

  await _serialized(() async {
    await writeConfig(
      {WireConfig.minecraftDir: value},
      path: configPathOf(context),
    );
    context.config[WireConfig.minecraftDir] = value;
  });
  return wireOk({WireKey.minecraftDir: value});
}

/// 扫描 Minecraft 目录，返回建议同步的目录和模式。
///
/// 请求里带 `minecraftDir` 就扫那个（首次配置时刚填完、还没保存），否则扫
/// `config.toml` 里已经配好的目录。返回 `{相对路径: "must"/"optional"}`。
Response _scanCoveredDirs(
  WireRequest request,
  ServerContext context,
) {
  final configured = context.config[WireConfig.minecraftDir];
  final target =
      request.optionalString(WireKey.minecraftDir) ??
      (configured is String ? configured : '');
  final dir = target.trim();
  if (dir.isEmpty) {
    throw WireException.invalidArgument(
      'Set minecraftDir before scanning covered directories.',
    );
  }

  final Map<String, SyncMode> candidates;
  try {
    candidates = scanPossibleCoveredDirs(dir);
  } on FormatException catch (error) {
    throw WireException.invalidArgument(error.message);
  }
  return wireOk({
    WireKey.possibleCoveredDirs: {
      for (final entry in candidates.entries) entry.key: entry.value.name,
    },
  });
}

/// 改管理员密码：写回 `config.toml`，并让现有登录/提权 token 全部作废。
///
/// 密码只存在配置文件里（服务端不落库），所以这里必须真的改文件；改完客户端
/// 得用新密码重新登录，旧的 `allowedTokens` 一律不认。
Future<Response> _setPassword(
  WireRequest request,
  ServerContext context,
) async {
  ensureNoActiveJob(context);
  final password = request.requiredString(WireKey.password);
  if (password.length < 8) {
    throw WireException.invalidArgument(
      'Password must be at least 8 characters.',
    );
  }

  await _serialized(() async {
    await writeConfig(
      {WireConfig.password: password, WireConfig.passwordChanged: true},
      path: configPathOf(context),
      comments: {
        WireConfig.password: '管理密码：UI 登录和高级操作二次验证都用它。',
      },
    );
    context.config[WireConfig.password] = password;
    context.config[WireConfig.passwordChanged] = true;
  });

  context.allowedTokens.clear();
  context.elevationTokens.clear();
  return wireOk(const <String, Object?>{});
}

/// 首次配置做完：把 `initialized` 翻成 true，之后登录不再引导首次配置。
///
/// 只是内存状态 —— 配置文件已经在磁盘上了，下次启动时 `loadConfig` 自然会
/// 认为配置是现成的。要求 `minecraftDir` 已经设好，避免点“完成”却没配目录。
Response _completeSetup(ServerContext context) {
  final minecraftDir = context.config[WireConfig.minecraftDir];
  if (minecraftDir is! String || minecraftDir.trim().isEmpty) {
    throw WireException.invalidArgument(
      'Set minecraftDir before completing the setup.',
    );
  }
  context.initialized = true;
  return wireOk(const <String, Object?>{});
}

Future<Response> _copyFrom(
  WireRequest request,
  ServerContext context,
) async {
  ensureNoActiveJob(context);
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

  final name =
      request.optionalString(WireKey.name) ??
      indexer.newVersionName('copy-${DateTime.now().toIso8601String()}');
  final version = indexer.newVersionId();
  final jobs = context.data['jobs'] as JobManager;
  final job = jobs.enqueue(
    WireJobType.copyFrom,
    {WireKey.version: version, WireKey.name: name},
  );
  return wireOk(
    {WireKey.job: job.toJson()},
    statusCode: HttpStatus.accepted,
  );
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

bool _httpsEnabled(Map<String, dynamic> config) {
  final section = config[WireConfig.https];
  return section is Map && section[WireConfig.enabled] == true;
}
