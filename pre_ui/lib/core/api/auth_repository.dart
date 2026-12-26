import 'package:share/share.dart';

import '../storage/session_store.dart';
import 'api_client.dart';
import 'api_exception.dart';

enum AuthOutcome {
  success,
  alreadyAuthenticated,
  invalidCredentials,

  /// 服务端还没设置密码（`/login` 返回 409 `not_configured`）：
  /// 客户端要去首次配置页设置一个密码。
  needsSetup,
  connectivityError,
}

class LoginResult {
  const LoginResult(this.outcome, {this.token});

  final AuthOutcome outcome;
  final String? token;
}

class AuthRepository {
  AuthRepository({ApiClient? client}) : _client = client ?? ApiClient();

  final ApiClient _client;

  Future<LoginResult> login(String password) async {
    final response = await _client.post(WireEndpoint.login, {
      WireKey.command: WireCommand.login,
      WireKey.password: password,
    }, authorize: true);

    try {
      final data = response.unwrapEnvelope() as Map<String, dynamic>;
      final token = data[WireKey.token] as String?;
      if (token != null) {
        await SessionStore.instance.saveToken(token);
      }
      return const LoginResult(AuthOutcome.success);
    } on ApiException catch (error) {
      // 服务端用错误码表达“已登录”，不再靠匹配提示文案。
      if (error.code == ApiErrorCode.alreadyAuthenticated) {
        return const LoginResult(AuthOutcome.alreadyAuthenticated);
      }
      // 服务端还没设密码：任何密码都进不去，引导到首次配置页。
      if (error.wireCode == WireError.notConfigured) {
        return const LoginResult(AuthOutcome.needsSetup);
      }
      rethrow;
    }
  }

  /// 服务端有没有设置过管理员密码（公开的 `/bootstrap status`）。
  ///
  /// 首次配置页用它决定先显示「设置密码」还是「输入当前密码」。
  Future<bool> hasPassword() async {
    final response = await _client.post(WireEndpoint.bootstrap, {
      WireKey.command: WireCommand.bootstrapStatus,
    });
    final data = response.unwrapEnvelope();
    return data is Map && data[WireKey.hasPassword] == true;
  }

  /// 服务端还没设置密码时，用它设置第一个密码。
  ///
  /// 成功后直接拿到登录 token 并保存，调用方不用再走一次 [login]。
  Future<void> setInitialPassword(String password) async {
    final response = await _client.post(WireEndpoint.bootstrap, {
      WireKey.command: WireCommand.bootstrapSetPassword,
      WireKey.password: password,
    });

    final data = response.unwrapEnvelope() as Map<String, dynamic>;
    final token = data[WireKey.token] as String? ?? '';
    if (token.isEmpty) {
      throw StateError('服务端没有返回登录 token。');
    }
    await SessionStore.instance.saveToken(token);
  }
}
