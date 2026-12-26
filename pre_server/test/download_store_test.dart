import 'dart:io';

import 'package:pre_server/download_store.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempDir;
  late DownloadStore store;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('download_store_test');
    store = DownloadStore(tempDir.path)..open();
  });

  tearDown(() {
    store.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('按天累计完成次数与流量，中断只记流量', () {
    final now = DateTime(2026, 12, 5, 12);
    store
      ..record(
        at: DateTime(2026, 12, 5, 10),
        bytes: 200,
        completed: true,
      )
      ..record(
        at: DateTime(2026, 12, 5, 11),
        bytes: 100,
        completed: true,
      )
      ..record(
        at: DateTime(2026, 12, 5, 13),
        bytes: 25,
        completed: false,
      )
      ..record(
        at: DateTime(2026, 12, 4, 9),
        bytes: 100,
        completed: true,
      )
      ..record(
        at: DateTime(2026, 11, 25, 9),
        bytes: 50,
        completed: true,
      );

    final summary = store.summary(now: now);
    expect(summary.totalCount, 4);
    expect(summary.totalBytes, 475);
    expect(summary.todayCount, 2);
    expect(summary.todayBytes, 325);
    expect(summary.weekCount, 3);
    expect(summary.weekBytes, 425);
    expect(summary.lastAt, DateTime(2026, 12, 5, 13));
  });

  test('重新打开后历史还在', () {
    store.record(
      at: DateTime(2026, 12, 5, 10),
      bytes: 123,
      completed: true,
    );
    store.close();
    store = DownloadStore(tempDir.path)..open();

    final summary = store.summary(now: DateTime(2026, 12, 5, 12));
    expect(summary.totalCount, 1);
    expect(summary.totalBytes, 123);
  });

  test('没有记录时全为 0', () {
    final summary = store.summary(now: DateTime(2026, 12, 5, 12));
    expect(summary.totalCount, 0);
    expect(summary.totalBytes, 0);
    expect(summary.lastAt, isNull);
  });
}
