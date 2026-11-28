import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/core/api/api_client.dart';
import 'package:pre_ui/core/api/api_exception.dart';
import 'package:share/share.dart';

/// 用真实的本机 HTTP 服务端验证“先 https、连不上退回 http”，不 mock 传输层。
void main() {
  late HttpServer plainServer;
  late String plainAddress;

  setUp(() async {
    plainServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    plainAddress = '127.0.0.1:${plainServer.port}';
    plainServer.listen((request) async {
      final body = jsonEncode({
        WireKey.ok: true,
        WireKey.data: {WireKey.currentVersion: 'v-http'},
      });
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(body);
      await request.response.close();
    });
  });

  tearDown(() async {
    await plainServer.close(force: true);
  });

  test('非 Web 环境默认地址是 localhost:9000', () {
    expect(defaultServerAddress(), 'localhost:${Wire.defaultServerPort}');
    expect(ApiClient().address, 'localhost:${Wire.defaultServerPort}');
  });

  test('Web 默认地址跟随页面 origin', () {
    expect(
      addressFromOrigin(Uri.parse('http://192.168.1.10:9000/#/')),
      '192.168.1.10:9000',
    );
    expect(
      addressFromOrigin(Uri.parse('https://sync.example.com:9000/')),
      'sync.example.com:9000',
    );
    // 默认端口也要显式带上，否则 https 探测会跑到 443 去。
    expect(
      addressFromOrigin(Uri.parse('http://example.com/')),
      'example.com:80',
    );
    expect(
      addressFromOrigin(Uri.parse('https://example.com/')),
      'example.com:443',
    );
    // IPv6：Uri.host 不带方括号，拼回去要补上。
    expect(addressFromOrigin(Uri.parse('http://[::1]:9000/')), '[::1]:9000');
    // 非 Web 页面的 URI 不参与推导。
    expect(addressFromOrigin(Uri.parse('file:///C:/game/')), isNull);
  });

  test('明文 HTTP 服务端：https 连不上时自动退回 http', () async {
    final client = ApiClient(address: plainAddress);
    final response = await client.post(WireEndpoint.downloadVersion, {
      WireKey.command: WireCommand.downloadCurrentVersion,
    });

    expect(response.statusCode, HttpStatus.ok);
    final data = response.unwrapEnvelope() as Map<String, dynamic>;
    expect(data[WireKey.currentVersion], 'v-http');
  });

  test('地址带 http:// 前缀和结尾斜杠也能用', () async {
    final client = ApiClient(address: 'http://$plainAddress/');
    final response = await client.post(WireEndpoint.downloadVersion, {
      WireKey.command: WireCommand.downloadCurrentVersion,
    });

    expect(response.statusCode, HttpStatus.ok);
  });

  test('两种协议都连不上时抛 network 错误', () async {
    // 先占一个端口再释放，保证这个地址上没人监听。
    final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = probe.port;
    await probe.close();

    final client = ApiClient(
      address: '127.0.0.1:$port',
      timeout: const Duration(seconds: 5),
    );

    await expectLater(
      client.post(WireEndpoint.downloadVersion, {
        WireKey.command: WireCommand.downloadCurrentVersion,
      }),
      throwsA(
        isA<ApiException>().having(
          (error) => error.code,
          'code',
          ApiErrorCode.network,
        ),
      ),
    );
  });
}
