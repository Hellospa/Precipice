/// API 层错误码。
///
/// 这里只描述“发生了什么”，最终展示文案由 UI 层用
/// `AppLocalizations` 翻译，避免在 core 层写死语言。
enum ApiErrorCode {
  network,
  timeout,
  badRequest,
  unauthorized,
  notFound,
  server,
  unknown,
}

class ApiException implements Exception {
  ApiException({required this.code, this.statusCode, this.params = const {}});

  /// 传输层错误：连不上服务器。
  ApiException.network(String serverUrl)
    : this(code: ApiErrorCode.network, params: {'serverUrl': serverUrl});

  /// 传输层错误：请求超时。
  ApiException.timeout(String serverUrl)
    : this(code: ApiErrorCode.timeout, params: {'serverUrl': serverUrl});

  /// 按 HTTP 状态码归类。
  factory ApiException.http(int statusCode) {
    return ApiException(
      code: _codeForStatus(statusCode),
      statusCode: statusCode,
    );
  }

  final ApiErrorCode code;
  final int? statusCode;

  /// 本地化时需要的参数，例如 `{'serverUrl': 'http://localhost:9000'}`。
  final Map<String, Object?> params;

  bool get isNetwork =>
      code == ApiErrorCode.network || code == ApiErrorCode.timeout;

  @override
  String toString() => 'ApiException(${code.name}, $statusCode)';

  static ApiErrorCode _codeForStatus(int statusCode) {
    switch (statusCode) {
      case 400:
        return ApiErrorCode.badRequest;
      case 401:
      case 403:
        return ApiErrorCode.unauthorized;
      case 404:
        return ApiErrorCode.notFound;
      case 500:
        return ApiErrorCode.server;
      default:
        return ApiErrorCode.unknown;
    }
  }
}
