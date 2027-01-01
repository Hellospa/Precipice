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

/// `POST /api/version` —— 版本树查询、改名与快照操作。
///
/// 请求（参数一律平铺，版本字段四个端都叫 `version`；它现在是**版本 ID**，
/// 不再用作显示名）：
///
/// - `{"command": "list"}`
/// - `{"command": "set_running", "version": "<id>"}`
/// - `{"command": "delete", "version": "<id>"}`
/// - `{"command": "rename", "version": "<id>", "name": "新名字"}`
/// - `{"command": "gc", "graceHours": 24}`（省略 graceHours 用 24 小时宽限期）
/// - `{"command": "copy_to_base", "name": "可选的新版本名"}`（后台任务）
/// - `{"command": "push_to_mc_server", "version": "<id>"}`
/// - `{"command": "diff", "version": "<id>", "baseVersion": "<id>"}`
///
/// 响应 `data` 里的 `version` / `currentVersion` / `deleted` 都是 ID；显示名
/// 在 `name` / `currentVersionName` / `deletedNames` 里。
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
    case WireCommand.versionRename:
      return _rename(request, serverContext);
    case WireCommand.versionGc:
      return _gc(request, serverContext);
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
    WireKey.currentVersion: indexer.currentVersion,
    WireKey.currentVersionName: indexer.currentVersionName,
  });
}

/// 把某个版本设为服务端的当前运行版本。
///
/// 客户端 `get_current_version` 拿到的就是它（ID）；面板据此打“运行中”标记。
Response _setRunning(WireRequest request, ServerContext context) {
  ensureNoActiveJob(context);
  final indexer = context.data['indexer'] as IndexerDatabase;
  final version = resolveVersion(
    indexer,
    request.requiredString(WireKey.version),
  );
  final node = indexer.findVersion(version);
  if (node == null) {
    throw WireException.notFound('Version not found: $version');
  }
  indexer.markCurrentVersion(node.version);
  return wireOk({
    WireKey.version: node.version,
    WireKey.name: node.name,
    WireKey.currentVersion: indexer.currentVersion,
    WireKey.currentVersionName: indexer.currentVersionName,
  });
}

/// 删除一个版本和版本树上从它派生出来的所有版本。
///
/// 至少保留一个版本：全删掉会让客户端拿不到任何可同步的版本。
Future<Response> _delete(WireRequest request, ServerContext context) async {
  ensureNoActiveJob(context);
  final indexer = context.data['indexer'] as IndexerDatabase;
  final version = resolveVersion(
    indexer,
    request.requiredString(WireKey.version),
  );
  final subtree = indexer.versionTreeOf(version);
  if (subtree.isEmpty) {
    throw WireException.notFound('Version not found: $version');
  }
  if (subtree.length >= indexer.versionData.length) {
    throw WireException.invalidArgument(
      'Refusing to delete every version; keep at least one.',
    );
  }
  final deletedNames = [
    for (final id in subtree) indexer.versionNameOf(id) ?? id,
  ];

  final deleted = indexer.deleteVersionTree(version);
  // 版本都没了，属于它的未发布缓冲区也没有意义了。
  final buffer = context.data['buffer'] as BufferStore?;
  for (final id in deleted) {
    buffer?.clear(id);
  }
  return wireOk({
    WireKey.version: version,
    WireKey.deleted: deleted,
    WireKey.deletedNames: deletedNames,
    WireKey.currentVersion: indexer.currentVersion,
    WireKey.currentVersionName: indexer.currentVersionName,
  });
}

/// 只改显示名；版本 ID、索引行、缓冲区、父子关系和客户端缓存都不受影响。
Response _rename(WireRequest request, ServerContext context) {
  ensureNoActiveJob(context);
  final indexer = context.data['indexer'] as IndexerDatabase;
  final version = resolveVersion(
    indexer,
    request.requiredString(WireKey.version),
  );
  final node = indexer.findVersion(version);
  if (node == null) {
    throw WireException.notFound('Version not found: $version');
  }
  final newName = request.requiredString(WireKey.name);
  if (newName.length > 80) {
    throw WireException.invalidArgument(
      'Version name must be at most 80 characters.',
    );
  }
  if (RegExp(r'[\x00-\x1f\x7f]').hasMatch(newName)) {
    throw WireException.invalidArgument(
      'Version name must not contain control characters.',
    );
  }
  final duplicate = indexer.versionData.any(
    (other) => other.version != node.version && other.name == newName,
  );
  if (duplicate) {
    throw WireException.invalidArgument(
      'Another version is already named "$newName".',
    );
  }
  if (node.name != newName) {
    indexer.renameVersion(node.version, newName);
  }
  return wireOk({
    WireKey.version: node.version,
    WireKey.name: node.name,
    WireKey.currentVersion: indexer.currentVersion,
    WireKey.currentVersionName: indexer.currentVersionName,
  });
}

/// 入队一次标记-清除垃圾回收，立即返回 202 + job。
Response _gc(WireRequest request, ServerContext context) {
  ensureNoActiveJob(context);
  final jobs = context.data['jobs'] as JobManager;
  final payload = <String, dynamic>{};
  final graceHours = request.body[WireKey.gcGraceHours];
  if (graceHours != null) {
    if (graceHours is! num || graceHours < 0) {
      throw WireException.invalidArgument(
        '"${WireKey.gcGraceHours}" must be a non-negative number.',
      );
    }
    payload[WireKey.gcGraceHours] = graceHours;
  }
  final job = jobs.enqueue(WireJobType.gcBlobs, payload);
  return wireOk(
    {WireKey.job: job.toJson()},
    statusCode: HttpStatus.accepted,
  );
}

Response _copyToBase(WireRequest request, ServerContext context) {
  ensureNoActiveJob(context);
  final indexer = context.data['indexer'] as IndexerDatabase;
  final name =
      request.optionalString(WireKey.name) ??
      indexer.newVersionName('copy-${DateTime.now().toIso8601String()}');
  final id = indexer.newVersionId();
  final jobs = context.data['jobs'] as JobManager;
  final job = jobs.enqueue(
    WireJobType.copyFrom,
    {WireKey.version: id, WireKey.name: name},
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
  final indexer = context.data['indexer'] as IndexerDatabase;
  final version = resolveVersion(
    indexer,
    request.requiredString(WireKey.version),
  );
  if (indexer.findVersion(version) == null) {
    throw WireException.notFound('Version not found: $version');
  }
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
Response _diff(WireRequest request, ServerContext context) {
  final indexer = context.data['indexer'] as IndexerDatabase;
  final version = resolveVersion(indexer, request.requestedVersion);
  if (indexer.listFiles(version).isEmpty) {
    throw WireException.notFound('Version not found: $version');
  }

  final baseVersion = resolveVersion(
    indexer,
    request.optionalString(WireKey.baseVersion),
  );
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
