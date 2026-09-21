import 'package:flutter/widgets.dart';

import '../storage/app_preferences.dart';
import '../storage/pref_keys.dart';
import 'app_language.dart';

/// 当前语言的运行时状态。
///
/// - `value == null` 表示跟随系统；
/// - 写入 `PrefKeys.globalLang` 的是 [AppLanguage.id]（语言 id）。
class LocaleController extends ValueNotifier<Locale?> {
  LocaleController._() : super(null);

  static final LocaleController instance = LocaleController._();

  AppLanguage get language {
    final current = value;
    if (current == null) {
      return AppLanguages.fallback;
    }
    return AppLanguages.byLocale(current) ?? AppLanguages.fallback;
  }

  /// 启动时读取本地保存的语言 id；没有或无法识别时跟随系统。
  Future<void> init() async {
    final savedId = await AppPreferences.instance.getString(
      PrefKeys.globalLang,
    );
    value = AppLanguages.byId(savedId)?.locale;
  }

  /// 用户显式选择语言：记住语言 id 并立即生效。
  Future<void> setLanguage(AppLanguage language) async {
    value = language.locale;
    await AppPreferences.instance.setString(PrefKeys.globalLang, language.id);
  }

  /// 恢复“跟随系统”：清掉本地记录的语言 id。
  Future<void> followSystem() async {
    value = null;
    await AppPreferences.instance.remove(PrefKeys.globalLang);
  }
}
