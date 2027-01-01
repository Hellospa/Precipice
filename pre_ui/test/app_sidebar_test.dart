import 'package:flutter/gestures.dart';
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

  testWidgets('hover 用选中色同色系的浅蓝灰，渐变中间帧不会发灰', (tester) async {
    await tester.pumpWidget(_host());
    final center = tester.getCenter(find.byKey(AppSidebar.dashboardKey));
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: const Offset(500, 300));
    await tester.pump();

    Color renderedColor() {
      final box = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byKey(AppSidebar.dashboardKey),
          matching: find.byWidgetPredicate((widget) {
            if (widget is! DecoratedBox) return false;
            final decoration = widget.decoration;
            return decoration is BoxDecoration &&
                decoration.borderRadius == BorderRadius.circular(12);
          }),
        ),
      );
      return (box.decoration as BoxDecoration).color!;
    }

    await gesture.moveTo(center);
    await tester.pump();
    for (var i = 0; i < 9; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final color = renderedColor();
      // 中间帧必须保持选中色的色相、只改变透明度，不能是透明黑插值出来的灰色。
      expect(color.r, closeTo(AppSidebar.selectedColor.r, 1e-6));
      expect(color.g, closeTo(AppSidebar.selectedColor.g, 1e-6));
      expect(color.b, closeTo(AppSidebar.selectedColor.b, 1e-6));
      expect(color.a, inExclusiveRange(0.0, 0.5));
    }
    await tester.pumpAndSettle();
    final hovered = renderedColor();
    expect(hovered.a, 0.5);
    // 颜色必须带蓝色调；纯白叠在白色侧栏上等于没有 hover。
    expect(hovered.r, lessThan(1.0));
    // 叠在白底上仍要与白底有足够对比，避免 hover 再次“消失”。
    final onWhite = Color.alphaBlend(hovered, Colors.white);
    expect(onWhite.computeLuminance(), lessThan(0.95));

    await gesture.moveTo(const Offset(500, 300));
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final color = renderedColor();
      expect(color.r, closeTo(AppSidebar.selectedColor.r, 1e-6));
      expect(color.g, closeTo(AppSidebar.selectedColor.g, 1e-6));
      expect(color.b, closeTo(AppSidebar.selectedColor.b, 1e-6));
      expect(color.a, inInclusiveRange(0.0, 0.5));
    }
    await tester.pumpAndSettle();
    expect(renderedColor().a, 0.0);
    await gesture.removePointer();
  });

  testWidgets('选中项的图标背后是浅蓝灰圆角块', (tester) async {
    await tester.pumpWidget(_host(selected: AppSection.dashboard));

    final selected = _itemDecoration(tester, AppSidebar.dashboardKey);
    expect(selected.color, AppSidebar.selectedColor);
    expect(selected.borderRadius, BorderRadius.circular(12));

    expect(_itemDecoration(tester, AppSidebar.managerKey).color?.a, 0.0);
    expect(_itemDecoration(tester, AppSidebar.settingsKey).color?.a, 0.0);
  });
}
