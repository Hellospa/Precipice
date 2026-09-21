import 'package:flutter/widgets.dart';

/// 应用支持的一种语言。
///
/// [id] 是写入 `PrefKeys.globalLang` 的“语言 id”（沿用历史值），
/// [locale] 是交给 `MaterialApp` / `Localizations` 的 Locale。
class AppLanguage {
  const AppLanguage({
    required this.id,
    required this.locale,
    required this.displayName,
  });

  final String id;
  final Locale locale;
  final String displayName;
}

abstract final class AppLanguages {
  static const String defaultId = 'en_us';

  static const List<AppLanguage> supported = [
    AppLanguage(id: 'en_us', locale: Locale('en'), displayName: 'English'),
    AppLanguage(id: 'simp_chinese', locale: Locale('zh'), displayName: '简体中文'),
  ];

  static AppLanguage get fallback => supported.first;

  /// 按语言 id 查找；未知 id 返回 null，表示跟随系统。
  static AppLanguage? byId(String? id) {
    if (id == null) {
      return null;
    }
    for (final language in supported) {
      if (language.id == id) {
        return language;
      }
    }
    return null;
  }

  /// 按系统 / MaterialApp 的 Locale 匹配语言，例如 zh_CN → 简体中文。
  static AppLanguage? byLocale(Locale locale) {
    for (final language in supported) {
      if (language.locale.languageCode == locale.languageCode) {
        return language;
      }
    }
    return null;
  }
}
