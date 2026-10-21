import 'dart:async';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:compute/compute.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:path/path.dart' as path;
import 'package:pre_server/protocol.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/server_logger.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';

Future<Response> onRequest(RequestContext context) =>
    handleWire(() => _handle(context));

Future<Response> _handle(RequestContext context) async {
  final request = await WireRequest.read(context);
  if (request.command != WireCommand.download) {
    throw WireException.invalidCommand('Unknown command: ${request.command}');
  }
  final serverContext = request.context.read<ServerContext>();
  final indexer = serverContext.data['indexer'] as IndexerDatabase;
  final blob = serverContext.data['blob'] as BlobStore;

  final requestedPaths = request.requiredStringList(WireKey.paths);
  if (requestedPaths.isEmpty) {
    throw WireException.invalidArgument(
      'No downloads provided (empty "${WireKey.paths}").',
    );
  }

  final version = resolveVersion(indexer, request.requestedVersion);
  final files = indexer.listFiles(version);
  if (files.isEmpty) {
    throw WireException.notFound('Version not found: $version');
  }

  // 把请求的虚拟路径展开成 条目名 -> blob 哈希。
  final selected = <String, String>{};
  final missing = <String>[];
  for (final raw in requestedPaths) {
    final normalized = requireVirtualPath(raw);

    final exact = files[normalized];
    if (exact != null) {
      selected[normalized] = exact;
      continue;
    }

    // 目录在索引里不单独存条目，按路径前缀展开整棵子树。
    final prefix = normalized.isEmpty ? '' : '$normalized/';
    final matched = files.entries
        .where((entry) => entry.key.startsWith(prefix))
        .toList();
    if (matched.isEmpty) {
      missing.add(raw);
      continue;
    }
    for (final entry in matched) {
      selected[entry.key] = entry.value;
    }
  }

  // 有对不上的路径就整体失败，避免客户端以为下载是完整的。
  if (missing.isNotEmpty) {
    throw WireException.notFound(
      'Not found in "$version": ${missing.join(', ')}',
    );
  }

  final maxCount = serverContext.config[WireConfig.maxDownloadPackCount];
  if (maxCount is int && maxCount > 0 && selected.length > maxCount) {
    throw WireException(
      HttpStatus.badRequest,
      WireError.tooManyFiles,
      'Too many files: ${selected.length} > $maxCount',
    );
  }

  // 先把 blob 都找齐，缺任何一个都直接报错，不产出半截压缩包。
  final entries = <(String, String)>[];
  for (final entry in selected.entries) {
    final blobFile = blob.getFile(entry.value);
    if (blobFile == null) {
      serverLogger.insideLog(
        'blob "${entry.value}" for "${entry.key}" not found',
      );
      throw WireException(
        HttpStatus.internalServerError,
        WireError.blobMissing,
        'Blob missing for ${entry.key}',
      );
    }
    entries.add((entry.key, blobFile.path));
  }

  // 打包放到临时文件里做：整个 zip 不留在内存，也不阻塞事件循环。
  final tempDir = Directory.systemTemp.createTempSync('preicpre-download-');
  final zipPath = path.join(tempDir.path, 'download.zip');
  try {
    await compute(
      _encodeZip,
      _ZipJob(zipPath: zipPath, entries: entries),
      debugLabel: 'download-zip',
    );
  } catch (error, stackTrace) {
    _deleteQuietly(tempDir);
    serverLogger.insideLog(
      'failed to build download archive',
      error: error,
      stackTrace: stackTrace,
    );
    throw WireException(
      HttpStatus.internalServerError,
      WireError.internalError,
      'Failed to build archive',
    );
  }

  final zipFile = File(zipPath);
  if (!zipFile.existsSync()) {
    _deleteQuietly(tempDir);
    throw WireException(
      HttpStatus.internalServerError,
      WireError.internalError,
      'Failed to build archive',
    );
  }

  final fileName = _zipFileName(version, requestedPaths);
  return Response.stream(
    body: _streamThenCleanup(zipFile, tempDir),
    headers: {
      'Content-Type': 'application/zip',
      'Content-Length': '${zipFile.lengthSync()}',
      'Content-Disposition': _contentDisposition(fileName),
    },
  );
}

/// 打包任务：把 [entries]（条目名 -> blob 文件路径）压缩成 [zipPath]。
class _ZipJob {
  const _ZipJob({required this.zipPath, required this.entries});

  final String zipPath;
  final List<(String, String)> entries;
}

/// 在独立 isolate 里执行的实际压缩（顶层函数才能被 `compute` 发送过去）。
///
/// blob 之间内容寻址、互不重复，所以不需要去重：同一路径只会在
/// [_ZipJob.entries] 里出现一次。
Future<void> _encodeZip(_ZipJob job) async {
  final encoder = ZipFileEncoder()..create(job.zipPath);
  try {
    for (final (name, blobPath) in job.entries) {
      await encoder.addFile(File(blobPath), name);
    }
    await encoder.close();
  } catch (_) {
    // 失败时尽力关掉输出流，让调用方可以安全删除临时文件。
    try {
      await encoder.close();
    } catch (_) {
      // 忽略关闭时的二次异常。
    }
    rethrow;
  }
}

/// 把临时 zip 流给客户端，结束后删掉临时目录。
Stream<List<int>> _streamThenCleanup(File zipFile, Directory tempDir) async* {
  try {
    yield* zipFile.openRead();
  } finally {
    _deleteQuietly(tempDir);
  }
}

/// zip 文件名：只请求一个路径时用它的末级名字，否则用版本名。
String _zipFileName(String version, List<String> requestedPaths) {
  if (requestedPaths.length == 1) {
    final only = normalizeVirtualPath(requestedPaths.first);
    if (only != null && only.isNotEmpty) {
      return '${only.split('/').last}.zip';
    }
  }
  return '${version.isEmpty ? 'download' : version}.zip';
}

/// Content-Disposition：ASCII 回退 + RFC 5987 的 UTF-8 文件名。
String _contentDisposition(String fileName) {
  final ascii = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '-');
  final encoded = Uri.encodeComponent(fileName);
  return 'attachment; filename="$ascii"; filename*=UTF-8\'\'$encoded';
}

void _deleteQuietly(Directory dir) {
  try {
    if (dir.existsSync()) {
      dir.deleteSync(recursive: true);
    }
  } catch (_) {
    // 临时目录清理失败不影响下载结果。
  }
}
