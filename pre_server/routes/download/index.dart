import 'dart:async';
import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/download_monitor.dart';
import 'package:pre_server/protocol.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/server_logger.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:pre_server/zip_stream.dart';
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

  // 不落临时 zip、不等整包压完：请求一通过校验就返回响应，body 每从 blob 读到
  // 一块就立刻发出去。这里用 stored zip（jar 本身多为已压缩内容），总长度与
  // Content-Length 由 zipStreamLength 用文件名/文件大小预先算出。
  final zipEntries = <ZipStreamEntry>[
    for (final (name, blobPath) in entries)
      ZipStreamEntry(name: name, file: File(blobPath)),
  ];
  final int totalBytes;
  try {
    totalBytes = zipStreamLength(zipEntries);
  } on ZipStreamLimitException catch (error) {
    throw WireException(
      HttpStatus.badRequest,
      WireError.invalidArgument,
      error.message,
    );
  }

  final fileName = _zipFileName(version, requestedPaths);
  final monitor = serverContext.data['downloads'] as DownloadMonitor?;
  final active = monitor?.start(
    version: version,
    paths: selected.length,
    totalBytes: totalBytes,
  );
  return Response.stream(
    body: _streamWithMonitor(
      streamStoredZip(zipEntries),
      monitor,
      active?.id,
    ),
    headers: {
      'Content-Type': 'application/zip',
      'Content-Length': '$totalBytes',
      'Content-Disposition': _contentDisposition(fileName),
    },
  );
}

/// 边发边累计流量；正常结束记完成，客户端断开/读 blob 出错只记已发流量。
Stream<List<int>> _streamWithMonitor(
  Stream<List<int>> source,
  DownloadMonitor? monitor,
  int? downloadId,
) async* {
  var completed = false;
  try {
    await for (final chunk in source) {
      monitor?.addBytes(downloadId, chunk.length);
      yield chunk;
    }
    completed = true;
  } finally {
    monitor?.finish(downloadId, completed: completed);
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
