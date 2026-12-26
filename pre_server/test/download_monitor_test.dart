import 'dart:io';

import 'package:pre_server/download_monitor.dart';
import 'package:pre_server/download_store.dart';
import 'package:share/share.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempDir;
  late DownloadStore store;
  late DownloadMonitor monitor;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('download_monitor_test');
    store = DownloadStore(tempDir.path)..open();
    monitor = DownloadMonitor(store: store);
  });

  tearDown(() {
    monitor.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('进行中的下载记录字节和进度，结束后累计次数', () {
    final active = monitor.start(
      version: 'v1',
      paths: 3,
      totalBytes: 1000,
    );
    expect(monitor.activeCount, 1);

    monitor.addBytes(active.id, 400);
    final live = monitor.snapshot();
    expect(live[WireKey.active], 1);
    final items = (live[WireKey.items] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    expect(items.single[WireKey.bytes], 400);
    expect(items.single[WireKey.totalBytes], 1000);
    expect(items.single[WireKey.paths], 3);

    monitor.finish(active.id, completed: true);
    expect(monitor.activeCount, 0);
    final done = monitor.snapshot();
    expect(done[WireKey.active], 0);
    expect(done[WireKey.totalDownloads], 1);
    expect(done[WireKey.totalDownloadBytes], 400);
    expect(done[WireKey.todayDownloads], 1);
  });

  test('中断的下载只累计流量，不算完成次数', () {
    final active = monitor.start(
      version: 'v1',
      paths: 1,
      totalBytes: 100,
    );
    monitor.addBytes(active.id, 30);
    monitor.finish(active.id, completed: false);

    final snapshot = monitor.snapshot();
    expect(snapshot[WireKey.totalDownloads], 0);
    expect(snapshot[WireKey.totalDownloadBytes], 30);
  });

  test('activeSnapshot 只包含进行中的下载', () {
    final active = monitor.start(
      version: 'v1',
      paths: 2,
      totalBytes: 10,
    );
    final snapshot = monitor.activeSnapshot();
    expect(snapshot[WireKey.active], 1);
    final item =
        (snapshot[WireKey.items] as List<dynamic>).single
            as Map<String, dynamic>;
    expect(item[WireKey.version], 'v1');
    monitor.finish(active.id, completed: true);
    expect(monitor.activeSnapshot()[WireKey.active], 0);
  });
}
