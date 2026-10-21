import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/auth.dart';
import 'package:pre_server/protocol.dart';
import 'package:pre_server/server_context.dart';
import 'package:share/share.dart';

/// `/download/*` 保护：只接受 `downloadCode`（同一个 Bearer 头、同一种方案）。
///
/// 下载码是 `config.toml` 里的 `downloadCode`，供游戏内/外部客户端使用，
/// 与登录换来的 admin token 是两套凭证，但走同一个请求头。
Handler middleware(Handler handler) {
  return (RequestContext context) {
    final serverContext = context.read<ServerContext>();
    if (downloadCode(serverContext.config) == null) {
      return wireFail(
        HttpStatus.internalServerError,
        WireError.notConfigured,
        'Download is not configured (${WireConfig.downloadCode} is missing).',
      );
    }
    if (roleOfRequest(serverContext, context.request) != WireRole.download) {
      return wireFail(
        HttpStatus.unauthorized,
        WireError.unauthorized,
        'A valid download code is required (Authorization: Bearer <code>).',
      );
    }
    return handler(context);
  };
}
