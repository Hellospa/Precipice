import 'package:share/share.dart';

import '../storage/session_store.dart';
import 'api_client.dart';
import 'api_exception.dart';

enum AuthOutcome {
  success,
  alreadyAuthenticated,
  invalidCredentials,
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
      rethrow;
    }
  }
}
