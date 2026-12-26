import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/core/api/api_client.dart';
import 'package:pre_ui/core/api/api_exception.dart';
import 'package:pre_ui/core/api/file_repository.dart';
import 'package:share/share.dart';

class _StubApiClient extends ApiClient {
  int headStatus = 404;
  final List<String> headPaths = [];
  final List<(String, bool)> headAuthorize = [];
  String? putPath;
  List<int>? putBody;
  bool? putAuthorize;
  String putResponseHash = 'a' * 64;
  final List<Map<String, dynamic>> postBodies = [];
  final List<ApiResponse> postQueue = [];

  @override
  Future<int> head(String path, {bool authorize = false}) async {
    headPaths.add(path);
    headAuthorize.add((path, authorize));
    return headStatus;
  }

  @override
  Future<ApiResponse> putBytes(
    String path,
    List<int> bytes, {
    bool authorize = false,
    Duration timeout = const Duration(minutes: 30),
  }) async {
    putPath = path;
    putBody = bytes;
    putAuthorize = authorize;
    return ApiResponse(
      200,
      jsonEncode({
        WireKey.ok: true,
        WireKey.data: {
          WireKey.blobHash: putResponseHash,
          WireKey.size: bytes.length,
          WireKey.existed: false,
        },
      }),
    );
  }

  @override
  Future<ApiResponse> post(
    String path,
    Map<String, dynamic> body, {
    bool authorize = false,
  }) async {
    postBodies.add(Map<String, dynamic>.of(body));
    return postQueue.removeAt(0);
  }
}

String _envelope(Map<String, dynamic> data) =>
    jsonEncode({WireKey.ok: true, WireKey.data: data});

void main() {
  test('blobExists 用 HEAD 查询哈希和大小，并带管理员鉴权', () async {
    final client = _StubApiClient()..headStatus = 404;
    final repository = FileRepository(client: client);
    final hash = 'a' * 64;

    expect(await repository.blobExists(hash, size: 12), isFalse);
    expect(client.headPaths, [
      '${WireEndpoint.blobs}/$hash?${WireKey.size}=12',
    ]);
    expect(client.headAuthorize.single.$2, isTrue);

    client.headStatus = 200;
    expect(await repository.blobExists(hash, size: 12), isTrue);

    client.headStatus = 401;
    await expectLater(
      repository.blobExists(hash, size: 12),
      throwsA(
        isA<ApiException>().having(
          (error) => error.code,
          'code',
          ApiErrorCode.unauthorized,
        ),
      ),
    );
  });

  test('uploadBlob 用原始 bytes PUT，不经过 JSON task 编码', () async {
    final bytes = <int>[0, 1, 2, 255, 254];
    final hash = 'b' * 64;
    final client = _StubApiClient()..putResponseHash = hash;
    final repository = FileRepository(client: client);

    await repository.uploadBlob(hash, bytes);

    expect(
      client.putPath,
      '${WireEndpoint.blobs}/$hash?${WireKey.size}=${bytes.length}',
    );
    expect(client.putBody, bytes);
    expect(client.putAuthorize, isTrue);
    expect(client.postBodies, isEmpty);
  });

  test('publishBuffer 解包 202 job，并返回任务 result 中的版本与数量', () async {
    final client = _StubApiClient();
    client.postQueue.add(
      ApiResponse(
        202,
        _envelope({
          WireKey.job: {
            WireKey.id: 7,
            WireKey.status: WireJobStatus.succeeded,
            WireKey.result: {WireKey.version: 'update-9', WireKey.applied: 2},
          },
        }),
      ),
    );
    final repository = FileRepository(client: client);

    final result = await repository.publishBuffer(version: 'v1');

    expect(result.applied, 2);
    expect(result.version, 'update-9');
    expect(
      client.postBodies.single[WireKey.command],
      WireCommand.bufferPublish,
    );
    expect(client.postBodies.single[WireKey.version], 'v1');
  });
}
