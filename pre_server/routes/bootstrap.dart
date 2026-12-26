import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/auth.dart';
import 'package:pre_server/config_writer.dart';
import 'package:pre_server/protocol.dart';
import 'package:pre_server/server_context.dart';
import 'package:share/share.dart';

/// `POST /bootstrap` —— 首次启动、还没设置管理员密码时的公开入口。
///
/// 命令：
///
/// - `{"command": "status"}`：公开查询 `{"hasPassword": bool}`，首次配置页用它
///   决定显示「设置密码」还是「输入当前密码」。任何状态下都能调。
/// - `{"command": "set_password", "password": "..."}`：设置第一个管理员密码
///   （至少 8 位），写回 `config.toml`，并直接返回登录 token —— 客户端不用再
///   拿新密码走一次 `/login`。只在还没设密码时可用。
///
/// 密码一旦设好，`set_password` 就永久返回 409 `already_configured`；之后改密码
/// 要走 `/api/advanced` 的 `set_password`（需要提权 token）。
Future<Response> onRequest(RequestContext context) =>
    handleWire(() => _handle(context));

Future<Response> _handle(RequestContext context) async {
  final request = await WireRequest.read(context);
  final serverContext = context.read<ServerContext>();

  // status 是公开的，什么状态都能问；只回答“有没有密码”，不泄露别的。
  if (request.command == WireCommand.bootstrapStatus) {
    return wireOk({WireKey.hasPassword: serverContext.hasPassword});
  }

  if (serverContext.hasPassword) {
    return wireFail(
      HttpStatus.conflict,
      WireError.alreadyConfigured,
      'The server already has a password.',
    );
  }
  if (request.command != WireCommand.bootstrapSetPassword) {
    throw WireException.invalidCommand('Unknown command: ${request.command}');
  }

  final password = request.requiredString(WireKey.password);
  if (password.length < 8) {
    throw WireException.invalidArgument(
      'Password must be at least 8 characters.',
    );
  }

  await writeConfig(
    {WireConfig.password: password, WireConfig.passwordChanged: true},
    path: configPathOf(serverContext),
    comments: {WireConfig.password: '管理密码：UI 登录和高级操作二次验证都用它。'},
  );
  serverContext
    ..config[WireConfig.password] = password
    ..config[WireConfig.passwordChanged] = true;

  final token = generateToken();
  serverContext.allowedTokens.add(token);
  return wireOk({WireKey.token: token});
}
