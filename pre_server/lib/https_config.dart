import 'dart:io';

import 'package:share/share.dart';

/// 服务端 HTTPS 配置，来自 `resources/config.toml` 的 `[https]` 表：
///
/// ```toml
/// [https]
/// enabled = true
/// certFile = "resources/certs/server.crt" # PEM 证书链：服务器证书在前，中间证书跟上
/// keyFile = "resources/certs/server.key"  # PEM 私钥（PKCS#8，未加密）
/// keyPassword = ""                        # 私钥加密时才需要
/// ```
///
/// 没有 `[https]` 表、或 `enabled` 不是 `true` 时 [fromConfig] 返回 null，
/// 服务器保持原来的 HTTP 行为 —— 老配置一行都不用改。
///
/// 证书/私钥路径相对于服务端的工作目录（和 `minecraftDir` 一样），
/// 也就是 pcli 启动 backend 时所在的 `pre_server/`。
class HttpsConfig {
  /// 配好的一条 HTTPS 配置：证书、私钥，以及可选的私钥密码。
  const HttpsConfig({
    required this.certFile,
    required this.keyFile,
    this.keyPassword,
  });

  /// PEM 证书链文件：第一段是服务器证书，后面可以跟中间证书。
  final String certFile;

  /// PEM 私钥文件（PKCS#8：`-----BEGIN PRIVATE KEY-----`）。
  final String keyFile;

  /// 加密私钥的密码；未加密的私钥为 null。
  final String? keyPassword;

  /// 读取并校验 `[https]` 表；未启用时返回 null。
  ///
  /// 启用但字段缺失、或证书/私钥文件不存在时抛 [StateError]（fail fast）：
  /// 不能悄悄退回 HTTP，否则用户以为已经加密、实际还在明文传输。
  static HttpsConfig? fromConfig(Map<String, dynamic> config) {
    final section = config[WireConfig.https];
    if (section is! Map || section[WireConfig.enabled] != true) {
      return null;
    }

    final certFile = _requireString(section, WireConfig.certFile);
    final keyFile = _requireString(section, WireConfig.keyFile);
    final rawPassword = section[WireConfig.keyPassword];
    final keyPassword = rawPassword is String && rawPassword.isNotEmpty
        ? rawPassword
        : null;

    for (final (name, path) in [
      (WireConfig.certFile, certFile),
      (WireConfig.keyFile, keyFile),
    ]) {
      if (!File(path).existsSync()) {
        throw StateError(
          'config.toml: [https] $name 指向的文件不存在: $path '
          '（相对路径以服务端工作目录为基准）',
        );
      }
    }

    return HttpsConfig(
      certFile: certFile,
      keyFile: keyFile,
      keyPassword: keyPassword,
    );
  }

  static String _requireString(Map<dynamic, dynamic> section, String key) {
    final value = section[key];
    if (value is! String || value.trim().isEmpty) {
      throw StateError('config.toml: [https] 已启用，但缺少 $key');
    }
    return value.trim();
  }

  /// 把 PEM 读进 [SecurityContext]。
  ///
  /// 交给 dart_frog 的 `serve(securityContext: ...)` 后，
  /// shelf 会改用 `HttpServer.bindSecure` 监听，即 HTTPS。
  SecurityContext toSecurityContext() {
    final context = SecurityContext();
    try {
      context
        ..useCertificateChain(certFile)
        ..usePrivateKey(keyFile, password: keyPassword);
    } catch (error) {
      // 证书/私钥文件对不上（或不是 PEM、密码错）时，dart:io 抛的类型不统一
      // （TlsException / ArgumentError / FileSystemException 都有），
      // 统一包成 StateError，启动日志里能直接看到是哪个文件出的问题。
      throw StateError(
        'config.toml: [https] 无法加载证书/私钥（$certFile / $keyFile）：$error',
      );
    }
    return context;
  }
}
