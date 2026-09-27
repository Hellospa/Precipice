import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/core/api/file_repository.dart';
import 'package:pre_ui/core/controllers/file_browser_controller.dart';
import 'package:pre_ui/core/models/element_data.dart';
import 'package:share/share.dart';

/// 只实现 list / update 的假仓库。upload 后就地更新自己那份内容，
/// 模拟服务端真的被改掉了（便于验证上传后列表不会弹回去）。
class _FakeRepository extends FileRepository {
  _FakeRepository(this.listing);

  List<ElementData> listing;
  List<FileTask> uploaded = [];

  @override
  Future<List<ElementData>> list({
    required String path,
    String? version,
  }) async {
    return List.of(listing);
  }

  @override
  Future<void> update(List<FileTask> tasks, {String? version}) async {
    uploaded = tasks;
    for (final task in tasks) {
      if (task.type != FileTaskType.delete) {
        continue;
      }
      final name = task.path.split('/').last;
      listing = [
        for (final entry in listing)
          if (entry.fileName != name) entry,
      ];
    }
  }
}

ElementData _file(String name, [SyncMode mode = SyncMode.must]) {
  return ElementData(fileName: name, syncMode: mode, isDirectory: false);
}

ElementData _dir(String name) {
  return ElementData(fileName: name, syncMode: SyncMode.must, isDirectory: true);
}

List<String> _names(FileBrowserController controller) {
  return [for (final entry in controller.uiFiles) entry.fileName];
}

List<FileTaskType> _uploadedTypes(_FakeRepository repository) {
  return [for (final task in repository.uploaded) task.type];
}

void main() {
  late _FakeRepository repository;
  late FileBrowserController controller;

  setUp(() {
    repository = _FakeRepository([
      _dir('mods'),
      _file('a.jar', SyncMode.optional),
    ]);
    controller = FileBrowserController(repository: repository);
  });

  tearDown(() {
    controller.dispose();
  });

  test('删除后消失，撤销恢复，重做再消失', () async {
    await controller.reload();
    expect(_names(controller), ['mods', 'a.jar']);

    controller.deleteEntry('a.jar');
    expect(_names(controller), ['mods']);

    controller.undo();
    expect(_names(controller), ['mods', 'a.jar']);

    controller.redo();
    expect(_names(controller), ['mods']);
  });

  test('撤销改同步模式还原的是模式，而不是删掉列表里的文件', () async {
    await controller.reload();

    controller.changeSyncMode('a.jar', SyncMode.ignore);
    expect(controller.uiFiles.last.syncMode, SyncMode.ignore);

    controller.undo();

    expect(_names(controller), ['mods', 'a.jar']);
    expect(controller.uiFiles.last.syncMode, SyncMode.optional);
  });

  test('只有一条任务时也能撤销', () async {
    await controller.reload();

    controller.deleteEntry('a.jar');
    expect(_names(controller), ['mods']);

    controller.undo();
    expect(_names(controller), ['mods', 'a.jar']);
  });

  test('新增的文件进入列表，撤销后消失', () async {
    await controller.reload();

    controller.addFiles([('new.jar', Uint8List.fromList([1, 2, 3]))]);
    expect(_names(controller), ['mods', 'a.jar', 'new.jar']);

    controller.undo();
    expect(_names(controller), ['mods', 'a.jar']);
  });

  test('别的目录里的删除不会影响当前目录的同名文件', () async {
    await controller.reload();

    controller.openDirectory('mods');
    await controller.reload();
    controller.deleteEntry('a.jar'); // 删除的是 mods/a.jar
    expect(_names(controller), ['mods']);

    controller.goUp();
    await controller.reload();

    // 回到根目录：那条任务属于 mods/，根目录的 a.jar 必须还在。
    expect(_names(controller), ['mods', 'a.jar']);
  });

  test('上传后清空任务，并保留删除结果', () async {
    await controller.reload();
    controller.deleteEntry('a.jar');

    await controller.upload();

    expect(repository.uploaded.length, 1);
    expect(repository.uploaded.single.path, 'a.jar');
    expect(_uploadedTypes(repository), [FileTaskType.delete]);
    expect(controller.fileTasks.items, isEmpty);
    expect(_names(controller), ['mods']);
  });

  test('上传前归并：新增同名文件后又删除，只发一条删除', () async {
    await controller.reload();

    controller.addFiles([('a.jar', Uint8List.fromList([9, 9]))]);
    controller.deleteEntry('a.jar');
    await controller.upload();

    expect(_uploadedTypes(repository), [FileTaskType.delete]);
  });

  test('上传前归并：改同步模式与删除是两件正交的事，都会提交', () async {
    await controller.reload();

    controller.changeSyncMode('a.jar', SyncMode.ignore);
    controller.deleteEntry('a.jar');
    await controller.upload();

    expect(_uploadedTypes(repository), [
      FileTaskType.changeSyncMode,
      FileTaskType.delete,
    ]);
  });
}
