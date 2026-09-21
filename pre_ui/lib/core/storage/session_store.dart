import 'app_preferences.dart';
import 'pref_keys.dart';

/// 登录会话（token）的唯一出入口，底层复用 [AppPreferences]。
class SessionStore {
  SessionStore._();

  static final SessionStore instance = SessionStore._();

  Future<String?> readToken() {
    return AppPreferences.instance.getString(PrefKeys.token);
  }

  Future<void> saveToken(String token) async {
    await AppPreferences.instance.setString(PrefKeys.token, token);
  }

  Future<void> clearToken() async {
    await AppPreferences.instance.remove(PrefKeys.token);
  }

  Future<bool> hasToken() {
    return AppPreferences.instance.containsKey(PrefKeys.token);
  }
}
