import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/core/api/advanced_repository.dart';
import 'package:pre_ui/core/api/api_client.dart';
import 'package:share/share.dart';

class _AdvancedApiClient extends ApiClient {
  final List<Map<String, dynamic>> posted = [];

  @override
  Future<ApiResponse> post(
    String path,
    Map<String, dynamic> body, {
    bool authorize = false,
  }) async {
    posted.add(Map<String, dynamic>.of(body));
    return ApiResponse(
      202,
      jsonEncode({
        WireKey.ok: true,
        WireKey.data: {
          WireKey.job: {
            WireKey.id: 3,
            WireKey.status: WireJobStatus.succeeded,
            WireKey.result: {WireKey.version: 'copy-1', WireKey.created: true},
          },
        },
      }),
    );
  }
}

void main() {
  test('copyFrom 把 202 job 的 result 映射回 CopyFromResult', () async {
    final client = _AdvancedApiClient();
    final repository = AdvancedRepository(client: client);

    final result = await repository.copyFrom('elevated-token');

    expect(result.version, 'copy-1');
    expect(result.created, isTrue);
    expect(client.posted.single[WireKey.command], WireCommand.advancedCopyFrom);
    expect(client.posted.single[WireKey.elevatedToken], 'elevated-token');
  });
}
