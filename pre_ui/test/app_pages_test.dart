import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/settings/settings_page.dart';

Widget _host(Widget page) {
  return MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: page),
  );
}

void main() {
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
