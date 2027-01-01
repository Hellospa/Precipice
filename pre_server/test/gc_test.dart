import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:pre_server/buffer_store.dart';
import 'package:pre_server/job_handlers.dart';
import 'package:pre_server/job_manager.dart';
import 'package:pre_server/job_store.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';
import 'package:test/test.dart';

Uint8List _bytes(int value) => Uint8List.fromList([value]);

void main() {
  late Directory tempDir;
  late IndexerDatabase indexer;
  late BlobStore blob;
  late BufferStore buffer;
  late ServerContext serverContext;
  late JobManager jobs;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('gc_test');
    indexer = IndexerDatabase(tempDir.path)..init();
    blob = BlobStore(tempDir.path);
    buffer = BufferStore.fromIndexer(indexer)..open();
    serverContext = ServerContext()
      ..config = {}
      ..addData('indexer', indexer)
      ..addData('blob', blob)
      ..addData('buffer', buffer);
    jobs = JobManager(JobStore(tempDir.path)..open());
    registerDefaultJobHandlers(jobs, serverContext);
    serverContext.addData('jobs', jobs);
  });

  tearDown(() {
    jobs.shutdown();
    buffer.close();
    indexer.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('BlobStore.collectGarbage 只删无引用且超过宽限期的 blob', () {
    final store = BlobStore(tempDir.path);
    final referenced = store.storeFile(_bytes(1));
    final orphanOld = store.storeFile(_bytes(2));
    final orphanNew = store.storeFile(_bytes(3));
    final longAgo = DateTime(2000);
    store.getFile(referenced)!.setLastModifiedSync(longAgo);
    store.getFile(orphanOld)!.setLastModifiedSync(longAgo);

    final result = store.collectGarbage(
      referencedHashes: {referenced},
      grace: const Duration(hours: 24),
      now: DateTime.now(),
    );

    expect(result.scanned, 3);
    expect(result.kept, 1);
    expect(result.skippedByGrace, 1);
    expect(result.deleted, 1);
    expect(store.contains(referenced), isTrue);
    expect(store.contains(orphanOld), isFalse);
    expect(store.contains(orphanNew), isTrue);
  });

  test('GC 任务保留所有版本和缓冲区引用，并清理孤儿索引行', () async {
    final referenced = blob.storeFile(_bytes(1));
    final buffered = blob.storeFile(_bytes(2));
    final orphan = blob.storeFile(_bytes(3));
    final orphanIndexed = blob.storeFile(_bytes(4));

    indexer
      ..addVersion(version: 'v1', name: 'base', description: '')
      ..addFile('v1', 'mods/a.jar', referenced)
      ..currentVersion = 'v1';
    // 模拟发布崩溃留下的孤儿索引行：不属于版本树。
    indexer.addFile('ghost', 'mods/ghost.jar', orphanIndexed);
    indexer.saveVersionData();
    buffer.addTasks('v1', [
      FileTask(
        'mods/b.jar',
        FileTaskType.addByHash,
        Uint8List.fromList(utf8.encode(buffered)),
      ),
    ]);

    final longAgo = DateTime(2000);
    for (final hash in [referenced, buffered, orphan, orphanIndexed]) {
      blob.getFile(hash)!.setLastModifiedSync(longAgo);
    }

    final queued = jobs.enqueue(
      WireJobType.gcBlobs,
      {WireKey.gcGraceHours: 0},
    );
    final done = await jobs.waitForJob(queued.id);

    expect(done.status, WireJobStatus.succeeded, reason: done.errorMessage);
    expect(blob.contains(referenced), isTrue, reason: '版本引用必须保留');
    expect(blob.contains(buffered), isTrue, reason: '未发布缓冲区引用必须保留');
    expect(blob.contains(orphan), isFalse);
    expect(blob.contains(orphanIndexed), isFalse);
    expect(done.result![WireKey.deletedBlobs], 2);
    expect(done.result![WireKey.orphanIndexRows], 1);
    expect(indexer.listFiles('ghost'), isEmpty);
    // 仍然能读到存活版本。
    expect(indexer.getBlobHash('v1', 'mods/a.jar'), referenced);
  });

  test('共享连接的 publish 把写索引与清缓冲区放进同一个事务', () async {
    final baseHash = blob.storeFile(_bytes(1));
    final newHash = blob.storeFile(_bytes(2));
    indexer
      ..addVersion(version: 'v1', name: 'base', description: '')
      ..addFile('v1', 'mods/a.jar', baseHash)
      ..currentVersion = 'v1'
      ..saveVersionData();
    buffer.addTasks('v1', [
      FileTask(
        'mods/b.jar',
        FileTaskType.addByHash,
        Uint8List.fromList(utf8.encode(newHash)),
      ),
    ]);

    final queued = jobs.enqueue(
      WireJobType.bufferPublish,
      {WireKey.version: 'v1'},
    );
    final done = await jobs.waitForJob(queued.id);

    expect(done.status, WireJobStatus.succeeded, reason: done.errorMessage);
    final newId = done.result![WireKey.version] as String;
    expect(newId, isNot('v1'));
    expect(done.result![WireKey.name], startsWith('update-'));
    expect(indexer.currentVersion, newId);
    expect(indexer.getBlobHash(newId, 'mods/b.jar'), newHash);
    expect(indexer.findVersion(newId)!.name, startsWith('update-'));
    expect(buffer.pendingTasks('v1'), isEmpty);
    expect(indexer.findVersion(newId)!.version, newId);
  });

  test('publish 失败时事务回滚：不生成半成品版本，缓冲区保留', () async {
    final baseHash = blob.storeFile(_bytes(1));
    final newHash = blob.storeFile(_bytes(2));
    indexer
      ..addVersion(version: 'v1', name: 'base', description: '')
      ..addFile('v1', 'mods/a.jar', baseHash)
      ..currentVersion = 'v1'
      ..saveVersionData();
    buffer.addTasks('v1', [
      FileTask(
        'mods/b.jar',
        FileTaskType.addByHash,
        Uint8List.fromList(utf8.encode(newHash)),
      ),
    ]);

    // 让基准版本继承下来的一行引用一个已经缺失的 blob，发布校验会失败。
    blob.getFile(baseHash)!.deleteSync();

    final queued = jobs.enqueue(
      WireJobType.bufferPublish,
      {WireKey.version: 'v1'},
    );
    final done = await jobs.waitForJob(queued.id);

    expect(done.status, WireJobStatus.failed);
    expect(done.errorCode, WireError.blobMissing);
    expect(buffer.pendingTasks('v1'), hasLength(1));
    expect(indexer.versionData.map((v) => v.version), ['v1']);
    expect(indexer.currentVersion, 'v1');
    expect(indexer.listFiles('v1').containsKey('mods/a.jar'), isTrue);
    // 新版本的索引行没有留下。
    expect(indexer.versions(), ['v1']);
    // 本次新增的 blob 仍是无引用垃圾，等 GC 回收。
    expect(blob.contains(newHash), isTrue);
  });
}
