import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pre_server/job_manager.dart';
import 'package:pre_server/job_store.dart';
import 'package:pre_server/server_context.dart';
import 'package:share/share.dart';
import 'package:test/test.dart';

import '../../routes/api/jobs.dart' as route;

class _MockRequestContext extends Mock implements RequestContext {}

class _MockRequest extends Mock implements Request {}

void main() {
  late Directory tempDir;
  late JobStore store;
  late JobManager jobs;
  late ServerContext serverContext;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('jobs_route_test');
    store = JobStore(tempDir.path)..open();
    jobs = JobManager(store);
    serverContext = ServerContext()..addData('jobs', jobs);
  });

  tearDown(() {
    jobs.shutdown();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  RequestContext contextFor(Map<String, dynamic> body) {
    final request = _MockRequest();
    when(() => request.method).thenReturn(HttpMethod.post);
    when(() => request.body()).thenAnswer((_) async => jsonEncode(body));
    when(
      () => request.uri,
    ).thenReturn(Uri.parse('http://localhost/api/jobs'));

    final context = _MockRequestContext();
    when(() => context.read<ServerContext>()).thenReturn(serverContext);
    when(() => context.request).thenReturn(request);
    return context;
  }

  Future<Map<String, dynamic>> envelopeOf(Response response) async =>
      jsonDecode(await response.body()) as Map<String, dynamic>;

  test('get 返回已完成任务的 status/result', () async {
    jobs.register('work', (job, progress) async {
      progress.report(0.5, 'half');
      return {WireKey.version: 'v2', WireKey.created: true};
    });
    final job = jobs.enqueue('work', {});
    await jobs.waitForJob(job.id);

    final response = await route.onRequest(
      contextFor({WireKey.command: WireCommand.jobGet, WireKey.jobId: job.id}),
    );
    expect(response.statusCode, HttpStatus.ok);
    final envelope = await envelopeOf(response);
    final data = envelope[WireKey.data] as Map<String, dynamic>;
    final record = data[WireKey.job] as Map<String, dynamic>;
    expect(record[WireKey.id], job.id);
    expect(record[WireKey.status], WireJobStatus.succeeded);
    expect(record[WireKey.result], {
      WireKey.version: 'v2',
      WireKey.created: true,
    });
    expect(record[WireKey.progress], 1);
    expect(record['payload'], isNull);
  });

  test('get 不存在的 job 返回 404，缺少/非法 id 返回 400', () async {
    final missing = await route.onRequest(
      contextFor({WireKey.command: WireCommand.jobGet, WireKey.jobId: 999}),
    );
    expect(missing.statusCode, HttpStatus.notFound);

    final invalid = await route.onRequest(
      contextFor({WireKey.command: WireCommand.jobGet}),
    );
    expect(invalid.statusCode, HttpStatus.badRequest);
  });

  test('list 按 id 倒序并受 limit 限制', () async {
    jobs.register('work', (job, progress) async => {});
    final first = jobs.enqueue('work', {});
    final second = jobs.enqueue('work', {});
    await jobs.waitForIdle();

    final response = await route.onRequest(
      contextFor({WireKey.command: WireCommand.jobList, WireKey.limit: 1}),
    );
    final envelope = await envelopeOf(response);
    final data = envelope[WireKey.data] as Map<String, dynamic>;
    final records = (data[WireKey.jobs] as List).cast<Map<String, dynamic>>();
    expect(records, hasLength(1));
    expect(records.single[WireKey.id], second.id);
    expect(first.id, lessThan(second.id));
  });

  test('任务库缺失时返回 500 not_configured', () async {
    serverContext = ServerContext();
    final response = await route.onRequest(
      contextFor({WireKey.command: WireCommand.jobList}),
    );
    expect(response.statusCode, HttpStatus.internalServerError);
  });
}
