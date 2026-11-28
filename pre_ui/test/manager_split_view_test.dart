import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/manager/manager_split_view.dart';

// 默认测试画布是 800x600，正好铺满，避免 SizedBox 宽度被外层约束改写。
const double _windowWidth = 800;
const double _windowHeight = 600;
const double _available = _windowWidth - ManagerSplitView.dividerWidth;
const double _defaultLeft = _available * ManagerSplitView.defaultRatio;

const Key _leftKey = Key('split-left');
const Key _rightKey = Key('split-right');

Widget _host({
  double width = _windowWidth,
  double initialRatio = ManagerSplitView.defaultRatio,
  ValueChanged<double>? onRatioChanged,
}) {
  return MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: width,
          height: _windowHeight,
          child: ManagerSplitView(
            initialRatio: initialRatio,
            onRatioChanged: onRatioChanged,
            left: const SizedBox.expand(key: _leftKey),
            right: const SizedBox.expand(key: _rightKey),
          ),
        ),
      ),
    ),
  );
}

double _widthOf(WidgetTester tester, Key key) =>
    tester.getSize(find.byKey(key)).width;

Future<void> _dragDivider(WidgetTester tester, double deltaX) async {
  await tester.drag(find.byKey(ManagerSplitView.dividerKey), Offset(deltaX, 0));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('默认按 5:2 分栏，分隔条只占固定宽度', (tester) async {
    await tester.pumpWidget(_host());

    expect(
      _widthOf(tester, ManagerSplitView.dividerKey),
      ManagerSplitView.dividerWidth,
    );
    expect(_widthOf(tester, _leftKey), moreOrLessEquals(_defaultLeft));
    expect(
      _widthOf(tester, _rightKey),
      moreOrLessEquals(_available - _defaultLeft),
    );
    expect(
      _widthOf(tester, _leftKey) + _widthOf(tester, _rightKey),
      moreOrLessEquals(_available),
    );
  });

  testWidgets('拖动分隔条按像素调整左右宽度，松手后回调一次', (tester) async {
    final ratios = <double>[];
    await tester.pumpWidget(_host(onRatioChanged: ratios.add));
    final before = _widthOf(tester, _leftKey);

    await _dragDivider(tester, 120);

    final after = _widthOf(tester, _leftKey);
    expect(after, greaterThan(before));
    expect(_widthOf(tester, _rightKey), moreOrLessEquals(_available - after));
    // 只在拖动结束时回调，避免拖动过程中反复写本地存储。
    expect(ratios, hasLength(1));
    expect(ratios.single, moreOrLessEquals(after / _available, epsilon: 0.001));
  });

  testWidgets('左栏不会被拖到最小宽度以下', (tester) async {
    await tester.pumpWidget(_host());

    await _dragDivider(tester, -2000);

    expect(_widthOf(tester, _leftKey), moreOrLessEquals(360));
    expect(_widthOf(tester, _rightKey), moreOrLessEquals(_available - 360));
  });

  testWidgets('右栏不会被拖到最小宽度以下', (tester) async {
    await tester.pumpWidget(_host());

    await _dragDivider(tester, 2000);

    expect(_widthOf(tester, _leftKey), moreOrLessEquals(_available - 180));
    expect(_widthOf(tester, _rightKey), moreOrLessEquals(180));
  });

  testWidgets('双击分隔条恢复默认 5:2', (tester) async {
    final ratios = <double>[];
    await tester.pumpWidget(_host(onRatioChanged: ratios.add));
    await _dragDivider(tester, -240);
    expect(_widthOf(tester, _leftKey), lessThan(_defaultLeft));

    final divider = find.byKey(ManagerSplitView.dividerKey);
    await tester.tap(divider);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(divider);
    await tester.pumpAndSettle();

    expect(_widthOf(tester, _leftKey), moreOrLessEquals(_defaultLeft));
    expect(ratios.last, moreOrLessEquals(ManagerSplitView.defaultRatio));
  });

  testWidgets('窗口窄到放不下两侧最小宽度时各占一半', (tester) async {
    const width = 300.0;
    const available = width - ManagerSplitView.dividerWidth;
    await tester.pumpWidget(_host(width: width));

    expect(tester.takeException(), isNull);
    expect(_widthOf(tester, _leftKey), moreOrLessEquals(available / 2));
    expect(_widthOf(tester, _rightKey), moreOrLessEquals(available / 2));
  });

  testWidgets('分隔条有拖动提示，并且记住的比例会限制在有效范围', (tester) async {
    await tester.pumpWidget(_host(initialRatio: 999));

    final tooltip = tester.widget<Tooltip>(
      find.ancestor(
        of: find.byKey(ManagerSplitView.dividerKey),
        matching: find.byType(Tooltip),
      ),
    );
    expect(tooltip.message, '拖动调整左右宽度，双击恢复默认');
    // 超出范围的比例先被夹到 95%，再受右栏最小宽度约束。
    expect(_widthOf(tester, _leftKey), moreOrLessEquals(_available - 180));
  });
}
