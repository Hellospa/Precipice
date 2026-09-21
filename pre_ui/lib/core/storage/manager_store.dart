import 'app_preferences.dart';
import 'pref_keys.dart';

/// manager 功能相关的本地状态：当前选中的版本。
class ManagerStore {
  ManagerStore._();

  static final ManagerStore instance = ManagerStore._();

  Future<String?> readCurrentVersion() {
    return AppPreferences.instance.getString(PrefKeys.maCachedCurrentVersion);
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
