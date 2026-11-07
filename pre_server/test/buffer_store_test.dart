import 'dart:io';
import 'dart:typed_data';

import 'package:pre_server/buffer_store.dart';
import 'package:share/share.dart';
import 'package:test/test.dart';

/// 编码一段文本为任务负载。
Uint8List _bytes(String text) => Uint8List.fromList(text.codeUnits);

FileTask _add(String path, String content) =>
    FileTask(path, FileTaskType.add, _bytes(content));

FileTask _delete(String path) =>
    FileTask(path, FileTaskType.delete, _bytes(''));

FileTask _mode(String path, SyncMode mode) =>
    FileTask(path, FileTaskType.changeSyncMode, _bytes(mode.name));

void main() {
  late Directory tempDir;
  late BufferStore buffer;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('buffer_store_test');
    buffer = BufferStore(tempDir.path);
  });

  tearDown(() {
    buffer.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('addTasks 入队后能读回，并且重开数据库还在', () {
    final pending = buffer.addTasks('v1', [_add('mods/a.jar', 'hello')]);
    expect(pending, 1);

    final tasks = buffer.pendingTasks('v1');
    expect(tasks, hasLength(1));
    expect(tasks.single.path, 'mods/a.jar');
    expect(tasks.single.type, FileTaskType.add);
    expect(tasks.single.appendData, _bytes('hello'));

    // 关闭再打开：缓冲区是落盘的，服务端重启不会丢待发布内容。
    buffer.close();
    buffer = BufferStore(tempDir.path);
    expect(buffer.pendingTasks('v1'), hasLength(1));
  });

  test('同一路径重复上传按最后一次归并', () {
    buffer.addTasks('v1', [_add('mods/a.jar', 'v1')]);
    // 第二次上传同一个文件：内容操作只保留最后一次，不会堆成两条。
    final pending = buffer.addTasks('v1', [_add('mods/a.jar', 'v2')]);

    expect(pending, 1);
    final tasks = buffer.pendingTasks('v1');
    expect(tasks.single.appendData, _bytes('v2'));
  });

  test('内容操作与同步模式是两件正交的事，都会保留', () {
    buffer.addTasks('v1', [_add('mods/a.jar', 'v1')]);
    final pending = buffer.addTasks('v1', [
      _mode('mods/a.jar', SyncMode.ignore),
    ]);

    expect(pending, 2);
    expect(buffer.pendingTasks('v1').map((t) => t.type), [
      FileTaskType.add,
      FileTaskType.changeSyncMode,
    ]);
  });

  test('新增后又删除，只留一条删除任务', () {
    buffer.addTasks('v1', [_add('mods/a.jar', 'v1'), _delete('mods/a.jar')]);

    final tasks = buffer.pendingTasks('v1');
    expect(tasks, hasLength(1));
    expect(tasks.single.type, FileTaskType.delete);
  });

  test('空任务不会留下空记录', () {
    expect(buffer.addTasks('v1', const []), 0);
    expect(buffer.entries(), isEmpty);
  });

  test('entries 按版本隔离，并带最近更新时间', () {
    buffer.addTasks('v1', [_add('mods/a.jar', 'a')]);
    buffer.addTasks('v2', [_add('mods/b.jar', 'b')]);

    final all = buffer.entries();
    expect(all.map((entry) => entry.version), containsAll(['v1', 'v2']));

    final onlyV2 = buffer.entries(version: 'v2');
    expect(onlyV2, hasLength(1));
    expect(onlyV2.single.tasks.single.path, 'mods/b.jar');
    expect(
      DateTime.now().difference(onlyV2.single.updatedAt).inMinutes,
      lessThan(1),
    );
  });

  test('clear 只清指定版本，返回是否真的删掉了记录', () {
    buffer.addTasks('v1', [_add('mods/a.jar', 'a')]);
    buffer.addTasks('v2', [_add('mods/b.jar', 'b')]);

    expect(buffer.clear('v1'), isTrue);
    expect(buffer.pendingTasks('v1'), isEmpty);
    expect(buffer.pendingTasks('v2'), hasLength(1));

    expect(buffer.clear('v1'), isFalse);
  });
}
