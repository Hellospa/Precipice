import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/dashboard/dashboard_page.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/settings/settings_page.dart';
import 'package:pre_ui/shell/placeholder_page.dart';

Widget _host(Widget page) {
  return MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: page),
  );
}

void main() {
  testWidgets('仪表盘占位页显示图标、标题与说明', (tester) async {
    await tester.pumpWidget(_host(const DashboardPage()));

    expect(find.byType(PlaceholderPage), findsOneWidget);
    expect(find.text('仪表盘'), findsOneWidget);
    expect(find.text('运行状态和统计信息会展示在这里。'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('设置页显示语言、编辑器和账户入口', (tester) async {
    await tester.pumpWidget(_host(const SettingsPage()));

    expect(find.text('设置'), findsOneWidget);
    expect(find.text('界面语言'), findsOneWidget);
    expect(find.text('字号'), findsOneWidget);
    expect(find.text('行高'), findsOneWidget);
    expect(find.text('退出登录'), findsWidgets);
    expect(find.text('重置所有设置'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
