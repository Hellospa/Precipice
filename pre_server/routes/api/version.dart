import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/protocol.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/sync.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';

/// `POST /api/version` —— 版本树查询与快照操作。
///
/// 请求（参数一律平铺，版本字段四个端都叫 `version`）：
///
/// - `{"command": "list"}`
/// - `{"command": "copy_to_base", "version": "v1"}`（省略 version 时自动命名）
/// - `{"command": "push_to_mc_server", "version": "v1"}`
///
/// 响应 `data`：
///
/// - `list`：`{"versions": [{"version": ..., "description": ...,
///   "childVersions": [...], "timestamp": ...}]}`
/// - `copy_to_base`：`{"version": ..., "created": true|false}`
/// - `push_to_mc_server`：`{"version": ...}`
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
