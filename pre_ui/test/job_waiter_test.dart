import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/core/api/api_client.dart';
import 'package:pre_ui/core/api/api_exception.dart';
import 'package:pre_ui/core/api/job_waiter.dart';
import 'package:share/share.dart';

class _JobApiClient extends ApiClient {
  _JobApiClient(this.responses);

  final List<ApiResponse> responses;
  final List<Map<String, dynamic>> posted = [];
  final List<(String, bool)> paths = [];

  @override
  Future<ApiResponse> post(
    String path,
    Map<String, dynamic> body, {
    bool authorize = false,
  }) async {
    paths.add((path, authorize));
    posted.add(Map<String, dynamic>.of(body));
    return responses.removeAt(0);
  }
}

String _jobEnvelope(Map<String, dynamic> job) => jsonEncode({
  WireKey.ok: true,
  WireKey.data: {WireKey.job: job},
});

void main() {
  test('已成功的初始 job 立即返回 result，不再发查询', () async {
    final client = _JobApiClient([]);
    final result = await waitForJobResult(client, {
      WireKey.id: 1,
      WireKey.status: WireJobStatus.succeeded,
      WireKey.result: {WireKey.version: 'v2'},
    }, pollInterval: Duration.zero);

    expect(result, {WireKey.version: 'v2'});
    expect(client.paths, isEmpty);
  });

  test('queued 的 job 通过 /api/jobs get 轮询到 succeeded', () async {
    final client = _JobApiClient([
      ApiResponse(
        200,
        _jobEnvelope({
          WireKey.id: 5,
          WireKey.status: WireJobStatus.running,
          WireKey.progress: 0.4,
        }),
      ),
      ApiResponse(
        200,
        _jobEnvelope({
          WireKey.id: 5,
          WireKey.status: WireJobStatus.succeeded,
          WireKey.result: {WireKey.version: 'update-5', WireKey.applied: 3},
        }),
      ),
    ]);

    final result = await waitForJobResult(client, {
      WireKey.id: 5,
      WireKey.status: WireJobStatus.queued,
    }, pollInterval: Duration.zero);

    expect(result, {WireKey.version: 'update-5', WireKey.applied: 3});
    expect(client.paths, [
      (WireEndpoint.jobs, true),
      (WireEndpoint.jobs, true),
    ]);
    expect(client.posted, [
      {WireKey.command: WireCommand.jobGet, WireKey.jobId: 5},
      {WireKey.command: WireCommand.jobGet, WireKey.jobId: 5},
    ]);
  });

  test('failed 的 job 抛出带服务端错误码与说明的 ApiException', () async {
    final client = _JobApiClient([]);
    await expectLater(
      waitForJobResult(client, {
        WireKey.id: 6,
        WireKey.status: WireJobStatus.failed,
        WireKey.errorCode: 'copy_failed',
        WireKey.errorMessage: 'directory not found',
      }, pollInterval: Duration.zero),
      throwsA(
        isA<ApiException>()
            .having((error) => error.wireCode, 'wireCode', 'copy_failed')
            .having(
              (error) => error.params['message'],
              'message',
              'directory not found',
            ),
      ),
    );
  });
}
