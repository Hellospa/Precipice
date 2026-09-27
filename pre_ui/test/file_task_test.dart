import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:share/share.dart';

FileTask _task(String path, FileTaskType type, [String data = '']) {
  return FileTask(path, type, Uint8List.fromList(utf8.encode(data)));
}

List<FileTaskType> _types(List<FileTask> tasks) {
  return [for (final task in tasks) task.type];
}

void main() {
  test('同一路径的连续内容操作只保留最后一次', () {
    final result = optimizeTasks([
      _task('mods/a.jar', FileTaskType.add, 'v1'),
      _task('mods/a.jar', FileTaskType.add, 'v2'),
    ]);

    expect(result.length, 1);
    expect(utf8.decode(result.single.appendData), 'v2');
  });

  test('新增后删除，只剩一条删除', () {
    final result = optimizeTasks([
      _task('mods/a.jar', FileTaskType.add, 'v1'),
      _task('mods/a.jar', FileTaskType.delete),
    ]);

    expect(_types(result), [FileTaskType.delete]);
  });

  test('删除后重新新增，保留新增而不是被抵消', () {
    final result = optimizeTasks([
      _task('mods/a.jar', FileTaskType.delete),
      _task('mods/a.jar', FileTaskType.add, 'v2'),
    ]);

    expect(_types(result), [FileTaskType.add]);
    expect(utf8.decode(result.single.appendData), 'v2');
  });

  test('改同步模式和换内容是两件正交的事，都要保留', () {
    final result = optimizeTasks([
      _task('mods/a.jar', FileTaskType.add, 'v1'),
      _task('mods/a.jar', FileTaskType.changeSyncMode, 'ignore'),
    ]);

    expect(_types(result), [
      FileTaskType.add,
      FileTaskType.changeSyncMode,
    ]);
  });

  test('同一路径的同步模式只保留最后一次', () {
    final result = optimizeTasks([
      _task('mods/a.jar', FileTaskType.changeSyncMode, 'must'),
      _task('mods/a.jar', FileTaskType.changeSyncMode, 'ignore'),
    ]);

    expect(result.length, 1);
    expect(utf8.decode(result.single.appendData), 'ignore');
  });

  test('不同路径互不影响，顺序按各自最后一次出现排', () {
    final result = optimizeTasks([
      _task('a.jar', FileTaskType.add, 'a'),
      _task('b.jar', FileTaskType.add, 'b'),
      _task('a.jar', FileTaskType.add, 'a2'),
    ]);

    expect([for (final task in result) task.path], ['b.jar', 'a.jar']);
    expect(utf8.decode(result.last.appendData), 'a2');
  });

  test('空输入返回空', () {
    expect(optimizeTasks([]), isEmpty);
  });
}
