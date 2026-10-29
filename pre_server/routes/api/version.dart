import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/protocol.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/sync.dart';
import 'package:pre_server/version_compare.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';

/// `POST /api/version` —— 版本树查询与快照操作。
///
/// 请求（参数一律平铺，版本字段四个端都叫 `version`）：
///
/// - `{"command": "list"}`
/// - `{"command": "copy_to_base", "version": "v1"}`（省略 version 时自动命名）
/// - `{"command": "push_to_mc_server", "version": "v1"}`
/// - `{"command": "diff", "version": "v2", "baseVersion": "v1"}`
///   （两个都省略时都取当前版本，等于"自己和自己比"）
///
/// 响应 `data`：
///
/// - `list`：`{"versions": [{"version": ..., "description": ...,
///   "childVersions": [...], "timestamp": ...}]}`
/// - `copy_to_base`：`{"version": ..., "created": true|false}`
/// - `push_to_mc_server`：`{"version": ...}`
/// - `diff`：`{"version": ..., "baseVersion": ..., "counts": {...},
///   "operations": [...]}`（形状见 `share/lib/wire.dart` 的"对比结果"）
Future<Response> onRequest(RequestContext context) =>
    handleWire(() => _handle(context));

Future<Response> _handle(RequestContext context) async {
  final request = await WireRequest.read(context);
  final serverContext = request.context.read<ServerContext>();

  switch (request.command) {
    case WireCommand.versionList:
      return _list(serverContext);
    case WireCommand.versionCopyToBase:
      return _copyToBase(request, serverContext);
    case WireCommand.versionPushToMcServer:
      return _pushToMcServer(request, serverContext);
    case WireCommand.versionDiff:
      return _diff(request, serverContext);
    default:
      throw WireException.invalidCommand('Unknown command: ${request.command}');
  }
}

Response _list(ServerContext context) {
  final indexer = context.data['indexer'] as IndexerDatabase;
  return wireOk({
    WireKey.versions: [
      for (final version in indexer.versionData) version.toJson(),
    ],
  });
}

Future<Response> _copyToBase(
  WireRequest request,
  ServerContext context,
) async {
  final version =
      request.optionalString(WireKey.version) ??
      'copy-${DateTime.now().toIso8601String()}';
  final created = await copyFrom(
    store: context.data['blob'] as BlobStore,
    indexer: context.data['indexer'] as IndexerDatabase,
    config: context.config,
    version: version,
  );
  return wireOk({WireKey.version: version, WireKey.created: created});
}

Future<Response> _pushToMcServer(
  WireRequest request,
  ServerContext context,
) async {
  final version = request.requiredString(WireKey.version);
  await copyTo(
    store: context.data['blob'] as BlobStore,
    indexer: context.data['indexer'] as IndexerDatabase,
    version: version,
    deleteMissing: true,
    config: context.config,
  );
  return wireOk({WireKey.version: version});
}

/// 对比两个版本：把 `baseVersion` 变成 `version` 要做哪些操作。
///
/// 两个版本都必须有索引行 —— 拿"空版本"当基线没有意义（那等于"全都要新增"），
/// 那种情况用 `/download/compare` 传空 `clientHashs` 表达更直接。
///
/// 省略 `baseVersion` 时用当前版本（最常见的用法：新版本 vs 现在这一版）。
Response _diff(WireRequest request, ServerContext context) {
  final indexer = context.data['indexer'] as IndexerDatabase;
  final version = resolveVersion(indexer, request.requestedVersion);
  if (indexer.listFiles(version).isEmpty) {
    throw WireException.notFound('Version not found: $version');
  }

  final baseVersion =
      request.optionalString(WireKey.baseVersion) ??
      resolveVersion(indexer, null);
  if (indexer.listFiles(baseVersion).isEmpty) {
    throw WireException.notFound('Base version not found: $baseVersion');
  }

  return wireOk(
    compareVersions(
      indexer: indexer,
      version: version,
      baseVersion: baseVersion,
    ).toJson(),
  );
}
