import 'package:share/share.dart';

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

  /// 已登录状态下又提交登录（服务端 `already_authenticated`）。
  alreadyAuthenticated,
  server,
  unknown,
}

class ApiException implements Exception {
  ApiException({
    required this.code,
    this.statusCode,
    this.params = const {},
    this.wireCode,
  });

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

  /// 按服务端统一错误信封（`error.code`）归类；码不认识时退回看状态码。
  factory ApiException.wire({
    required int statusCode,
    String? code,
    String? message,
  }) {
    return ApiException(
      code: _codeForWire(code) ?? _codeForStatus(statusCode),
      statusCode: statusCode,
      params: {if (message != null) 'message': message},
      wireCode: code,
    );
  }

  final ApiErrorCode code;
  final int? statusCode;

  /// 服务端返回的原始错误码（[WireError] 里的取值），便于排错。
  final String? wireCode;

  /// 本地化时需要的参数，例如 `{'serverUrl': 'localhost:9000'}`。
  final Map<String, Object?> params;

  bool get isNetwork =>
      code == ApiErrorCode.network || code == ApiErrorCode.timeout;

  @override
  String toString() =>
      'ApiException(${code.name}, $statusCode'
      '${wireCode == null ? '' : ', $wireCode'})';

  static ApiErrorCode? _codeForWire(String? wireCode) {
    switch (wireCode) {
      case WireError.unauthorized:
      case WireError.invalidCredentials:
        return ApiErrorCode.unauthorized;
      case WireError.alreadyAuthenticated:
        return ApiErrorCode.alreadyAuthenticated;
      case WireError.notFound:
        return ApiErrorCode.notFound;
      case WireError.invalidCommand:
      case WireError.invalidArgument:
      case WireError.tooManyFiles:
      case WireError.hashMismatch:
      case WireError.sizeMismatch:
      case WireError.jobInProgress:
        return ApiErrorCode.badRequest;
      case WireError.internalError:
      case WireError.blobMissing:
      case WireError.notConfigured:
        return ApiErrorCode.server;
      default:
        return null;
    }
  }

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
