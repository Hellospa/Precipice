import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/auth.dart';
import 'package:pre_server/protocol.dart';
import 'package:pre_server/server_context.dart';
import 'package:share/share.dart';

/// `/api/*` 保护：只接受 admin token（`Authorization: Bearer <token>`）。
///
/// token 由 `POST /login` 用配置里的 `password` 换取。
Handler middleware(Handler handler) {
  return (RequestContext context) {
    final serverContext = context.read<ServerContext>();
    if (roleOfRequest(serverContext, context.request) != WireRole.admin) {
      return wireFail(
        HttpStatus.unauthorized,
        WireError.unauthorized,
        'A valid admin token is required (Authorization: Bearer <token>).',
      );
    }
    return handler(context);
  };
}
