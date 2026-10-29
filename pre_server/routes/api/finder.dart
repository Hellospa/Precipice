import 'dart:convert';
import 'dart:typed_data';

import 'package:dart_frog/dart_frog.dart';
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
  final tasks = _decodeTasks(request.requiredBytes(WireKey.tasks));

  for (final task in tasks) {
    switch (task.type) {
      case FileTaskType.add:
      case FileTaskType.modify:
        final hash = blob.storeFile(task.appendData);
        indexer.addFile(versionName, task.path, hash);
      case FileTaskType.delete:
        // 目录在索引里不单独存条目，所以删目录要连它下面的整棵子树一起删。
        indexer.removeFile(versionName, task.path);
        indexer.removeFilesUnder(versionName, task.path);
      case FileTaskType.rename:
        _rename(blob, indexer, versionName, task);
      case FileTaskType.changeSyncMode:
        final modeName = utf8.decode(task.appendData).trim();
        final mode = SyncMode.values.asNameMap()[modeName];
        if (mode == null) {
          throw WireException.invalidArgument('Invalid sync mode: $modeName');
        }
        // 路径已经在索引里就直接改那一行；还没有就先记一条按文件名匹配的规则，
        // 等它落库时自动套用（规则同样存在库里）。
        if (!indexer.setSyncMode(versionName, task.path, mode)) {
          indexer.setSyncRule(task.path.split('/').last, mode);
        }
    }
  }
  return wireOk({WireKey.version: versionName});
}

/// 把 [WireKey.tasks] 的字节解析成任务列表。
///
/// 这段字节是客户端按 `FileTask` 的编码拼出来的，长度字段一旦对不上就会抛
/// `RangeError` 之类——那是客户端的问题，统一翻成 400，而不是 500。
List<FileTask> _decodeTasks(List<int> bytes) {
  try {
    return tasksFromBytes(Uint8List.fromList(bytes));
  } catch (error) {
    throw WireException.invalidArgument(
      'Malformed "${WireKey.tasks}" payload: ${error.runtimeType}',
    );
  }
}

/// 重命名：读旧 blob 内容写入新路径，再删除旧索引。
///
/// 同步模式跟着文件走：旧路径上的显式模式会带到新路径，
/// 否则重命名一次就把用户设置好的同步策略弄丢了。
void _rename(
  BlobStore blob,
  IndexerDatabase indexer,
  String version,
  FileTask task,
) {
  final newPath = utf8.decode(task.appendData);
  final oldHash = indexer.getBlobHash(version, task.path);
  final oldMode = indexer.syncModeOf(version, task.path);
  if (oldHash != null) {
    final source = blob.getFile(oldHash)?.readAsBytesSync();
    if (source != null) {
      indexer.addFile(
        version,
        newPath,
        blob.storeFile(source),
        syncMode: oldMode,
      );
    }
  }
  indexer.removeFile(version, task.path);
}
