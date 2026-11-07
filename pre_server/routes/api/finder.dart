import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/file_update.dart';
import 'package:pre_server/protocol.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';

/// `POST /api/finder` —— 目录列举与任务上传。
///
/// 请求（两个命令共用 `command` / `version` 两个键，参数一律平铺）：
///
/// - 列举：`{"command": "list",   "version": "v1", "path": "mods"}`
/// - 上传：`{"command": "update", "version": "v1", "tasks": [0, 1, ...]}`
///
/// 响应 `data`：
///
/// - 列举：`{"version": ..., "path": ..., "defaultSyncMode": "must",
///   "elements": [{"name": ..., "isDirectory": ..., "syncMode": ...}]}`
/// - 上传：`{"version": ...}`
Future<Response> onRequest(RequestContext context) =>
    handleWire(() => _handle(context));

Future<Response> _handle(RequestContext context) async {
  final request = await WireRequest.read(context);
  switch (request.command) {
    case WireCommand.fileList:
      return _list(request);
    case WireCommand.fileUpdate:
      return _update(request);
    default:
      throw WireException.invalidCommand('Unknown command: ${request.command}');
  }
}

/// 列出 [WireKey.path] 目录下的直接子项。
/// 路径是版本内的虚拟路径（'' 或 '/' 为根），文件夹从索引路径推导。
Response _list(WireRequest request) {
  final serverContext = request.context.read<ServerContext>();
  final indexer = serverContext.data['indexer'] as IndexerDatabase;
  final versionName = resolveVersion(indexer, request.requestedVersion);
  final dirPath = requireVirtualPath(
    request.optionalString(WireKey.path) ?? '',
  );

  final children = indexer.listDirectory(versionName, dirPath);
  if (children.isEmpty) {
    throw WireException.notFound('Directory not found: "$dirPath"');
  }

  // 同步模式全部来自索引库：每个文件一行 sync_mode，文件夹用全局默认模式。
  final defaultMode = indexer.defaultSyncMode;
  final modes = indexer.syncModes(versionName);
  final prefix = dirPath.isEmpty ? '' : '$dirPath/';

  final elements = [
    for (final (name, isDirectory) in children)
      {
        WireKey.name: name,
        WireKey.isDirectory: isDirectory,
        WireKey.syncMode: isDirectory
            ? defaultMode.name
            : (modes['$prefix$name'] ?? defaultMode).name,
      },
  ];

  return wireOk({
    WireKey.version: versionName,
    WireKey.path: dirPath,
    WireKey.defaultSyncMode: defaultMode.name,
    WireKey.elements: elements,
  });
}

/// 把 [WireKey.tasks] 应用到 [WireKey.version] 的快照（写 blob + 改索引），
/// 不触碰实体文件。
Response _update(WireRequest request) {
  final serverContext = request.context.read<ServerContext>();
  final indexer = serverContext.data['indexer'] as IndexerDatabase;
  final blob = serverContext.data['blob'] as BlobStore;
  final versionName = resolveVersion(indexer, request.requestedVersion);
  final tasks = decodeTasks(request.requiredBytes(WireKey.tasks));

  applyFileTasks(
    blob: blob,
    indexer: indexer,
    version: versionName,
    tasks: tasks,
  );
  return wireOk({WireKey.version: versionName});
}
