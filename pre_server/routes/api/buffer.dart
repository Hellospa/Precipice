import 'dart:convert';
import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/buffer_store.dart';
import 'package:pre_server/file_update.dart';
import 'package:pre_server/job_guard.dart';
import 'package:pre_server/job_manager.dart';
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
/// - `publish`：`{"job": {...}}`（HTTP 202；任务完成后的 result 是
///   `{"version": ..., "applied": 3}`）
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
      return _list(request, indexer, buffer);
    case WireCommand.bufferPublish:
      return _publish(request, serverContext, indexer);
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
  ensureNoActiveJob(request.context.read<ServerContext>());
  final version = resolveVersion(indexer, request.requestedVersion);
  final tasks = decodeTasks(request.requiredBytes(WireKey.tasks));
  final pending = buffer.addTasks(version, tasks);
  return wireOk({
    WireKey.version: version,
    WireKey.name: indexer.versionNameOf(version) ?? version,
    WireKey.pending: pending,
  });
}

/// 查看缓冲区：不给 `version` 时列出所有版本，给了就只看那一个。
Response _list(
  WireRequest request,
  IndexerDatabase indexer,
  BufferStore buffer,
) {
  final rawVersion = request.optionalString(WireKey.version);
  final version = rawVersion == null
      ? null
      : resolveVersion(indexer, rawVersion);
  final entries = buffer.entries(version: version);
  return wireOk({
    WireKey.buffers: [
      for (final entry in entries)
        {
          WireKey.version: entry.version,
          WireKey.name: indexer.versionNameOf(entry.version) ?? entry.version,
          WireKey.pending: entry.tasks.length,
          WireKey.updatedAt: entry.updatedAt.toIso8601String(),
          WireKey.tasks: [for (final task in entry.tasks) _taskJson(task)],
        },
    ],
  });
}

/// 把发布请求排进后台任务队列，立即返回 202 + job。
///
/// 真正的工作由 `publish_buffer` job 执行：基于目标版本复制、应用任务、
/// 生成新版本并设为 current，成功后清空该版本的缓冲区。中途失败缓冲区保留。
Response _publish(
  WireRequest request,
  ServerContext context,
  IndexerDatabase indexer,
) {
  ensureNoActiveJob(context);
  final baseVersion = resolveVersion(indexer, request.requestedVersion);
  final jobs = context.data['jobs'] as JobManager;
  final job = jobs.enqueue(
    WireJobType.bufferPublish,
    {WireKey.version: baseVersion},
  );
  return wireOk(
    {WireKey.job: job.toJson()},
    statusCode: HttpStatus.accepted,
  );
}

/// 丢弃某个版本的缓冲区，返回被丢掉的任务数。
Response _discard(
  WireRequest request,
  IndexerDatabase indexer,
  BufferStore buffer,
) {
  ensureNoActiveJob(request.context.read<ServerContext>());
  final version = resolveVersion(indexer, request.requestedVersion);
  final discarded = buffer.pendingTasks(version).length;
  buffer.clear(version);
  return wireOk({WireKey.version: version, WireKey.discarded: discarded});
}

/// 缓冲区里的任务在 `list` 里怎么展示：只暴露路径、操作名和必要的参数。
Map<String, dynamic> _taskJson(FileTask task) {
  final operation = switch (task.type) {
    FileTaskType.addByHash => FileTaskType.add.name,
    FileTaskType.modifyByHash => FileTaskType.modify.name,
    _ => task.type.name,
  };
  return {
    WireKey.path: task.path,
    WireKey.operation: operation,
    if (task.type == FileTaskType.rename)
      WireKey.name: utf8.decode(task.appendData),
    if (task.type == FileTaskType.changeSyncMode)
      WireKey.syncMode: utf8.decode(task.appendData).trim(),
  };
}
