import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';

Future<Response> onRequest(RequestContext context) async {
  final contextBody =
      jsonDecode(await context.request.body()) as Map<String, dynamic>;
  final command = contextBody['command'] as String;
  final version = contextBody['version'] as String?;
  switch (command) {
    case 'list':
      return list(
        contextBody['path'] as String? ?? '',
        context,
        version: version,
      );
    case 'update':
      return update(
        tasksFromBytes(_decodeTasks(contextBody['tasks'])),
        context,
        version: version,
      );
    default:
      return Response(
        statusCode: HttpStatus.badRequest,
        body: 'Invalid command',
      );
  }
}

/// 列出 [path] 目录下的直接子项。
/// [path] 是版本内的虚拟路径（'' 或 '/' 为根），文件夹从索引路径推导。
Response list(String path, RequestContext context, {String? version}) {
  final serverContext = context.read<ServerContext>();
  final indexer = serverContext.data['indexer'] as IndexerDatabase;
  final syncManager = serverContext.data['syncManager'] as SyncModeManager;
  final versionName = _resolveVersion(indexer, version);
  final dirPath = _normalizePath(path);

  final children = indexer.listDirectory(versionName, dirPath);
  if (children.isEmpty) {
    return Response(
      statusCode: HttpStatus.notFound,
      body: 'Directory not found',
    );
  }

  final elements = [
    for (final (name, isDirectory) in children)
      {
        'name': name,
        'isDirectory': isDirectory,
        'syncMode': isDirectory
            ? syncManager.defaultMode.name
            : syncManager.getSyncMode(name).name,
      },
  ];

  return Response.json(
    statusCode: HttpStatus.ok,
    body: {
      'version': versionName,
      'path': dirPath,
      'syncMode': syncManager.defaultMode.name,
      'elements': elements,
    },
  );
}

/// 把 [tasks] 应用到 [version] 的快照（写 blob + 改索引），
/// 不再触碰实体文件。
Response update(
  List<FileTask> tasks,
  RequestContext context, {
  String? version,
}) {
  final serverContext = context.read<ServerContext>();
  final indexer = serverContext.data['indexer'] as IndexerDatabase;
  final blob = serverContext.data['blob'] as BlobStore;
  final syncManager = serverContext.data['syncManager'] as SyncModeManager;
  final versionName = _resolveVersion(indexer, version);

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
          return Response(
            statusCode: HttpStatus.badRequest,
            body: 'Invalid sync mode: $modeName',
          );
        }
        syncManager.removeSpecification(task.path);
        syncManager.addSpecification(task.path, mode);
    }
  }
  return Response(statusCode: HttpStatus.ok, body: 'Tasks completed');
}

/// 重命名：读旧 blob 内容写入新路径，再删除旧索引。
void _rename(
  BlobStore blob,
  IndexerDatabase indexer,
  String version,
  FileTask task,
) {
  final newPath = utf8.decode(task.appendData);
  final oldHash = indexer.getBlobHash(version, task.path);
  if (oldHash != null) {
    final source = blob.getFile(oldHash)?.readAsBytesSync();
    if (source != null) {
      indexer.addFile(version, newPath, blob.storeFile(source));
    }
  }
  indexer.removeFile(version, task.path);
}

/// 请求里没给版本时：优先用索引的 currentVersion，否则兜底 'default'。
String _resolveVersion(IndexerDatabase indexer, String? version) {
  final requested = version?.trim();
  if (requested != null && requested.isNotEmpty) {
    return requested;
  }
  final current = indexer.currentVersion.trim();
  if (current.isNotEmpty) {
    return current;
  }
  return 'default';
}

/// 把虚拟路径规范化为不带首尾斜杠的相对路径。
String _normalizePath(String path) {
  var normalized = path.replaceAll(r'\', '/').trim();
  while (normalized.startsWith('/')) {
    normalized = normalized.substring(1);
  }
  while (normalized.endsWith('/') && normalized.isNotEmpty) {
    normalized = normalized.substring(0, normalized.length - 1);
  }
  return normalized;
}

/// JSON 里的 tasks 是 List<int>，转成 Uint8List 再解析。
Uint8List _decodeTasks(Object? tasks) {
  return Uint8List.fromList((tasks! as List).cast<int>());
}
