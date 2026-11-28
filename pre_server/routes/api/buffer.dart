import 'dart:convert';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/buffer_store.dart';
import 'package:pre_server/file_update.dart';
import 'package:pre_server/protocol.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';

/// `POST /api/buffer` —— 待发布改动的缓冲区。
///
/// 请求（参数一律平铺，版本字段与其它端点一样叫 `version`，省略时取当前版本）：
///
/// - 追加：`{"command": "update", "version": "v1", "tasks": [0, 1, ...]}`
/// - 查看：`{"command": "list", "version": "v1"}`
/// - 发布：`{"command": "publish", "version": "v1"}`
/// - 丢弃：`{"command": "discard", "version": "v1"}`
///
/// 响应 `data`：
///
/// - `update`：`{"version": ..., "pending": 3}`
/// - `list`：`{"buffers": [{"version": ..., "pending": 3, "updatedAt": ...,
///   "tasks": [{"path": ..., "operation": ...}]}]}`
/// - `publish`：`{"version": ..., "applied": 3}`
/// - `discard`：`{"version": ..., "discarded": 3}`
///
/// `update` 不碰版本快照：`/api/finder` 的 `list` 与 `/download/*` 都看不到这些
/// 改动，客户端自然不会同步。`publish` 才把缓冲区里的任务写进版本——它会基于
/// 目标版本复制出一个新版本再应用任务（和 `/api/finder` 的 `update` 走同一份
/// [applyTasksAsNewVersion]），所以两条路径都会让版本树多一个节点。
Future<Response> onRequest(RequestContext context) =>
    handleWire(() => _handle(context));

Future<Response> _handle(RequestContext context) async {
  final request = await WireRequest.read(context);
  final serverContext = request.context.read<ServerContext>();
  final indexer = serverContext.data['indexer'] as IndexerDatabase;
  final buffer = serverContext.data['buffer'] as BufferStore;

  switch (request.command) {
    case WireCommand.bufferUpdate:
      return _update(request, indexer, buffer);
    case WireCommand.bufferList:
      return _list(request, buffer);
    case WireCommand.bufferPublish:
      return _publish(request, serverContext, indexer, buffer);
    case WireCommand.bufferDiscard:
      return _discard(request, indexer, buffer);
    default:
      throw WireException.invalidCommand('Unknown command: ${request.command}');
  }
}

/// 把任务追加进缓冲区，返回归并后待发布的任务数。
Response _update(
  WireRequest request,
  IndexerDatabase indexer,
  BufferStore buffer,
) {
  final version = resolveVersion(indexer, request.requestedVersion);
  final tasks = decodeTasks(request.requiredBytes(WireKey.tasks));
  final pending = buffer.addTasks(version, tasks);
  return wireOk({WireKey.version: version, WireKey.pending: pending});
}

/// 查看缓冲区：不给 `version` 时列出所有版本，给了就只看那一个。
Response _list(WireRequest request, BufferStore buffer) {
  final version = request.optionalString(WireKey.version);
  final entries = buffer.entries(version: version);
  return wireOk({
    WireKey.buffers: [
      for (final entry in entries)
        {
          WireKey.version: entry.version,
          WireKey.pending: entry.tasks.length,
          WireKey.updatedAt: entry.updatedAt.toIso8601String(),
          WireKey.tasks: [for (final task in entry.tasks) _taskJson(task)],
        },
    ],
  });
}

/// 把缓冲区里的任务发布到一个**新版本**，成功后清空该版本的缓冲区。
///
/// 新版本基于 [WireKey.version]（缺省当前版本）复制、应用任务后追加，
/// 并把 current 指向它；原版本保持不变。任务按入队顺序应用；中途失败时缓冲区保留，
/// 修好原因后重试即可（加/删/改同步模式都是幂等的，重复应用不会把版本改坏）。
///
/// 返回的 `version` 是新版本名；缓冲区为空时不生成新版本，原样返回当前版本。
Response _publish(
  WireRequest request,
  ServerContext context,
  IndexerDatabase indexer,
  BufferStore buffer,
) {
  final baseVersion = resolveVersion(indexer, request.requestedVersion);
  final tasks = buffer.pendingTasks(baseVersion);
  if (tasks.isEmpty) {
    return wireOk({WireKey.version: baseVersion, WireKey.applied: 0});
  }

  final version = applyTasksAsNewVersion(
    indexer: indexer,
    blob: context.data['blob'] as BlobStore,
    baseVersion: baseVersion,
    tasks: tasks,
    description: 'Published via web UI (${tasks.length} changes)',
  );
  buffer.clear(baseVersion);
  return wireOk({WireKey.version: version, WireKey.applied: tasks.length});
}

/// 丢弃某个版本的缓冲区，返回被丢掉的任务数。
Response _discard(
  WireRequest request,
  IndexerDatabase indexer,
  BufferStore buffer,
) {
  final version = resolveVersion(indexer, request.requestedVersion);
  final discarded = buffer.pendingTasks(version).length;
  buffer.clear(version);
  return wireOk({WireKey.version: version, WireKey.discarded: discarded});
}

/// 缓冲区里的任务在 `list` 里怎么展示：只暴露路径、操作名和必要的参数。
Map<String, dynamic> _taskJson(FileTask task) {
  return {
    WireKey.path: task.path,
    WireKey.operation: task.type.name,
    if (task.type == FileTaskType.rename)
      WireKey.name: utf8.decode(task.appendData),
    if (task.type == FileTaskType.changeSyncMode)
      WireKey.syncMode: utf8.decode(task.appendData).trim(),
  };
}
