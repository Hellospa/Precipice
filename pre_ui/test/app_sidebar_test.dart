import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/shell/app_sidebar.dart';

Widget _host({
  AppSection selected = AppSection.manager,
  ValueChanged<AppSection>? onSelect,
}) {
  return MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Align(
        alignment: Alignment.centerLeft,
        child: SizedBox(
          width: AppSidebar.width,
          height: 600,
          child: AppSidebar(selected: selected, onSelect: onSelect ?? (_) {}),
        ),
      ),
    ),
  );
}

BoxDecoration _itemDecoration(WidgetTester tester, Key key) {
  final container = tester.widget<AnimatedContainer>(
    find.descendant(
      of: find.byKey(key),
      matching: find.byType(AnimatedContainer),
    ),
  );
  return container.decoration! as BoxDecoration;
}

void main() {
  testWidgets('三个入口从上到下排列，设置固定在最下面', (tester) async {
    await tester.pumpWidget(_host());

    final managerY = tester.getCenter(find.byKey(AppSidebar.managerKey)).dy;
    final dashboardY = tester.getCenter(find.byKey(AppSidebar.dashboardKey)).dy;
    final settingsY = tester.getCenter(find.byKey(AppSidebar.settingsKey)).dy;

    expect(managerY, lessThan(dashboardY));
    expect(dashboardY, lessThan(settingsY));
    expect(
      tester.getBottomLeft(find.byKey(AppSidebar.settingsKey)).dy,
      moreOrLessEquals(600 - 16),
    );
    expect(find.byTooltip('管理器'), findsOneWidget);
    expect(find.byTooltip('仪表盘'), findsOneWidget);
    expect(find.byTooltip('设置'), findsOneWidget);
  });

  testWidgets('点击入口回调对应的 section', (tester) async {
    final tapped = <AppSection>[];
    await tester.pumpWidget(_host(onSelect: tapped.add));

    await tester.tap(find.byKey(AppSidebar.dashboardKey));
    await tester.tap(find.byKey(AppSidebar.settingsKey));
    await tester.tap(find.byKey(AppSidebar.managerKey));

    expect(tapped, [
      AppSection.dashboard,
      AppSection.settings,
      AppSection.manager,
    ]);
  });

  testWidgets('选中项的图标背后是浅蓝灰圆角块', (tester) async {
    await tester.pumpWidget(_host(selected: AppSection.dashboard));

    final selected = _itemDecoration(tester, AppSidebar.dashboardKey);
    expect(selected.color, AppSidebar.selectedColor);
    expect(selected.borderRadius, BorderRadius.circular(12));

    expect(
      _itemDecoration(tester, AppSidebar.managerKey).color,
      Colors.transparent,
    );
    expect(
      _itemDecoration(tester, AppSidebar.settingsKey).color,
      Colors.transparent,
    );
  });
}
