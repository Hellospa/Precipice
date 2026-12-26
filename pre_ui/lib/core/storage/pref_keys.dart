/// 所有 SharedPreferences key 的唯一定义处。
///
/// 命名约定：`<领域>.<字段>`，例如 `settings.theme_mode`。
/// 业务代码不要直接写字符串 key，统一从这里引用，方便搜索与改名。
abstract final class PrefKeys {
  /// 登录 token。保持原 key 字符串不变，避免老用户丢失登录态。
  static const String token = 'token';

  static const String maCachedCurrentVersion = "manager.cachedCurrentVersion";

  /// manager 左右两栏的宽度比例（左栏占可用宽度的比例）。
  static const String managerSplitRatio = "manager.splitRatio";

  static const String globalLang = "global.mainLanguage";

  /// 页面设置的统一前缀；重置时按前缀批量清理，避免误删登录态等数据。
  static const String settingsPrefix = "settings.";

  /// 文本编辑器的字号（整数，10–20）。
  static const String settingsEditorFontSize = "settings.editor.fontSize";

  /// 文本编辑器的行高（double，只接受 1.2 / 1.4 / 1.6 / 1.8）。
  static const String settingsEditorLineHeight = "settings.editor.lineHeight";

  /// 文本编辑器的字体粗细（int，FontWeight.value：400 / 600 / 700）。
  static const String settingsEditorFontWeight = "settings.editor.fontWeight";

  /// 是否在编辑器左侧显示行号。
  static const String settingsEditorLineCount = "settings.editor.lineCount";
}
