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
}
