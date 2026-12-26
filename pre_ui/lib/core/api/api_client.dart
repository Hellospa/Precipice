import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart'
    show kDebugMode, kIsWeb, visibleForTesting;
import 'package:http/http.dart' as http;
import 'package:share/share.dart';

import '../storage/session_store.dart';
import 'api_exception.dart';

/// 本机默认地址：开发 / 桌面 / 移动 / 测试用它。
const String _localAddress = 'localhost:${Wire.defaultServerPort}';

/// 默认后端地址（不含协议），形如 `host:port`。
///
/// - **正式 Web 构建**：用页面自己的 origin —— 页面就是这台服务端发出来的，
///   所以从哪台机器打开、用 http 还是 https 打开，接口都打到同一个地址。
/// - **开发 / 桌面 / 移动 / 测试**：页面不在后端上（`flutter run -d chrome` 时
///   `Uri.base` 是 dev server，VM 上是 `file://` 路径），退回 `localhost:9000`。
///
/// 想显式指定地址时，直接给 [ApiClient] 传 `address`。
String defaultServerAddress() {
  if (!kIsWeb || kDebugMode) {
    return _localAddress;
  }
  return addressFromOrigin(Uri.base) ?? _localAddress;
}

/// 从页面 origin 推出 `host:port`；不是 http(s) 页面（例如 `file://`）时返回 `null`。
///
/// 端口一律显式带上（80/443 也带）：页面从哪个端口来，接口就打回哪个端口，
/// 免得 https 探测跑到同主机另一个端口上。`Uri.host` 会去掉 IPv6 的方括号，
/// 拼回去时要补上。
@visibleForTesting
String? addressFromOrigin(Uri base) {
  if ((base.scheme != 'http' && base.scheme != 'https') || base.host.isEmpty) {
    return null;
  }
  final host = base.host.contains(':') ? '[${base.host}]' : base.host;
  return '$host:${base.port}';
}

const Duration _defaultTimeout = Duration(seconds: 20);

/// 原始二进制 blob 上传单独放宽超时；大文件在慢网络下可能需要很久。
const Duration _defaultUploadTimeout = Duration(minutes: 30);

/// 每个地址已经试通的协议（`https` / `http`）。
///
/// 登录、文件、版本三个仓库各有一个 [ApiClient]，缓存放在这里才能共用：
/// 一次请求试出协议后，同一页面里的后续请求直接用它，不再每个请求都白试一次 https。
final Map<String, String> _workingSchemes = <String, String>{};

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
///
/// 协议不写死在地址里：先按 https 发，连接/握手失败再换 http 重发一次；
/// 服务端只要有响应（哪怕是 4xx/5xx）就认为这个协议可用，不再换。
/// 这样同一份构建既能连开了 HTTPS 的服务端，也能连只开 HTTP 的服务端。
class ApiClient {
  ApiClient({String? address, this.timeout = _defaultTimeout})
    : address = address ?? defaultServerAddress();

  /// 服务端地址，形如 `host:port`。
  ///
  /// 缺省值见 [defaultServerAddress]；也接受带 `http://` / `https://` 前缀、
  /// 或结尾带 `/` 的写法（会去掉）：协议由连接结果决定，这里只留 host:port。
  final String address;
  final Duration timeout;

  Future<ApiResponse> post(
    String path,
    Map<String, dynamic> body, {
    bool authorize = false,
  }) async {
    final normalizedPath = path.replaceFirst(RegExp(r'^/+'), '');
    final host = _normalizeAddress(address);

    String? token;
    if (authorize) {
      token = await SessionStore.instance.readToken();
    }

    for (final scheme in _schemesFor(host)) {
      final url = '$scheme://$host/$normalizedPath';
      try {
        final response = await http
            .post(
              Uri.parse(url),
              headers: {
                'Content-Type': 'application/json',
                if (token != null)
                  Wire.authHeader: '${Wire.bearerPrefix}$token',
              },
              body: jsonEncode(body),
            )
            .timeout(timeout);
        // 这一次的协议能用：同一地址的后续请求直接照它来。
        _workingSchemes[host] = scheme;
        return ApiResponse(response.statusCode, response.body);
      } on TimeoutException {
        // Future.timeout 分不清“连不上”和“响应太慢”；为了不让非幂等命令
        // （publish 之类）被重发两次，超时一律不换协议 —— 和 Java 端保持一致。
        throw ApiException.timeout(host);
      } catch (_) {
        // 连接/握手失败（服务端没开 TLS、证书不受信任、端口不通）：
        // 清掉这个地址的协议缓存，换另一种再试。服务端只要有响应就不会走到这里。
        _workingSchemes.remove(host);
      }
    }

    throw ApiException.network(host);
  }

  /// 把 [bytes] 作为原始二进制 body 上传（`PUT`），不经过 JSON 编码。
  ///
  /// 只用于内容寻址的 blob PUT：重复发送同一份字节是幂等的，所以连接失败时
  /// 沿用和 [post] 一样的 https → http 尝试规则是安全的。
  Future<ApiResponse> putBytes(
    String path,
    List<int> bytes, {
    bool authorize = false,
    Duration timeout = _defaultUploadTimeout,
  }) async {
    final normalizedPath = path.replaceFirst(RegExp(r'^/+'), '');
    final host = _normalizeAddress(address);
    String? token;
    if (authorize) {
      token = await SessionStore.instance.readToken();
    }

    for (final scheme in _schemesFor(host)) {
      final url = Uri.parse('$scheme://$host/$normalizedPath');
      try {
        final response = await http
            .put(
              url,
              headers: {
                'Content-Type': 'application/octet-stream',
                if (token != null)
                  Wire.authHeader: '${Wire.bearerPrefix}$token',
              },
              body: bytes,
            )
            .timeout(timeout);
        _workingSchemes[host] = scheme;
        return ApiResponse(response.statusCode, response.body);
      } on TimeoutException {
        throw ApiException.timeout(host);
      } catch (_) {
        _workingSchemes.remove(host);
      }
    }

    throw ApiException.network(host);
  }

  /// 只取状态码的存在性探测（用于上传前跳过已有 blob）。
  Future<int> head(String path, {bool authorize = false}) async {
    final normalizedPath = path.replaceFirst(RegExp(r'^/+'), '');
    final host = _normalizeAddress(address);
    String? token;
    if (authorize) {
      token = await SessionStore.instance.readToken();
    }

    for (final scheme in _schemesFor(host)) {
      final url = Uri.parse('$scheme://$host/$normalizedPath');
      try {
        final response = await http
            .head(
              url,
              headers: {
                if (token != null)
                  Wire.authHeader: '${Wire.bearerPrefix}$token',
              },
            )
            .timeout(_defaultTimeout);
        _workingSchemes[host] = scheme;
        return response.statusCode;
      } on TimeoutException {
        throw ApiException.timeout(host);
      } catch (_) {
        _workingSchemes.remove(host);
      }
    }

    throw ApiException.network(host);
  }

  /// 这次请求按什么顺序试协议：上次成功的排前面，还没成功过就先 https。
  List<String> _schemesFor(String host) {
    return _workingSchemes[host] == 'http'
        ? const <String>['http', 'https']
        : const <String>['https', 'http'];
  }

  /// 去掉可能带的 `http://` / `https://` 前缀和结尾的 `/`，只留 `host:port`。
  static String _normalizeAddress(String address) {
    var value = address.trim();
    final lower = value.toLowerCase();
    if (lower.startsWith('https://')) {
      value = value.substring('https://'.length);
    } else if (lower.startsWith('http://')) {
      value = value.substring('http://'.length);
    }
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return value;
  }
}
