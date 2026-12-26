import 'dart:async';
import 'dart:io';

import 'package:pre_server/job_manager.dart';
import 'package:pre_server/job_store.dart';
import 'package:pre_server/protocol.dart';
import 'package:share/share.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempDir;
  late JobStore store;
  late JobManager jobs;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('job_manager_test');
    store = JobStore(tempDir.path)..open();
    jobs = JobManager(store);
  });

  tearDown(() {
    jobs.shutdown();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('任务串行执行，记录进度和结果，处理顺序与入队一致', () async {
    final gate = Completer<void>();
    final events = <String>[];
    jobs.register('slow', (job, progress) async {
      events.add('slow-start');
      progress.report(0.25, 'first quarter');
      await gate.future;
      events.add('slow-end');
      return {WireKey.result: job.payload[WireKey.version]};
    });
    jobs.register('fast', (job, progress) async {
      events.add('fast');
      return {WireKey.result: 'second'};
    });

    final slow = jobs.enqueue('slow', {WireKey.version: 'v1'});
    final fast = jobs.enqueue('fast', {});
    expect(slow.status, WireJobStatus.queued);
    expect(jobs.hasActive, isTrue);

    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(jobs.getJob(slow.id)!.status, WireJobStatus.running);
    expect(jobs.getJob(slow.id)!.message, 'first quarter');
    expect(jobs.getJob(fast.id)!.status, WireJobStatus.queued);

    gate.complete();
    await jobs.waitForIdle();
    expect(events, ['slow-start', 'slow-end', 'fast']);
    expect(jobs.hasActive, isFalse);

    final doneSlow = jobs.getJob(slow.id)!;
    expect(doneSlow.status, WireJobStatus.succeeded);
    expect(doneSlow.progress, 1);
    expect(doneSlow.result, {WireKey.result: 'v1'});
    expect(doneSlow.startedAt, isNotNull);
    expect(doneSlow.finishedAt, isNotNull);
    expect(jobs.getJob(fast.id)!.result, {WireKey.result: 'second'});
    expect(jobs.recent().map((job) => job.id), [fast.id, slow.id]);
  });

  test('WireException 和未知异常都会变成 failed 终态', () async {
    jobs.register('wire-error', (job, progress) async {
      progress.report(0.4, 'halfway');
      throw WireException(
        HttpStatus.conflict,
        'custom_failure',
        'cannot do it',
      );
    });
    jobs.register('crash', (job, progress) async {
      throw StateError('unexpected');
    });

    final first = await jobs.waitForJob(
      jobs.enqueue('wire-error', {}).id,
    );
    expect(first.status, WireJobStatus.failed);
    expect(first.errorCode, 'custom_failure');
    expect(first.errorMessage, 'cannot do it');
    expect(first.progress, 0.4);
    expect(first.result, isNull);

    final second = await jobs.waitForJob(jobs.enqueue('crash', {}).id);
    expect(second.status, WireJobStatus.failed);
    expect(second.errorCode, WireError.internalError);
    expect(second.errorMessage, contains('unexpected'));
  });

  test('recoverInterrupted 把重启前 queued/running 的任务标成 failed', () async {
    final runningId = store.createJob(type: 'copy_from', payload: {});
    final running = store.claimNextQueued();
    expect(running!.id, runningId);
    final queuedId = store.createJob(type: 'publish_buffer', payload: {});

    final recovered = JobManager(store)..recoverInterrupted();
    for (final id in [runningId, queuedId]) {
      final job = store.getJob(id)!;
      expect(job.status, WireJobStatus.failed);
      expect(job.errorCode, 'interrupted');
      expect(job.errorMessage, contains('restarted'));
      expect(job.finishedAt, isNotNull);
    }
    recovered.shutdown();
  });

  test('任务记录与结果持久化，重新打开数据库仍能查询', () async {
    jobs.register('work', (job, progress) async {
      progress.report(0.8, 'almost');
      return {WireKey.applied: 3};
    });
    final job = jobs.enqueue('work', {WireKey.version: 'v1'});
    final done = await jobs.waitForJob(job.id);
    expect(done.status, WireJobStatus.succeeded);

    final reopened = JobStore(tempDir.path)..open();
    final record = reopened.getJob(job.id)!;
    expect(record.status, WireJobStatus.succeeded);
    expect(record.result, {WireKey.applied: 3});
    expect(record.message, 'almost');
    reopened.close();
  });

  test('shutdown 把未完成任务记为失败并关闭任务库', () async {
    final gate = Completer<void>();
    jobs.register('hang', (job, progress) async {
      await gate.future;
      return {};
    });
    final job = jobs.enqueue('hang', {});
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(jobs.hasActive, isTrue);

    jobs.shutdown();
    expect(store.isOpen, isFalse);
    gate.complete();
    await Future<void>.delayed(const Duration(milliseconds: 10));

    final reopened = JobStore(tempDir.path)..open();
    final record = reopened.getJob(job.id)!;
    expect(record.status, WireJobStatus.failed);
    expect(record.errorCode, 'interrupted');
    expect(record.errorMessage, contains('shut down'));
    reopened.close();
  });
}
