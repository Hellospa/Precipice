import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/core/i18n/app_language.dart';
import 'package:pre_ui/core/i18n/locale_controller.dart';
import 'package:pre_ui/core/settings/app_settings.dart';
import 'package:pre_ui/core/storage/app_preferences.dart';
import 'package:pre_ui/core/storage/pref_keys.dart';
import 'package:pre_ui/utils/editor_typography.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.instance.debugResetForTest();
    AppSettings.instance.resetForTest();
    LocaleController.instance.value = null;
  });

  test('没有保存值时使用编辑器默认值', () async {
    await AppPreferences.instance.init();
    AppSettings.instance.load();

    expect(AppSettings.instance.editorFontSize, 12);
    expect(AppSettings.instance.editorLineHeight, 1.4);
    expect(AppSettings.instance.editorFontWeight, FontWeight.w400);
    expect(AppSettings.instance.editorLineCountEnabled, isFalse);
  });

  test('读取时纠正越界字号、行高和字重，并恢复行号开关', () async {
    SharedPreferences.setMockInitialValues({
      PrefKeys.settingsEditorFontSize: 99,
      PrefKeys.settingsEditorLineHeight: 1.5,
      PrefKeys.settingsEditorFontWeight: 900,
      PrefKeys.settingsEditorLineCount: true,
    });
    AppPreferences.instance.debugResetForTest();

    await AppPreferences.instance.init();
    AppSettings.instance.load();

    expect(AppSettings.instance.editorFontSize, 20);
    expect(AppSettings.instance.editorLineHeight, 1.4);
    expect(AppSettings.instance.editorFontWeight, FontWeight.w700);
    expect(AppSettings.instance.editorLineCountEnabled, isTrue);
  });

  test('修改字号会写盘，超出范围时收敛到边界', () async {
    await AppPreferences.instance.init();

    await AppSettings.instance.setEditorFontSize(25);

    expect(AppSettings.instance.editorFontSize, 20);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt(PrefKeys.settingsEditorFontSize), 20);
  });

  test('修改字重会归一到允许档位，行号开关会写盘', () async {
    await AppPreferences.instance.init();

    await AppSettings.instance.setEditorFontWeight(FontWeight.w900);
    expect(AppSettings.instance.editorFontWeight, FontWeight.w700);

    var prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt(PrefKeys.settingsEditorFontWeight), 700);

    await AppSettings.instance.setEditorLineCountEnabled(true);
    expect(AppSettings.instance.editorLineCountEnabled, isTrue);

    prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(PrefKeys.settingsEditorLineCount), isTrue);
  });

  test('编辑器样式跟随字号、行高和字重设置', () async {
    await AppPreferences.instance.init();

    expect(editorTextStyle().fontSize, 12);
    expect(editorTextStyle().height, 1.4);
    expect(editorTextStyle().fontWeight, FontWeight.w400);

    await AppSettings.instance.setEditorFontSize(16);
    await AppSettings.instance.setEditorLineHeight(1.8);
    await AppSettings.instance.setEditorFontWeight(FontWeight.w700);

    expect(editorTextStyle().fontSize, 16);
    expect(editorTextStyle().height, 1.8);
    expect(editorTextStyle().fontWeight, FontWeight.w700);
  });

  test('重置设置会清掉页面偏好和语言，但保留登录令牌', () async {
    SharedPreferences.setMockInitialValues({
      PrefKeys.token: 'admin-token',
      PrefKeys.globalLang: 'en_us',
      PrefKeys.settingsEditorFontSize: 18,
      PrefKeys.settingsEditorLineHeight: 1.8,
      PrefKeys.settingsEditorFontWeight: 700,
      PrefKeys.settingsEditorLineCount: true,
      PrefKeys.managerSplitRatio: 0.4,
    });
    AppPreferences.instance.debugResetForTest();

    await AppPreferences.instance.init();
    AppSettings.instance.load();
    LocaleController.instance.value = const Locale('en');

    await AppSettings.instance.resetAll();

    expect(AppSettings.instance.editorFontSize, 12);
    expect(AppSettings.instance.editorLineHeight, 1.4);
    expect(AppSettings.instance.editorFontWeight, FontWeight.w400);
    expect(AppSettings.instance.editorLineCountEnabled, isFalse);
    expect(LocaleController.instance.value, isNull);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(PrefKeys.token), 'admin-token');
    expect(prefs.getInt(PrefKeys.settingsEditorFontSize), isNull);
    expect(prefs.getDouble(PrefKeys.settingsEditorLineHeight), isNull);
    expect(prefs.getInt(PrefKeys.settingsEditorFontWeight), isNull);
    expect(prefs.getBool(PrefKeys.settingsEditorLineCount), isNull);
    expect(prefs.getString(PrefKeys.globalLang), isNull);
    // 布局比例不属于页面设置，重置时不应被顺手清掉。
    expect(prefs.getDouble(PrefKeys.managerSplitRatio), 0.4);
  });

  test('跟随系统会删除语言 key，重新初始化后仍是跟随系统', () async {
    await AppPreferences.instance.init();
    await LocaleController.instance.setLanguage(AppLanguages.supported.first);

    var prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(PrefKeys.globalLang), 'en_us');

    await LocaleController.instance.followSystem();
    prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(PrefKeys.globalLang), isNull);

    // 模拟下一次冷启动：没有保存值时必须回到 null（跟随系统），
    // 而不是被 AppPreferences 重新写回 en_us。
    await LocaleController.instance.init();
    expect(LocaleController.instance.value, isNull);
  });
}
