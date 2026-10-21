import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:share/share.dart';

import '../storage/session_store.dart';
import 'api_exception.dart';

/// 后端地址。
///
/// 端口与 pcli 的 `--backend-port`、Dart Frog 的 `PORT` 默认值同源
/// （都看 `share/lib/wire.dart` 里的 `Wire.defaultServerPort`）。
const String serverBaseUrl = 'http://localhost:${Wire.defaultServerPort}';

const Duration _defaultTimeout = Duration(seconds: 20);

/// 一次 HTTP 响应的轻量封装，只携带状态码与原始 body。
class ApiResponse {
  ApiResponse(this.statusCode, this.body);

  final int statusCode;
  final String body;

  bool get ok => statusCode >= 200 && statusCode < 300;

  /// 拆统一信封：成功返回 `data`，失败抛 [ApiException]。
  ///
  /// 服务端的成功/失败形状由 `share/lib/wire.dart` 约定：
  /// `{"ok": true, "data": ...}` 或 `{"ok": false, "error": {"code", "message"}}`。
  Object? unwrapEnvelope() {
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      throw ApiException.http(statusCode);
    }
    if (decoded is! Map<String, dynamic>) {
      throw ApiException.http(statusCode);
    }
    if (decoded[WireKey.ok] == true) {
      return decoded[WireKey.data];
    }
    final error = decoded[WireKey.error];
    final isMap = error is Map<String, dynamic>;
    throw ApiException.wire(
      statusCode: statusCode,
      code: isMap ? error[WireKey.code] as String? : null,
      message: isMap ? error[WireKey.message] as String? : null,
    );
  }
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
              if (token != null)
                Wire.authHeader: '${Wire.bearerPrefix}$token',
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
