import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/core/api/api_client.dart';
import 'package:pre_ui/core/api/file_repository.dart';
import 'package:share/share.dart';

/// 直接返回固定 body 的假 ApiClient，用来验证 read 的请求形状与响应解析。
class _StubApiClient extends ApiClient {
  _StubApiClient(this.responseBody);

  final String responseBody;
  String? lastPath;
  Map<String, dynamic>? lastBody;

  @override
  Future<ApiResponse> post(
    String path,
    Map<String, dynamic> body, {
    bool authorize = false,
  }) async {
    lastPath = path;
    lastBody = body;
    return ApiResponse(200, responseBody);
  }
}

String _envelope(Map<String, dynamic> data) =>
    jsonEncode({WireKey.ok: true, WireKey.data: data});

void main() {
  test('read 解析文本内容、大小与可编辑标志', () async {
    final client = _StubApiClient(
      _envelope({
        WireKey.path: 'config/a.toml',
        WireKey.size: 7,
        WireKey.binary: false,
        WireKey.tooLarge: false,
        WireKey.content: 'a = 1\n',
      }),
    );
    final repository = FileRepository(client: client);

    final file = await repository.read(path: 'config/a.toml', version: 'v1');

    expect(client.lastPath, WireEndpoint.finder);
    expect(client.lastBody![WireKey.command], WireCommand.fileRead);
    expect(client.lastBody![WireKey.path], 'config/a.toml');
    expect(client.lastBody![WireKey.version], 'v1');
    expect(file.content, 'a = 1\n');
    expect(file.size, 7);
    expect(file.binary, isFalse);
    expect(file.tooLarge, isFalse);
    expect(file.editable, isTrue);
  });

  test('read 对二进制 / 超大文件没有内容', () async {
    final client = _StubApiClient(
      _envelope({
        WireKey.path: 'mods/a.jar',
        WireKey.size: 123,
        WireKey.binary: true,
        WireKey.tooLarge: false,
      }),
    );
    final repository = FileRepository(client: client);

    final file = await repository.read(path: 'mods/a.jar');

    expect(file.content, isEmpty);
    expect(file.binary, isTrue);
    expect(file.editable, isFalse);
    // 没传版本时不带上 version，由服务端取当前版本。
    expect(client.lastBody!.containsKey(WireKey.version), isFalse);
  });
}
