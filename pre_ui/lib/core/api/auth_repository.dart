import 'dart:convert';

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
    final response = await _client.post('login', {
      'password': password,
    }, authorize: true);

    switch (response.statusCode) {
      case 200:
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final token = data['token'] as String?;
        if (token != null) {
          await SessionStore.instance.saveToken(token);
        }
        return const LoginResult(AuthOutcome.success);
      case 400:
        // 服务端在请求已带有效 token 时返回 400 “Already authenticated”。
        if (_isAlreadyAuthenticated(response.body)) {
          return const LoginResult(AuthOutcome.alreadyAuthenticated);
        }
        throw ApiException.http(400);
      case 401:
        throw ApiException.http(401);
      default:
        throw ApiException.http(response.statusCode);
    }
  }

  bool _isAlreadyAuthenticated(String body) {
    try {
      final data = jsonDecode(body) as Map<String, dynamic>;
      return (data['error'] as String?)?.contains('Already authenticated') ??
          false;
    } catch (_) {
      return false;
    }
  }
}
