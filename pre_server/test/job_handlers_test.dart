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

void main() {
  late Directory tempDir;
  late Directory mcDir;
  late IndexerDatabase indexer;
  late BlobStore blob;
  late BufferStore buffer;
  late ServerContext serverContext;
  late JobManager jobs;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('job_handlers_test');
    mcDir = Directory('${tempDir.path}/mc')..createSync();
    Directory('${mcDir.path}/mods').createSync();
    indexer = IndexerDatabase('${tempDir.path}/base')..init();
    blob = BlobStore('${tempDir.path}/base');
    buffer = BufferStore('${tempDir.path}/base')..open();
    serverContext = ServerContext()
      ..config = {
        WireConfig.minecraftDir: mcDir.path,
        WireConfig.coveredDirs: ['mods'],
        WireConfig.copyThreadCount: 2,
      }
      ..addData('indexer', indexer)
      ..addData('blob', blob)
      ..addData('buffer', buffer);
    jobs = JobManager(JobStore('${tempDir.path}/base')..open());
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

  test('push_to_mc_server 后台任务恢复文件并清理目标目录多余文件', () async {
    final bytes = Uint8List.fromList(List.generate(40000, (i) => i & 0xff));
    indexer.addFile('v1', 'mods/a.jar', blob.storeFile(bytes));
    File('${mcDir.path}/mods/extra.jar').writeAsBytesSync([1, 2, 3]);

    final queued = jobs.enqueue(
      WireJobType.pushToMcServer,
      {WireKey.version: 'v1'},
    );
    final done = await jobs.waitForJob(queued.id);

    expect(done.status, WireJobStatus.succeeded, reason: done.errorMessage);
    expect(done.progress, 1);
    expect(done.result, {WireKey.version: 'v1'});
    expect(File('${mcDir.path}/mods/a.jar').readAsBytesSync(), bytes);
    expect(File('${mcDir.path}/mods/extra.jar').existsSync(), isFalse);
  });
}
