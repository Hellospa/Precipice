import 'dart:async';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:compute/compute.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:path/path.dart' as path;
import 'package:pre_server/server_context.dart';

Future<Response> onRequest(RequestContext context) async {
  final serverContext = context.read<ServerContext>();

  final body = await context.request.body();
  if (body.isEmpty) {
    return Response(
      statusCode: HttpStatus.badRequest,
      body: 'No downloads provided',
    );
  }

  final downloadPaths = body.split('\n').where((s) => s.isNotEmpty).toList();
  if (downloadPaths.isEmpty) {
    return Response(statusCode: HttpStatus.badRequest, body: 'No valid paths');
  }
  // 校验路径安全性
  final safeFiles = <File>[];
  // for (final rawPath in downloadPaths) {
  //   final fullPath = path.join(rawPath);
  //   // 规范化，防止 .. 绕过
  //   final normalized = path.normalize(fullPath);
  //   if (!normalized.startsWith(baseDir.path)) {
  //     return Response(
  //       statusCode: HttpStatus.badRequest,
  //       body: 'Invalid path: $rawPath',
  //     );
  //   }
  //   final file = File(normalized);
  //   if (!file.existsSync()) {
  //     // 可选择跳过或报错，这里选择报错
  //     return Response(
  //       statusCode: HttpStatus.notFound,
  //       body: 'File not found: $rawPath',
  //     );
  //   }
  //   safeFiles.add(file);
  // }

  // 使用流式压缩，直接输出到响应流
  final outputStream = StreamController<List<int>>();

  // 异步压缩，避免阻塞事件循环
  unawaited(
    compute<List<File>, void>((safeFiles) {
      final archive = Archive();
      for (final file in safeFiles) {
        final inputStream = InputFileStream(file.path);
        final archiveFile = ArchiveFile.stream(
          path.basename(file.path),
          inputStream,
        );
        archive.addFile(archiveFile);
        inputStream.close();
      }
      final zipData = ZipEncoder().encode(archive);
      outputStream
        ..add(zipData)
        ..close();
    }, safeFiles),
  );

  return Response.stream(
    body: outputStream.stream,
    headers: {
      'Content-Type': 'application/zip',
      'Content-Disposition': 'attachment; filename="download.zip"',
    },
  );
}
