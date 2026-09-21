import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../storage/session_store.dart';
import 'api_exception.dart';

const String serverBaseUrl = 'http://localhost:9000';

const Duration _defaultTimeout = Duration(seconds: 20);

/// 一次 HTTP 响应的轻量封装，只携带状态码与原始 body。
class ApiResponse {
  ApiResponse(this.statusCode, this.body);

  final int statusCode;
  final String body;

  bool get ok => statusCode >= 200 && statusCode < 300;
}

/// 负责发请求、拼 URL、附 token、超时与传输层异常转换。
class ApiClient {
  ApiClient({this.baseUrl = serverBaseUrl, this.timeout = _defaultTimeout});

  final String baseUrl;
  final Duration timeout;

  Future<ApiResponse> post(
    String path,
    Map<String, dynamic> body, {
    bool authorize = false,
  }) async {
    final normalizedPath = path.replaceFirst(RegExp(r'^/+'), '');
    final uri = Uri.parse('$baseUrl/$normalizedPath');

    String? token;
    if (authorize) {
      token = await SessionStore.instance.readToken();
    }

    try {
      final response = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              if (token != null) 'Authorization': 'Bearer $token',
            },
            body: jsonEncode(body),
          )
          .timeout(timeout);
      return ApiResponse(response.statusCode, response.body);
    } on TimeoutException {
      throw ApiException.timeout(baseUrl);
    } catch (_) {
      throw ApiException.network(baseUrl);
    }
  }
}
