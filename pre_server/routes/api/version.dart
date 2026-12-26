import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/buffer_store.dart';
import 'package:pre_server/job_guard.dart';
import 'package:pre_server/job_manager.dart';
import 'package:pre_server/protocol.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/version_compare.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';

/// `POST /api/version` —— 版本树查询与快照操作。
///
/// 请求（参数一律平铺，版本字段四个端都叫 `version`）：
///
/// - `{"command": "list"}`
/// - `{"command": "set_running", "version": "v1"}`
/// - `{"command": "delete", "version": "v1"}`
/// - `{"command": "copy_to_base", "version": "v1"}`（省略 version 时自动命名）
/// - `{"command": "push_to_mc_server", "version": "v1"}`
/// - `{"command": "diff", "version": "v2", "baseVersion": "v1"}`
///   （两个都省略时都取当前版本，等于"自己和自己比"）
///
/// 响应 `data`：
///
/// - `list`：`{"versions": [{"version": ..., "description": ...,
///   "childVersions": [...], "timestamp": ...}], "currentVersion": "..."}`
///   （`currentVersion` 与 `/download/version` 的 `get_current_version` 同值：
///   客户端正在用的版本，面板据此标记“运行中”）
/// - `set_running`：`{"version": ..., "currentVersion": ...}`
/// - `delete`：`{"version": ..., "deleted": [...], "currentVersion": ...}`
///   （删掉的是这个版本和版本树上从它派生出来的所有版本；
///   运行版本被删时，`currentVersion` 会退回最近的存活版本）
/// - `copy_to_base`：`{"job": {...}}`（202；任务完成后 result 为
///   `{"version": ..., "created": true|false}`）
/// - `push_to_mc_server`：`{"job": {...}}`（202；任务完成后 result 为
///   `{"version": ...}`）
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
    case WireCommand.versionSetRunning:
      return _setRunning(request, serverContext);
    case WireCommand.versionDelete:
      return _delete(request, serverContext);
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
  // 当前版本和 /download/version 返回的是同一个值：客户端正在用的版本。
  // 版本面板拿它给对应节点打“运行中”标记。
  return wireOk({
    WireKey.versions: [
      for (final version in indexer.versionData) version.toJson(),
    ],
    WireKey.currentVersion: indexer.currentVersion,
  });
}

/// 把某个版本设为服务端的当前运行版本。
///
/// 客户端 `get_current_version` 拿到的就是它；版本面板据此打“运行中”标记。
Response _setRunning(WireRequest request, ServerContext context) {
  ensureNoActiveJob(context);
  final indexer = context.data['indexer'] as IndexerDatabase;
  final version = request.requiredString(WireKey.version);
  if (!indexer.versionData.any((node) => node.version == version)) {
    throw WireException.notFound('Version not found: $version');
  }
  indexer.markCurrentVersion(version);
  return wireOk({
    WireKey.version: version,
    WireKey.currentVersion: indexer.currentVersion,
  });
}

/// 删除一个版本和版本树上从它派生出来的所有版本。
///
/// 至少保留一个版本：全删掉会让客户端拿不到任何可同步的版本。
Future<Response> _delete(WireRequest request, ServerContext context) async {
  ensureNoActiveJob(context);
  final indexer = context.data['indexer'] as IndexerDatabase;
  final version = request.requiredString(WireKey.version);
  final subtree = indexer.versionTreeOf(version);
  if (subtree.isEmpty) {
    throw WireException.notFound('Version not found: $version');
  }
  if (subtree.length >= indexer.versionData.length) {
    throw WireException.invalidArgument(
      'Refusing to delete every version; keep at least one.',
    );
  }

  final deleted = indexer.deleteVersionTree(version);
  // 版本都没了，属于它的未发布缓冲区也没有意义了。
  final buffer = context.data['buffer'] as BufferStore?;
  for (final name in deleted) {
    buffer?.clear(name);
  }
  return wireOk({
    WireKey.version: version,
    WireKey.deleted: deleted,
    WireKey.currentVersion: indexer.currentVersion,
  });
}

Response _copyToBase(
  WireRequest request,
  ServerContext context,
) {
  ensureNoActiveJob(context);
  final version =
      request.optionalString(WireKey.version) ??
      'copy-${DateTime.now().toIso8601String()}';
  final jobs = context.data['jobs'] as JobManager;
  final job = jobs.enqueue(
    WireJobType.copyFrom,
    {WireKey.version: version},
  );
  return wireOk(
    {WireKey.job: job.toJson()},
    statusCode: HttpStatus.accepted,
  );
}

Response _pushToMcServer(
  WireRequest request,
  ServerContext context,
) {
  ensureNoActiveJob(context);
  final version = request.requiredString(WireKey.version);
  final jobs = context.data['jobs'] as JobManager;
  final job = jobs.enqueue(
    WireJobType.pushToMcServer,
    {WireKey.version: version},
  );
  return wireOk(
    {WireKey.job: job.toJson()},
    statusCode: HttpStatus.accepted,
  );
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
