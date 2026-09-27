import 'app_preferences.dart';
import 'pref_keys.dart';

/// manager 功能相关的本地状态：当前选中的版本。
class ManagerStore {
  ManagerStore._();

  static final ManagerStore instance = ManagerStore._();

  Future<String?> readCurrentVersion() {
    return AppPreferences.instance.getString(PrefKeys.maCachedCurrentVersion);
  }

  /// 同步读取，供 `build` 这类不能 await 的地方使用。
  ///
  /// 依赖 `main()` 里已经 `await AppPreferences.instance.init()`；
  /// 未初始化时返回 null，而不是抛异常。
  String? readCurrentVersionSync() {
    if (!AppPreferences.instance.isReady) {
      return null;
    }
    return AppPreferences.instance.getStringSync(
      PrefKeys.maCachedCurrentVersion,
    );
  }

  Future<void> saveCurrentVersion(String version) async {
    await AppPreferences.instance.setString(
      PrefKeys.maCachedCurrentVersion,
      version,
    );
  }

  Future<void> clearCurrentVersion() async {
    await AppPreferences.instance.remove(PrefKeys.maCachedCurrentVersion);
  }
}
