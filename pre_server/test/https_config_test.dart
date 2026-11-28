import 'dart:convert';
import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/https_config.dart';
import 'package:test/test.dart';
import 'package:toml/toml.dart' as toml;

/// 自签名测试证书（CN=localhost，仅测试用，不要拿去部署）：
/// 由 `openssl req -x509 -newkey rsa:2048 -nodes` 生成，私钥是 PKCS#8。
const _certFile = 'test/fixtures/tls/test_only_server.crt';
const _keyFile = 'test/fixtures/tls/test_only_server.key';

Map<String, dynamic> _parse(String source) =>
    toml.TomlDocument.parse(source).toMap();

void main() {
  group('HttpsConfig.fromConfig', () {
    test('没有 [https] 表时返回 null，继续走 HTTP', () {
      expect(HttpsConfig.fromConfig({'password': 'x'}), isNull);
    });

    test('enabled = false 时返回 null', () {
      final config = _parse('''
[https]
enabled = false
certFile = "$_certFile"
keyFile = "$_keyFile"
''');
      expect(HttpsConfig.fromConfig(config), isNull);
    });

    test('启用但缺少证书路径时抛错，不会悄悄退回 HTTP', () {
      final config = _parse('''
[https]
enabled = true
''');
      expect(
        () => HttpsConfig.fromConfig(config),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('certFile'),
          ),
        ),
      );
    });

    test('启用但证书文件不存在时抛错', () {
      final config = _parse('''
[https]
enabled = true
certFile = "no/such/server.crt"
keyFile = "$_keyFile"
''');
      expect(
        () => HttpsConfig.fromConfig(config),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('no/such/server.crt'),
          ),
        ),
      );
    });

    test('启用时读出证书/私钥路径，空密码视为未加密', () {
      final config = _parse('''
[https]
enabled = true
certFile = "$_certFile"
keyFile = "$_keyFile"
keyPassword = ""
''');
      final https = HttpsConfig.fromConfig(config);
      expect(https, isNotNull);
      expect(https!.certFile, _certFile);
      expect(https.keyFile, _keyFile);
      expect(https.keyPassword, isNull);
    });
  });

  group('HTTPS 监听', () {
    test('用配置里的证书起 HTTPS，客户端能完成握手并拿到响应', () async {
      final https = HttpsConfig.fromConfig(
        _parse('''
[https]
enabled = true
certFile = "$_certFile"
keyFile = "$_keyFile"
'''),
      )!;

      // 和服务端 main.dart 一样：把 SecurityContext 交给 dart_frog 的 serve。
      final server = await serve(
        (context) async => Response(body: 'ok'),
        InternetAddress.loopbackIPv4,
        0,
        securityContext: https.toSecurityContext(),
      );
      addTearDown(() => server.close(force: true));

      final client = HttpClient()
        ..badCertificateCallback = (certificate, host, port) => true;
      addTearDown(() => client.close(force: true));

      final request = await client.getUrl(
        Uri.parse('https://127.0.0.1:${server.port}/'),
      );
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();

      expect(response.statusCode, HttpStatus.ok);
      expect(body, 'ok');
    });

    test('私钥无效时抛 StateError，而不是带着半套 TLS 启动', () {
      const https = HttpsConfig(
        certFile: _certFile,
        keyFile: _certFile, // 把证书当私钥用
      );
      expect(https.toSecurityContext, throwsA(isA<StateError>()));
    });
  });
}
