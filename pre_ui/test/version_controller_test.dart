import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/core/api/version_repository.dart';
import 'package:pre_ui/core/controllers/version_controller.dart';
import 'package:share/version_data.dart';

class _FakeVersionRepository extends VersionRepository {
  _FakeVersionRepository(this.result);

  final List<VersionData> result;

  @override
  Future<List<VersionData>> list() async => result;
}

VersionData _version(String name, DateTime timestamp) {
  return VersionData(
    version: name,
    description: '',
    childVersion: const [],
    timestamp: timestamp,
  );
}

void main() {
  final versions = [
    _version('old', DateTime(2024, 1, 1)),
    _version('new', DateTime(2025, 5, 1)),
    _version('middle', DateTime(2024, 8, 1)),
  ];

  test('无缓存时选中时间最新的版本', () async {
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
      repository: _FakeVersionRepository(versions),
      readCachedVersion: () async => 'old',
    );

    await controller.refresh();

    expect(controller.selectedVersion, 'old');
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
}
