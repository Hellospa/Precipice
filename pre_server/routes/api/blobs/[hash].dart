import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/job_guard.dart';
import 'package:pre_server/protocol.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';

final RegExp _sha256 = RegExp(r'^[0-9a-f]{64}$');

/// 原始二进制 blob 上传：`PUT /api/blobs/<sha256>?size=<可选声明大小>`。
///
/// 请求体是文件的原始字节，不再经过 JSON 数字数组。服务端边收边写同目录临时
/// 文件并增量算 SHA-256，校验通过后原子改名为 `base/blob/<hash>.blob`。
///
/// `HEAD /api/blobs/<sha256>?size=<n>` 用来在上传前跳过已有内容（200 / 404）。
Future<Response> onRequest(RequestContext context, String hash) =>
    handleWire(() => _handle(context, hash));

Future<Response> _handle(RequestContext context, String hash) async {
  final normalized = hash.toLowerCase();
  if (!_sha256.hasMatch(normalized)) {
    throw WireException.invalidArgument(
      'Blob path must be a 64-character lowercase SHA-256 hex digest.',
    );
  }
  final serverContext = context.read<ServerContext>();
  final blob = serverContext.data['blob'] as BlobStore;

  final querySizeText = context.request.uri.queryParameters[WireKey.size];
  final querySize = querySizeText == null ? null : int.tryParse(querySizeText);
  if (querySizeText != null && (querySize == null || querySize < 0)) {
    throw WireException.invalidArgument('Invalid "${WireKey.size}" query.');
  }
  final contentLengthText = context.request.headers['content-length'];
  final contentLength = contentLengthText == null
      ? null
      : int.tryParse(contentLengthText);
  if (contentLengthText != null &&
      (contentLength == null || contentLength < 0)) {
    throw WireException.invalidArgument('Invalid Content-Length header.');
  }
  if (querySize != null &&
      contentLength != null &&
      querySize != contentLength) {
    throw WireException.invalidArgument(
      'Declared size does not match Content-Length.',
    );
  }
  final expectedSize = querySize ?? contentLength;

  switch (context.request.method) {
    case HttpMethod.head:
      final file = blob.getFile(normalized);
      if (file == null ||
          (expectedSize != null && file.lengthSync() != expectedSize)) {
        return Response(statusCode: HttpStatus.notFound);
      }
      // 检查存在性也算一次"刚刚被使用"：刷新 mtime，避免上传方 HEAD 之后
      // GC 在任务提交/发布之前把旧的孤儿 blob 删掉。
      file.setLastModifiedSync(DateTime.now());
      return Response(
        headers: {'content-length': '${file.lengthSync()}'},
      );
    case HttpMethod.put:
      // 后台任务执行期间拒绝新的写入（与其它写接口一致），避免与 GC 清扫
      // 或版本发布交错；HEAD 是只读检查，仍放行。
      ensureNoActiveJob(serverContext);
      try {
        final stored = await blob.storeStream(
          context.request.bytes(),
          expectedHash: normalized,
          expectedSize: expectedSize,
        );
        return wireOk({
          WireKey.blobHash: stored.hash,
          WireKey.size: stored.size,
          WireKey.existed: stored.existed,
        });
      } on BlobVerificationException catch (error) {
        throw WireException(
          HttpStatus.badRequest,
          error.code,
          error.message,
        );
      }
    default:
      throw WireException(
        HttpStatus.methodNotAllowed,
        WireError.methodNotAllowed,
        'Only PUT and HEAD are allowed for blobs.',
      );
  }
}
