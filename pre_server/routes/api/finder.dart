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
/// - 搜索：`{"command": "search", "version": "v1", "path": "mods",
///   "query": "jei", "scope": "subtree"}`
/// - 读取：`{"command": "read",   "version": "v1", "path": "config/a.toml"}`
/// - 上传：`{"command": "update", "version": "v1", "tasks": [0, 1, ...]}`
///
/// 响应 `data`：
///
/// - 列举：`{"version": ..., "path": ..., "defaultSyncMode": "must",
///   "elements": [{"name": ..., "isDirectory": ..., "syncMode": ...}]}`
/// - 搜索：`{"version": ..., "path": ..., "query": ..., "scope": ...,
///   "elements": [{"name": ..., "path": ..., "isDirectory": false,
///   "syncMode": ...}]}`；只返回文件，`path` 是完整虚拟路径
/// - 读取：`{"version": ..., "path": ..., "size": ..., "binary": ...,
///   "tooLarge": ..., "content": ...}`；`binary` / `tooLarge` 时不返回 `content`
/// - 上传：`{"version": <新版本 ID>, "name": <新版本显示名>}`
Future<Response> onRequest(RequestContext context) =>
    handleWire(() => _handle(context));

Future<Response> _handle(RequestContext context) async {
  final request = await WireRequest.read(context);
  switch (request.command) {
    case WireCommand.fileList:
      return _list(request);
    case WireCommand.fileSearch:
      return _search(request);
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

/// 按文件名搜索当前版本内的文件，范围由 [WireKey.scope] 决定。
///
/// 只返回文件（目录不能作为搜索结果的落点，也没有对应的 FileTile 操作），
/// 每个结果带完整虚拟路径 [WireKey.path]，前端据此显示来源并执行操作。
/// `scope` 缺省为 `current`，与旧版搜索框只搜当前层的行为保持一致。
Response _search(WireRequest request) {
  final serverContext = request.context.read<ServerContext>();
  final indexer = serverContext.data['indexer'] as IndexerDatabase;
  final versionName = resolveVersion(indexer, request.requestedVersion);

  final scopeName =
      request.optionalString(WireKey.scope) ?? FileSearchScope.current.name;
  final scope = FileSearchScope.values.asNameMap()[scopeName];
  if (scope == null) {
    throw WireException.invalidArgument('Unknown search scope: "$scopeName".');
  }

  final dirPath = requireVirtualPath(
    request.optionalString(WireKey.path) ?? '',
  );
  final query = request.requiredString(WireKey.query);
  final paths = indexer.searchFiles(
    versionName,
    query,
    directory: dirPath,
    scope: scope,
  );
  final defaultMode = indexer.defaultSyncMode;
  final modes = indexer.syncModes(versionName);

  final elements = [
    for (final path in paths)
      {
        WireKey.name: path.substring(path.lastIndexOf('/') + 1),
        WireKey.path: path,
        WireKey.isDirectory: false,
        WireKey.syncMode: (modes[path] ?? defaultMode).name,
      },
  ];

  return wireOk({
    WireKey.version: versionName,
    WireKey.path: dirPath,
    WireKey.query: query,
    WireKey.scope: scope.name,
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
  return wireOk({
    WireKey.version: version,
    WireKey.name: indexer.versionNameOf(version) ?? version,
  });
}
