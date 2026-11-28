import 'dart:math';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/server_context.dart';
import 'package:share/share.dart';

/// 鉴权角色。
///
/// 两种凭证走同一个请求头、同一种方案（`Authorization: Bearer <token>`），
/// 区别只在“这枚 token 是谁”：
///
/// - [admin]：登录（POST /login）换来的 token，用于 `/api/*`；
/// - [download]：`config.toml` 里配置的 `downloadCode`，用于 `/download/*`。
enum WireRole {
  /// 登录换来的 token：可访问 `/api/*`。
  admin,

  /// `config.toml` 里的 `downloadCode`：只可访问 `/download/*`。
  download,
}

/// 从请求头取 Bearer token；头名与方案都不区分大小写，格式不对返回 null。
String? bearerToken(Request request) {
  final raw = _header(request, Wire.authHeader);
  if (raw == null) {
    return null;
  }
  final value = raw.trim();
  final scheme = Wire.authScheme.toLowerCase();
  if (!value.toLowerCase().startsWith(scheme)) {
    return null;
  }
  final token = value.substring(scheme.length).trim();
  return token.isEmpty ? null : token;
}

/// 按名字取请求头，忽略大小写（不同客户端的大小写习惯不一样）。
String? _header(Request request, String name) {
  final wanted = name.toLowerCase();
  for (final entry in request.headers.entries) {
    if (entry.key.toLowerCase() == wanted) {
      return entry.value;
    }
  }
  return null;
}

/// 下载码：`config.toml` 的 `downloadCode`。
String? downloadCode(Map<String, dynamic> config) {
  final value = config[WireConfig.downloadCode];
  return value is String && value.isNotEmpty ? value : null;
}

/// token 对应的角色；不认识的 token 返回 null。
WireRole? roleOfToken(ServerContext context, String? token) {
  if (token == null) {
    return null;
  }
  if (context.allowedTokens.contains(token)) {
    return WireRole.admin;
  }
  if (token == downloadCode(context.config)) {
    return WireRole.download;
  }
  return null;
}

/// 请求当前携带的角色（没有凭证时为 null）。
WireRole? roleOfRequest(ServerContext context, Request request) =>
    roleOfToken(context, bearerToken(request));

/// 生成 32 位十六进制 token（用平台安全随机源）。
///
/// 登录 token 和高级设置的短期提权 token 都用它。
String generateToken() {
  final random = Random.secure();
  return List.generate(
    16,
    (i) => random.nextInt(256),
  ).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
}
