import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/server_logger.dart';
import 'package:share/share.dart';

/// 所有接口共用的 CORS 头。
///
/// 允许的头里必须带上鉴权头（`Authorization`），否则浏览器会拦掉
/// pre_ui 的预检请求。
final Map<String, Object> _corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, HEAD, POST, PUT, DELETE, OPTIONS',
  'Access-Control-Allow-Headers': 'Origin, Content-Type, ${Wire.authHeader}',
};

Handler middleware(Handler handler) {
  return handler.use((handler) {
    return (context) async {
      if (context.request.method == HttpMethod.options) {
        return Response(
          statusCode: HttpStatus.noContent,
          headers: _corsHeaders,
        );
      }

      // 先读取请求体用于日志（dart_frog 会缓存，handler 仍可再次读取）。
      // 原始 blob 上传是任意二进制流：不能按 UTF-8 读成 String，那样会消费掉
      // body 并破坏文件内容；让 blob 路由自己从 context.request.bytes() 流式读。
      var body = '';
      final isRawBlob =
          context.request.uri.path.startsWith('${WireEndpoint.blobs}/');
      if (!isRawBlob) {
        try {
          body = await context.request.body();
        } catch (_) {
          // 部分请求没有可读取的 body，忽略。
        }
      }

      final method = context.request.method.name.toUpperCase();
      final stopwatch = Stopwatch()..start();
      try {
        final response = await handler(context);
        stopwatch.stop();
        serverLogger.logRequest(
          method: method,
          path: context.request.uri.path,
          query: context.request.uri.query,
          status: response.statusCode,
          durationMs: stopwatch.elapsedMilliseconds,
          body: body,
        );
        return response.copyWith(headers: _corsHeaders);
      } catch (error, stackTrace) {
        stopwatch.stop();
        serverLogger.logRequest(
          method: method,
          path: context.request.uri.path,
          query: context.request.uri.query,
          status: 500,
          durationMs: stopwatch.elapsedMilliseconds,
          body: body,
        );
        serverLogger.insideLog(
          'handler error: $method ${context.request.uri.path}',
          error: error,
          stackTrace: stackTrace,
        );
        rethrow;
      }
    };
  });
}
