import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/manager/manager_side_panel.dart';

Widget _host(Widget panel) {
  return MaterialApp(
    home: Scaffold(body: SizedBox(width: 320, height: 480, child: panel)),
  );
}

void main() {
  testWidgets('通用面板可以放任意视图，标题栏按钮可用', (tester) async {
    var refreshCalls = 0;
    await tester.pumpWidget(
      _host(
        ManagerSidePanel(
          title: '其他视图',
          icon: const Icon(Icons.dashboard_customize_outlined),
          actions: [
            IconButton(
              onPressed: () => refreshCalls++,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
          child: const Center(child: Text('other-view')),
        ),
      ),
    );

    expect(find.text('其他视图'), findsOneWidget);
    expect(find.byIcon(Icons.dashboard_customize_outlined), findsOneWidget);
    expect(find.text('other-view'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.refresh_rounded));
    expect(refreshCalls, 1);
  });

  testWidgets('不传标题时只渲染内容', (tester) async {
    await tester.pumpWidget(
      _host(const ManagerSidePanel(child: Text('content-only'))),
    );

    expect(find.text('content-only'), findsOneWidget);
    expect(tester.getTopLeft(find.text('content-only')).dy, 4);
  });

  testWidgets('标题过长时省略而不是撑破面板', (tester) async {
    await tester.pumpWidget(
      _host(
        ManagerSidePanel(
          title: '一个非常非常长的侧边面板标题，长到需要省略号',
          actions: [
            IconButton(
              onPressed: () {},
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
          child: const SizedBox.shrink(),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });
}
