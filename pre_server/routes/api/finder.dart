import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/file_update.dart';
import 'package:pre_server/job_guard.dart';
import 'package:pre_server/protocol.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/text_file.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';

/// `POST /api/finder` —— 目录列举、文件读取与任务上传。
///
/// 请求（命令共用 `command` / `version` 两个键，参数一律平铺）：
///
/// - 列举：`{"command": "list",   "version": "v1", "path": "mods"}`
/// - 读取：`{"command": "read",   "version": "v1", "path": "config/a.toml"}`
/// - 上传：`{"command": "update", "version": "v1", "tasks": [0, 1, ...]}`
///
/// 响应 `data`：
///
/// - 列举：`{"version": ..., "path": ..., "defaultSyncMode": "must",
///   "elements": [{"name": ..., "isDirectory": ..., "syncMode": ...}]}`
/// - 读取：`{"version": ..., "path": ..., "size": ..., "binary": ...,
///   "tooLarge": ..., "content": ...}`；`binary` / `tooLarge` 时不返回 `content`
/// - 上传：`{"version": ...}`；这里返回的是**新版本**的名字
Future<Response> onRequest(RequestContext context) =>
    handleWire(() => _handle(context));

Future<Response> _handle(RequestContext context) async {
  final request = await WireRequest.read(context);
  switch (request.command) {
    case WireCommand.fileList:
      return _list(request);
    case WireCommand.fileRead:
      return _read(request);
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

/// 读取 [WireKey.path] 指向的文件，交给 Web UI 的在线编辑器。
///
/// 二进制文件与超过 [maxEditableFileBytes] 的文件只回标志位，不回内容：
/// 客户端据此显示「无法编辑」的提示，而不是把二进制塞进文本框。
Response _read(WireRequest request) {
  final serverContext = request.context.read<ServerContext>();
  final indexer = serverContext.data['indexer'] as IndexerDatabase;
  final blob = serverContext.data['blob'] as BlobStore;
  final version = resolveVersion(indexer, request.requestedVersion);
  final filePath = requireVirtualPath(request.requiredString(WireKey.path));

  final hash = indexer.getBlobHash(version, filePath);
  final file = hash == null ? null : blob.getFile(hash);
  if (file == null) {
    throw WireException.notFound('File not found in "$version": $filePath');
  }

  final size = file.lengthSync();
  if (size > maxEditableFileBytes) {
    return wireOk({
      WireKey.version: version,
      WireKey.path: filePath,
      WireKey.size: size,
      WireKey.binary: false,
      WireKey.tooLarge: true,
    });
  }

  final probe = probeTextFile(file.readAsBytesSync());
  final text = probe.text;
  return wireOk({
    WireKey.version: version,
    WireKey.path: filePath,
    WireKey.size: size,
    WireKey.binary: probe.isBinary,
    WireKey.tooLarge: probe.tooLarge,
    if (text != null) WireKey.content: text,
  });
}

/// 把 [WireKey.tasks] 应用到 [WireKey.version]（缺省当前版本）的**新版本**上：
/// 先复制该版本快照，再应用任务，最后生成 `update-<时间>` 节点并设为当前版本。
///
/// [WireKey.version] 本身保持不变，所以版本树会多一个节点；客户端
/// `get_current_version` 拿到的是新版本名，因此会去同步新版本。
Response _update(WireRequest request) {
  final serverContext = request.context.read<ServerContext>();
  ensureNoActiveJob(serverContext);
  final indexer = serverContext.data['indexer'] as IndexerDatabase;
  final blob = serverContext.data['blob'] as BlobStore;
  final baseVersion = resolveVersion(indexer, request.requestedVersion);
  final tasks = decodeTasks(request.requiredBytes(WireKey.tasks));

  final version = applyTasksAsNewVersion(
    indexer: indexer,
    blob: blob,
    baseVersion: baseVersion,
    tasks: tasks,
    description: 'Updated via web UI (${tasks.length} changes)',
  );
  return wireOk({WireKey.version: version});
}
