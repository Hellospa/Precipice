import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/manager/version_view.dart';
import 'package:share/share.dart';

VersionData _version(
  String name,
  DateTime timestamp, {
  List<String> children = const [],
}) {
  return VersionData(
    version: name,
    description: '版本 $name',
    childVersions: children,
    timestamp: timestamp,
  );
}

/// 一条主线 + 两个分支，足够看清标记的位置。
List<VersionData> _tree() {
  return [
    _version('v1', DateTime(2026, 1, 1), children: ['v4', 'v2']),
    _version('v2', DateTime(2026, 1, 2), children: ['v3']),
    _version('v3', DateTime(2026, 1, 3)),
    _version('v4', DateTime(2026, 1, 4), children: ['v5']),
    _version('v5', DateTime(2026, 1, 5)),
  ];
}

Widget _host({
  String? currentVersion,
  String? selectedVersion,
  List<VersionData>? versions,
  ValueChanged<String>? onSetRunning,
  ValueChanged<String>? onDeleteVersion,
}) {
  return MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 320,
          height: 360,
          child: VersionView(
            versions: versions ?? _tree(),
            selectedVersion: selectedVersion,
            currentVersion: currentVersion,
            onSelect: (_) {},
            onSetRunning: onSetRunning,
            onDeleteVersion: onDeleteVersion,
          ),
        ),
      ),
    ),
  );
}

/// 版本树居中在 800x600 的测试窗口里，v5 是最上面那行的第一个节点。
const Offset _v5Center = Offset(272, 144);

Future<void> _secondaryTapAt(WidgetTester tester, Offset position) async {
  final gesture = await tester.startGesture(
    position,
    kind: PointerDeviceKind.mouse,
    buttons: kSecondaryMouseButton,
  );
  await gesture.up();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('当前运行版本显示“运行中”标签', (tester) async {
    await tester.pumpWidget(_host(currentVersion: 'v2'));

    expect(find.text('运行中'), findsOneWidget);
  });

  testWidgets('没有当前版本或版本对不上时没有标签', (tester) async {
    await tester.pumpWidget(_host());
    expect(find.text('运行中'), findsNothing);

    await tester.pumpWidget(_host(currentVersion: 'not-exists'));
    expect(find.text('运行中'), findsNothing);
  });

  testWidgets('只选中、没在运行时没有标签', (tester) async {
    await tester.pumpWidget(_host(selectedVersion: 'v4'));

    expect(find.text('运行中'), findsNothing);
  });

  testWidgets('选中版本和运行版本可以分别标记', (tester) async {
    await tester.pumpWidget(_host(currentVersion: 'v2', selectedVersion: 'v4'));

    // 标签只有一个，属于运行版本 v2；选中的 v4 靠描边高亮，不靠标签。
    expect(find.text('运行中'), findsOneWidget);
  });

  testWidgets('右键节点弹出设为运行/删除菜单', (tester) async {
    final setRunning = <String>[];
    final deleted = <String>[];
    await tester.pumpWidget(
      _host(onSetRunning: setRunning.add, onDeleteVersion: deleted.add),
    );

    await _secondaryTapAt(tester, _v5Center);

    expect(find.text('设为运行版本'), findsOneWidget);
    expect(find.text('删除此版本及后续版本'), findsOneWidget);

    await tester.tap(find.text('设为运行版本'));
    await tester.pumpAndSettle();
    expect(setRunning, ['v5']);

    await _secondaryTapAt(tester, _v5Center);
    await tester.tap(find.text('删除此版本及后续版本'));
    await tester.pumpAndSettle();
    expect(deleted, ['v5']);
  });

  testWidgets('运行中节点不再显示“设为运行版本”', (tester) async {
    await tester.pumpWidget(
      _host(
        currentVersion: 'v5',
        onSetRunning: (_) {},
        onDeleteVersion: (_) {},
      ),
    );

    await _secondaryTapAt(tester, _v5Center);

    expect(find.text('设为运行版本'), findsNothing);
    expect(find.text('删除此版本及后续版本'), findsOneWidget);
  });

  testWidgets('会把版本删空时不提供删除项', (tester) async {
    await tester.pumpWidget(
      _host(
        versions: [_version('only', DateTime(2026, 1, 1))],
        onSetRunning: (_) {},
        onDeleteVersion: (_) {},
      ),
    );

    await _secondaryTapAt(tester, _v5Center);

    // 只有标题 + “设为运行版本”，没有删除；服务端同样会拒绝删空。
    expect(find.text('设为运行版本'), findsOneWidget);
    expect(find.text('删除此版本及后续版本'), findsNothing);
  });
}
