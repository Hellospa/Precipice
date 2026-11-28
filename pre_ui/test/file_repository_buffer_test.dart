import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/core/api/api_client.dart';
import 'package:pre_ui/core/api/file_repository.dart';
import 'package:share/share.dart';

/// 直接返回固定 body 的假 ApiClient，用来验证请求形状与响应解析。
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
  test('listBuffer 解析服务端返回的任务，并带上版本参数', () async {
    final client = _StubApiClient(
      _envelope({
        WireKey.buffers: [
          {
            WireKey.version: 'v1',
            WireKey.pending: 2,
            WireKey.updatedAt: '2026-11-02T12:00:00.000',
            WireKey.tasks: [
              {WireKey.path: 'mods/a.jar', WireKey.operation: 'add'},
              {
                WireKey.path: 'mods/b.jar',
                WireKey.operation: 'changeSyncMode',
                WireKey.syncMode: 'ignore',
              },
            ],
          },
        ],
      }),
    );
    final repository = FileRepository(client: client);

    final tasks = await repository.listBuffer(version: 'v1');

    expect(client.lastPath, WireEndpoint.buffer);
    expect(client.lastBody![WireKey.command], WireCommand.bufferList);
    expect(client.lastBody![WireKey.version], 'v1');
    expect(tasks, hasLength(2));
    expect(tasks[0].path, 'mods/a.jar');
    expect(tasks[0].operation, 'add');
    expect(tasks[1].syncMode, SyncMode.ignore);
  });

  test('listBuffer 在没有缓冲区记录时返回空列表', () async {
    final repository = FileRepository(
      client: _StubApiClient(_envelope({WireKey.buffers: []})),
    );

    expect(await repository.listBuffer(version: 'v1'), isEmpty);
  });

  test('publishBuffer 返回 applied 数量和新版本名', () async {
    final client = _StubApiClient(
      _envelope({WireKey.version: 'update-1', WireKey.applied: 3}),
    );
    final repository = FileRepository(client: client);

    final result = await repository.publishBuffer(version: 'v1');
    expect(result.applied, 3);
    expect(result.version, 'update-1');
    expect(client.lastBody![WireKey.command], WireCommand.bufferPublish);
    expect(client.lastBody![WireKey.version], 'v1');
  });

  test('discardBuffer 返回 discarded 数量', () async {
    final client = _StubApiClient(
      _envelope({WireKey.version: 'v1', WireKey.discarded: 2}),
    );
    final repository = FileRepository(client: client);

    expect(await repository.discardBuffer(version: 'v1'), 2);
    expect(client.lastBody![WireKey.command], WireCommand.bufferDiscard);
  });
}
