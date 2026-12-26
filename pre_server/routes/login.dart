import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/auth.dart';
import 'package:pre_server/protocol.dart';
import 'package:pre_server/server_context.dart';
import 'package:share/share.dart';

/// `POST /login` —— 用配置里的密码换一枚 admin token。
///
/// 请求：`{"command": "login", "password": "..."}`
/// 成功：`{"ok": true, "data": {"token": "..."}}`
/// 已认证：400 `already_authenticated`；密码错：401 `invalid_credentials`；
/// 服务端还没设密码：409 `not_configured`（客户端据此跳到首次配置页）。
Future<Response> onRequest(RequestContext context) =>
    handleWire(() => _handle(context));

Future<Response> _handle(RequestContext context) async {
  final request = await WireRequest.read(context);
  if (request.command != WireCommand.login) {
    throw WireException.invalidCommand('Unknown command: ${request.command}');
  }

  final serverContext = context.read<ServerContext>();

  // 还没有密码：任何输入都进不去，直接让客户端去首次配置页设密码。
  // 放在密码校验之前，空密码提交也能拿到这个明确的信号。
  if (!serverContext.hasPassword) {
    return wireFail(
      HttpStatus.conflict,
      WireError.notConfigured,
      'No password configured yet; use /bootstrap.',
    );
  }

  // 已经带着有效 admin token 又来登录，说明客户端状态不一致，明确告知。
  if (roleOfRequest(serverContext, context.request) == WireRole.admin) {
    return wireFail(
      HttpStatus.badRequest,
      WireError.alreadyAuthenticated,
      'Already authenticated.',
    );
  }

  final password = request.requiredString(WireKey.password);
  if (password != serverContext.config[WireConfig.password]) {
    return wireFail(
      HttpStatus.unauthorized,
      WireError.invalidCredentials,
      'Invalid credentials.',
    );
  }

  final token = generateToken();
  serverContext.allowedTokens.add(token);
  return wireOk({WireKey.token: token});
}
