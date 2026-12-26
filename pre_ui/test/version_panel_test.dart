import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/core/api/version_repository.dart';
import 'package:pre_ui/core/controllers/version_controller.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/manager/version_panel.dart';
import 'package:pre_ui/manager/version_view.dart';
import 'package:share/share.dart';

class _FakeVersionRepository extends VersionRepository {
  _FakeVersionRepository(this.versions, {this.currentVersion = 'v3'});

  List<VersionData> versions;
  final String currentVersion;

  int deleteCalls = 0;
  String? deletedVersion;
  String? setRunningTo;

  @override
  Future<({List<VersionData> versions, String currentVersion})> list() async =>
      (versions: versions, currentVersion: currentVersion);

  @override
  Future<String> setRunning(String version) async {
    setRunningTo = version;
    return version;
  }

  @override
  Future<({List<String> deleted, String currentVersion})> deleteVersionTree(
    String version,
  ) async {
    deleteCalls++;
    deletedVersion = version;
    final subtree = collectVersionSubtree(versions, version);
    versions = [
      for (final node in versions)
        if (!subtree.contains(node.version)) node,
    ];
    return (deleted: subtree, currentVersion: 'v1');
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

List<VersionData> _tree() {
  return [
    _version('v1', DateTime(2026, 1, 1), children: ['v2', 'v4']),
    _version('v2', DateTime(2026, 1, 2), children: ['v3']),
    _version('v3', DateTime(2026, 1, 3)),
    _version('v4', DateTime(2026, 1, 4)),
  ];
}

Future<VersionController> _pumpPanel(
  WidgetTester tester, {
  required _FakeVersionRepository repository,
  String cachedVersion = 'v3',
}) async {
  final controller = VersionController(
    repository: repository,
    readCachedVersion: () async => cachedVersion,
  );
  await controller.refresh();
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: VersionPanel(controller: controller)),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

/// 右键某个版本节点：按布局算出它的实际位置，避免把行/列写死。
Future<void> _secondaryTapVersion(
  WidgetTester tester,
  List<VersionData> versions,
  String version,
) async {
  final layout = VersionTreeLayout.compute(versions);
  final node = layout.nodes.firstWhere((node) => node.data.version == version);
  final topLeft = tester.getTopLeft(find.byType(VersionView));
  final gesture = await tester.startGesture(
    topLeft + node.center,
    kind: PointerDeviceKind.mouse,
    buttons: kSecondaryMouseButton,
  );
  await gesture.up();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('删除先弹确认框，取消不会调用接口', (tester) async {
    final repository = _FakeVersionRepository(_tree(), currentVersion: 'v1');
    final controller = await _pumpPanel(tester, repository: repository);

    // v4 是最新的版本（没有子版本）。
    await _secondaryTapVersion(tester, _tree(), 'v4');
    await tester.tap(find.text('删除此版本及后续版本'));
    await tester.pumpAndSettle();

    expect(find.text('删除版本'), findsOneWidget);
    expect(find.textContaining('将删除'), findsOneWidget);
    // 运行版本 v1 不在删除范围，不显示回退提示。
    expect(find.textContaining('运行版本'), findsNothing);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(repository.deleteCalls, 0);
    expect(controller.versions.length, 4);
    controller.dispose();
  });

  testWidgets('确认后删除整棵子树并刷新版本树', (tester) async {
    final repository = _FakeVersionRepository(_tree(), currentVersion: 'v1');
    final controller = await _pumpPanel(tester, repository: repository);

    // v2 的子树里带着 v3，一起删。
    await _secondaryTapVersion(tester, _tree(), 'v2');
    await tester.tap(find.text('删除此版本及后续版本'));
    await tester.pumpAndSettle();
    // 运行版本不受影响（v1），但 v2/v3 会一起消失。
    expect(find.textContaining('将删除'), findsOneWidget);

    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();

    expect(repository.deleteCalls, 1);
    expect(repository.deletedVersion, 'v2');
    expect(controller.versions.map((v) => v.version).toList(), ['v1', 'v4']);
    // 选中版本 v3 被删掉了，切到服务端返回的运行版本 v1。
    expect(controller.selectedVersion, 'v1');

    // 让消息条的超时定时器跑完，避免测试结束时还有 pending timer。
    await tester.pump(const Duration(seconds: 5));
    controller.dispose();
  });

  testWidgets('删除范围包含运行版本时给出回退提示', (tester) async {
    final repository = _FakeVersionRepository(_tree(), currentVersion: 'v3');
    final controller = await _pumpPanel(tester, repository: repository);

    // v3 是运行版本，v2 的子树里包含它。
    await _secondaryTapVersion(tester, _tree(), 'v2');
    await tester.tap(find.text('删除此版本及后续版本'));
    await tester.pumpAndSettle();

    expect(find.textContaining('运行版本'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    controller.dispose();
  });

  testWidgets('设为运行版本会调用接口并更新标记', (tester) async {
    final repository = _FakeVersionRepository(_tree(), currentVersion: 'v1');
    final controller = await _pumpPanel(tester, repository: repository);

    await _secondaryTapVersion(tester, _tree(), 'v4');
    await tester.tap(find.text('设为运行版本'));
    await tester.pumpAndSettle();

    expect(repository.setRunningTo, 'v4');
    expect(controller.currentVersion, 'v4');

    await tester.pump(const Duration(seconds: 5));
    controller.dispose();
  });
}
