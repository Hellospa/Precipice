import 'dart:io';
import 'dart:math';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/auth.dart';
import 'package:pre_server/protocol.dart';
import 'package:pre_server/server_context.dart';
import 'package:share/share.dart';

/// `POST /login` —— 用配置里的密码换一枚 admin token。
///
/// 请求：`{"command": "login", "password": "..."}`
/// 成功：`{"ok": true, "data": {"token": "..."}}`
/// 已认证：400 `already_authenticated`；密码错：401 `invalid_credentials`。
Future<Response> onRequest(RequestContext context) =>
    handleWire(() => _handle(context));

Future<Response> _handle(RequestContext context) async {
  final request = await WireRequest.read(context);
  if (request.command != WireCommand.login) {
    throw WireException.invalidCommand('Unknown command: ${request.command}');
  }

  final serverContext = context.read<ServerContext>();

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

/// 生成 32 位十六进制 token（用平台安全随机源）。
String generateToken() {
  final random = Random.secure();
  return List.generate(
    16,
    (i) => random.nextInt(256),
  ).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
}
