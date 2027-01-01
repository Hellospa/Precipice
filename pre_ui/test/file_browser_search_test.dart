import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/core/api/file_repository.dart';
import 'package:pre_ui/core/controllers/file_browser_controller.dart';
import 'package:pre_ui/core/models/element_data.dart';
import 'package:share/share.dart';

class _FakeSearchRepository extends FileRepository {
  _FakeSearchRepository();

  final List<(String, String, FileSearchScope, String?)> searchCalls = [];
  final List<Completer<List<ElementData>>> pending = [];
  bool manual = false;

  List<ElementData> baseline = const [
    ElementData(name: 'mods', syncMode: SyncMode.must, isDirectory: true),
    ElementData(
      name: 'tacz-1.21.1.jar',
      syncMode: SyncMode.must,
      isDirectory: false,
    ),
  ];

  List<ElementData> results = const [
    ElementData(
      name: 'jei-a.jar',
      path: 'mods/jei-a.jar',
      syncMode: SyncMode.must,
      isDirectory: false,
    ),
    ElementData(
      name: 'jei-b.jar',
      path: 'mods/sub/jei-b.jar',
      syncMode: SyncMode.optional,
      isDirectory: false,
    ),
    ElementData(
      name: 'jei-root.jar',
      path: 'jei-root.jar',
      syncMode: SyncMode.must,
      isDirectory: false,
    ),
  ];

  @override
  Future<List<ElementData>> list({
    required String path,
    String? version,
  }) async {
    return List.of(baseline);
  }

  @override
  Future<List<ElementData>> search({
    required String path,
    required String query,
    required FileSearchScope scope,
    String? version,
  }) {
    searchCalls.add((path, query, scope, version));
    if (manual) {
      final completer = Completer<List<ElementData>>();
      pending.add(completer);
      return completer.future;
    }
    return Future.value(List.of(results));
  }
}

List<String?> _uiPaths(FileBrowserController controller) {
  return [for (final entry in controller.uiFiles) entry.path];
}

void main() {
  late _FakeSearchRepository repository;
  late FileBrowserController controller;

  setUp(() {
    repository = _FakeSearchRepository();
    controller = FileBrowserController(repository: repository);
    controller.restoreVersion('v1');
    controller.changeMode(1);
  });

  tearDown(() {
    controller.dispose();
  });

  test('search 发送当前目录/版本/默认 scope，trim 关键字并展示完整路径结果', () async {
    await controller.reload();
    expect(controller.searchScope, FileSearchScope.current);

    await controller.search('  JEI  ');

    expect(repository.searchCalls.single, (
      '',
      'JEI',
      FileSearchScope.current,
      'v1',
    ));
    expect(controller.searchQuery, 'JEI');
    expect(controller.searchScope, FileSearchScope.current);
    expect(controller.isSearching, isFalse);
    expect(_uiPaths(controller), [
      'jei-root.jar',
      'mods/jei-a.jar',
      'mods/sub/jei-b.jar',
    ]);
  });

  test('切换 scope 会带同一个关键字重搜；空关键字清空结果、显示当前目录', () async {
    await controller.reload();
    await controller.search('jei', scope: FileSearchScope.global);
    expect(repository.searchCalls.last.$3, FileSearchScope.global);
    expect(controller.uiFiles, hasLength(3));

    await controller.search('jei', scope: FileSearchScope.subtree);
    expect(repository.searchCalls.last.$3, FileSearchScope.subtree);
    expect(controller.searchScope, FileSearchScope.subtree);

    await controller.search('   ');
    expect(repository.searchCalls, hasLength(2), reason: '空关键字不发请求');
    expect(controller.searchQuery, isEmpty);
    expect(controller.isSearching, isFalse);
    expect(controller.uiFiles.map((e) => e.name), ['mods', 'tacz-1.21.1.jar']);
    expect(controller.searchScope, FileSearchScope.subtree);
  });

  test('本地待上传任务叠加到搜索结果：改同步模式、删除、撤销与新增', () async {
    await controller.reload();
    await controller.search('jei', scope: FileSearchScope.global);

    controller.changeSyncModeAt('mods/jei-a.jar', SyncMode.ignore);
    expect(
      controller.uiFiles
          .firstWhere((entry) => entry.path == 'mods/jei-a.jar')
          .syncMode,
      SyncMode.ignore,
    );
    expect(controller.fileTasks.items.single.path, 'mods/jei-a.jar');
    controller.undo();
    expect(
      controller.uiFiles
          .firstWhere((entry) => entry.path == 'mods/jei-a.jar')
          .syncMode,
      SyncMode.must,
    );

    controller.deleteEntryAt('mods/sub/jei-b.jar');
    expect(_uiPaths(controller), isNot(contains('mods/sub/jei-b.jar')));
    controller.undo();
    expect(_uiPaths(controller), contains('mods/sub/jei-b.jar'));

    controller.addFiles([
      ('jei-new.jar', Uint8List.fromList([1, 2, 3])),
    ]);
    final added = controller.uiFiles.singleWhere(
      (entry) => entry.path == 'jei-new.jar',
    );
    expect(added.name, 'jei-new.jar');
    expect(added.syncMode, SyncMode.must);
  });

  test('迟到的旧搜索结果不会覆盖后一次搜索', () async {
    repository.manual = true;
    await controller.reload();

    final first = controller.search('jei');
    expect(controller.isSearching, isTrue);
    final second = controller.search('jei', scope: FileSearchScope.global);
    expect(repository.pending, hasLength(2));

    repository.pending[1].complete(const [
      ElementData(
        name: 'new.jar',
        path: 'config/new.jar',
        syncMode: SyncMode.must,
        isDirectory: false,
      ),
    ]);
    await second;
    expect(_uiPaths(controller), ['config/new.jar']);
    expect(controller.isSearching, isFalse);

    repository.pending[0].complete(const [
      ElementData(
        name: 'stale.jar',
        path: 'mods/stale.jar',
        syncMode: SyncMode.must,
        isDirectory: false,
      ),
    ]);
    await first;
    expect(_uiPaths(controller), ['config/new.jar']);
    expect(controller.isSearching, isFalse);
  });

  test('刷新时如果正在搜索，会在新快照上按原关键字和 scope 重搜', () async {
    await controller.reload();
    await controller.search('jei', scope: FileSearchScope.global);
    expect(repository.searchCalls, hasLength(1));

    await controller.reload();

    expect(repository.searchCalls, hasLength(2));
    expect(repository.searchCalls.last, (
      '',
      'jei',
      FileSearchScope.global,
      'v1',
    ));
    expect(_uiPaths(controller), hasLength(3));
  });

  test('离开搜索模式后，晚到的搜索结果不会改动目录列表', () async {
    repository.manual = true;
    await controller.reload();
    final pending = controller.search('jei');
    expect(controller.isSearching, isTrue);

    controller.changeMode(0);
    repository.pending.single.complete(const [
      ElementData(
        name: 'jei-a.jar',
        path: 'mods/jei-a.jar',
        syncMode: SyncMode.must,
        isDirectory: false,
      ),
    ]);
    await pending;

    expect(controller.isSearchMode, isFalse);
    expect(controller.isSearching, isFalse);
    expect(controller.uiFiles.map((e) => e.name), ['mods', 'tacz-1.21.1.jar']);
  });
}
