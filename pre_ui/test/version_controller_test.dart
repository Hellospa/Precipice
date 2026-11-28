import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/core/api/api_exception.dart';
import 'package:pre_ui/core/api/version_repository.dart';
import 'package:pre_ui/core/controllers/version_controller.dart';
import 'package:share/share.dart';

class _FakeVersionRepository extends VersionRepository {
  _FakeVersionRepository(
    this.result, {
    this.currentVersion = '',
    this.deleteResult,
    this.deleteError,
    this.setRunningError,
  });

  final List<VersionData> result;
  final String currentVersion;
  final ({List<String> deleted, String currentVersion})? deleteResult;
  final ApiException? deleteError;
  final ApiException? setRunningError;

  String? setRunningTo;
  int deleteCalls = 0;

  @override
  Future<({List<VersionData> versions, String currentVersion})> list() async =>
      (versions: result, currentVersion: currentVersion);

  @override
  Future<String> setRunning(String version) async {
    if (setRunningError != null) {
      throw setRunningError!;
    }
    setRunningTo = version;
    return version;
  }

  @override
  Future<({List<String> deleted, String currentVersion})> deleteVersionTree(
    String version,
  ) async {
    deleteCalls++;
    if (deleteError != null) {
      throw deleteError!;
    }
    return deleteResult ?? (deleted: [version], currentVersion: '');
  }
}

VersionData _version(
  String name,
  DateTime timestamp, {
  List<String> children = const [],
}) {
  return VersionData(
    version: name,
    description: '',
    childVersions: children,
    timestamp: timestamp,
  );
}

/// v1 -> v2 -> v3 一条链，再加一个从 v1 分出去的 v4。
List<VersionData> _tree() {
  return [
    _version('v1', DateTime(2026, 1, 1), children: ['v2', 'v4']),
    _version('v2', DateTime(2026, 1, 2), children: ['v3']),
    _version('v3', DateTime(2026, 1, 3)),
    _version('v4', DateTime(2026, 1, 4)),
  ];
}

void main() {
  test('无缓存时选中时间最新的版本', () async {
    final versions = [
      _version('old', DateTime(2024, 1, 1)),
      _version('new', DateTime(2025, 5, 1)),
      _version('middle', DateTime(2024, 8, 1)),
    ];
    final controller = VersionController(
      repository: _FakeVersionRepository(versions),
      readCachedVersion: () async => null,
    );

    await controller.refresh();

    expect(controller.selectedVersion, 'new');
    controller.dispose();
  });

  test('有缓存时优先使用缓存', () async {
    final controller = VersionController(
      repository: _FakeVersionRepository(_tree(), currentVersion: 'v3'),
      readCachedVersion: () async => 'v1',
    );

    await controller.refresh();

    expect(controller.selectedVersion, 'v1');
    // 运行版本和选中版本互不影响。
    expect(controller.currentVersion, 'v3');
    controller.dispose();
  });

  test('版本列表为空时不选中', () async {
    final controller = VersionController(
      repository: _FakeVersionRepository(const []),
      readCachedVersion: () async => null,
    );

    await controller.refresh();

    expect(controller.selectedVersion, isNull);
    controller.dispose();
  });

  test('刷新后带着服务端当前运行版本', () async {
    final controller = VersionController(
      repository: _FakeVersionRepository(_tree(), currentVersion: 'v2'),
      readCachedVersion: () async => null,
    );

    await controller.refresh();

    expect(controller.currentVersion, 'v2');
    controller.dispose();
  });

  test('服务端没返回当前版本时为 null', () async {
    final controller = VersionController(
      repository: _FakeVersionRepository(_tree()),
      readCachedVersion: () async => null,
    );

    await controller.refresh();

    expect(controller.currentVersion, isNull);
    controller.dispose();
  });

  test('设为运行版本成功后立即更新标记', () async {
    final repository = _FakeVersionRepository(_tree(), currentVersion: 'v1');
    final controller = VersionController(
      repository: repository,
      readCachedVersion: () async => null,
    );
    await controller.refresh();

    final updated = await controller.setRunning('v4');

    expect(updated, isTrue);
    expect(repository.setRunningTo, 'v4');
    expect(controller.currentVersion, 'v4');
    controller.dispose();
  });

  test('设为运行版本失败时保留原状态', () async {
    final repository = _FakeVersionRepository(
      _tree(),
      currentVersion: 'v1',
      setRunningError: ApiException.http(500),
    );
    final controller = VersionController(
      repository: repository,
      readCachedVersion: () async => null,
    );
    await controller.refresh();

    final updated = await controller.setRunning('v4');

    expect(updated, isFalse);
    expect(controller.currentVersion, 'v1');
    controller.dispose();
  });

  test('删除子树后选中被删版本时切到新的运行版本', () async {
    final repository = _FakeVersionRepository(
      _tree(),
      currentVersion: 'v2',
      deleteResult: (deleted: ['v2', 'v3'], currentVersion: 'v1'),
    );
    final controller = VersionController(
      repository: repository,
      readCachedVersion: () async => 'v2',
    );
    await controller.refresh();
    expect(controller.selectedVersion, 'v2');

    final deleted = await controller.deleteVersionTree('v2');

    expect(deleted, ['v2', 'v3']);
    expect(repository.deleteCalls, 1);
    expect(controller.versions.map((v) => v.version).toList(), ['v1', 'v4']);
    // 父版本里的引用也断干净，版本树才不会画出悬空的连线。
    expect(controller.versions.first.childVersions, ['v4']);
    expect(controller.currentVersion, 'v1');
    expect(controller.selectedVersion, 'v1');
    controller.dispose();
  });

  test('删除不影响选中版本时保持选中', () async {
    final repository = _FakeVersionRepository(
      _tree(),
      currentVersion: 'v1',
      deleteResult: (deleted: ['v2', 'v3'], currentVersion: 'v1'),
    );
    final controller = VersionController(
      repository: repository,
      readCachedVersion: () async => 'v4',
    );
    await controller.refresh();

    await controller.deleteVersionTree('v2');

    expect(controller.selectedVersion, 'v4');
    expect(controller.versions.map((v) => v.version).toList(), ['v1', 'v4']);
    controller.dispose();
  });

  test('删除失败时返回 null 且列表不变', () async {
    final repository = _FakeVersionRepository(
      _tree(),
      currentVersion: 'v1',
      deleteError: ApiException.http(400),
    );
    final controller = VersionController(
      repository: repository,
      readCachedVersion: () async => null,
    );
    await controller.refresh();

    final deleted = await controller.deleteVersionTree('v2');

    expect(deleted, isNull);
    expect(controller.versions.length, 4);
    controller.dispose();
  });
}
