import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/core/i18n/app_language.dart';
import 'package:pre_ui/core/i18n/locale_controller.dart';
import 'package:pre_ui/core/settings/app_settings.dart';
import 'package:pre_ui/core/storage/app_preferences.dart';
import 'package:pre_ui/core/storage/pref_keys.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/settings/settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _host(Widget page) {
  return MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    routes: {
      '/login': (context) => const Scaffold(body: Text('login-page')),
      '/manager': (context) => const Scaffold(body: Text('manager-page')),
    },
    home: Scaffold(body: page),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.instance.debugResetForTest();
    AppSettings.instance.resetForTest();
    LocaleController.instance.value = null;
  });

  testWidgets('语言分段可以切换并恢复跟随系统', (tester) async {
    await tester.pumpWidget(_host(const SettingsPage()));

    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(LocaleController.instance.value, const Locale('en'));

    await tester.tap(find.text('跟随系统'));
    await tester.pumpAndSettle();
    expect(LocaleController.instance.value, isNull);
  });

  testWidgets('字号步进器和行高分段会立即更新设置', (tester) async {
    await tester.pumpWidget(_host(const SettingsPage()));

    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pump();
    expect(AppSettings.instance.editorFontSize, 13);

    await tester.tap(find.text('1.8'));
    await tester.pumpAndSettle();
    expect(AppSettings.instance.editorLineHeight, 1.8);
  });

  testWidgets('字重分段和行号开关会立即更新设置并反映到预览', (tester) async {
    await tester.pumpWidget(_host(const SettingsPage()));

    expect(find.byKey(const Key('settings-editor-line-numbers')), findsNothing);

    final bold = find.text('粗体');
    await tester.ensureVisible(bold);
    await tester.pumpAndSettle();
    await tester.tap(bold);
    await tester.pumpAndSettle();
    expect(AppSettings.instance.editorFontWeight, FontWeight.w700);

    final lineCountSwitch = find.byType(Switch);
    await tester.ensureVisible(lineCountSwitch);
    await tester.pumpAndSettle();
    await tester.tap(lineCountSwitch);
    await tester.pumpAndSettle();

    expect(AppSettings.instance.editorLineCountEnabled, isTrue);
    expect(
      find.byKey(const Key('settings-editor-line-numbers')),
      findsOneWidget,
    );
  });

  testWidgets('重置设置需要确认，确认后恢复默认值', (tester) async {
    await AppSettings.instance.setEditorFontSize(18);
    await AppSettings.instance.setEditorLineHeight(1.8);
    await AppSettings.instance.setEditorFontWeight(FontWeight.w700);
    await AppSettings.instance.setEditorLineCountEnabled(true);
    await LocaleController.instance.setLanguage(AppLanguages.supported.first);

    await tester.pumpWidget(_host(const SettingsPage()));

    final resetButton = find.widgetWithText(OutlinedButton, '重置');
    await tester.ensureVisible(resetButton);
    await tester.pumpAndSettle();
    await tester.tap(resetButton);
    await tester.pumpAndSettle();
    expect(find.text('重置所有设置？'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(TextButton, '重置'),
      ),
    );
    await tester.pumpAndSettle();

    expect(AppSettings.instance.editorFontSize, 12);
    expect(AppSettings.instance.editorLineHeight, 1.4);
    expect(AppSettings.instance.editorFontWeight, FontWeight.w400);
    expect(AppSettings.instance.editorLineCountEnabled, isFalse);
    expect(LocaleController.instance.value, isNull);

    // 让 MsgStackData 的 4 秒自动消失计时器走完，避免测试结束时报 pending timer。
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('窄窗口下设置行改为上下排布且不溢出', (tester) async {
    tester.view.physicalSize = const Size(560, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host(const SettingsPage()));
    await tester.pumpAndSettle();

    expect(find.text('界面语言'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('退出登录需要确认，确认后回到登录页并清除令牌', (tester) async {
    SharedPreferences.setMockInitialValues({PrefKeys.token: 'admin-token'});
    AppPreferences.instance.debugResetForTest();

    await tester.pumpWidget(_host(const SettingsPage()));

    final logoutButton = find.widgetWithText(TextButton, '退出登录');
    await tester.ensureVisible(logoutButton);
    await tester.pumpAndSettle();
    await tester.tap(logoutButton);
    await tester.pumpAndSettle();
    expect(find.text('退出登录？'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(TextButton, '退出登录'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('login-page'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(PrefKeys.token), isNull);
  });
}
