import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';

/// 全局 SharedPreferences 资源管理器。
///
/// 使用约定：
/// - key 统一放在 `PrefKeys` 里，不在业务代码里裸写字符串；
/// - 整个进程只在这里调用一次 `SharedPreferences.getInstance()`；
/// - 默认使用异步方法，未初始化也能直接工作；
/// - 如果调用过 [init] 预热，还可以用 `getXxxSync` 同步读取。
class AppPreferences {
  AppPreferences._();

  static final AppPreferences instance = AppPreferences._();

  SharedPreferences? _prefs;
  Future<SharedPreferences>? _loading;

  /// 预热资源，之后即可使用同步读取方法。可重复调用。
  Future<void> init() async {
    await _instance();
  }

  /// 是否已经完成初始化（即可以使用 `getXxxSync`）。
  bool get isReady => _prefs != null;

  /// 测试用：丢弃已缓存的实例，让下一次访问重新读取 mock 数据。
  @visibleForTesting
  void debugResetForTest() {
    _prefs = null;
    _loading = null;
  }

  /// 需要原生 API 时的逃生通道；使用前必须先 [init]。
  SharedPreferences get raw => _sync;

  Future<SharedPreferences> _instance() {
    final cached = _prefs;
    if (cached != null) {
      return Future.value(cached);
    }
    // 并发调用时共享同一个 Future，避免重复 getInstance。
    //
    // 这里不写任何默认值：语言 key 不存在时表示“跟随系统”，由
    // `LocaleController` 把 null 交给 MaterialApp 解析。以前在这里补写
    // `en_us`，会让首次启动强制英文，也会让“跟随系统”在下次启动时失效。
    return _loading ??= SharedPreferences.getInstance().then((prefs) {
      _prefs = prefs;
      return prefs;
    });
  }

  SharedPreferences get _sync {
    final cached = _prefs;
    if (cached == null) {
      throw StateError(
        'AppPreferences 尚未初始化：请先 await AppPreferences.instance.init()，'
        '或改用异步方法（getString / setString 等）。',
      );
    }
    return cached;
  }

  // ---------------------------------------------------------------------------
  // 异步读取：未初始化也能用
  // ---------------------------------------------------------------------------

  Future<String?> getString(String key) async {
    return (await _instance()).getString(key);
  }

  Future<bool?> getBool(String key) async {
    return (await _instance()).getBool(key);
  }

  Future<int?> getInt(String key) async {
    return (await _instance()).getInt(key);
  }

  Future<double?> getDouble(String key) async {
    return (await _instance()).getDouble(key);
  }

  Future<List<String>?> getStringList(String key) async {
    return (await _instance()).getStringList(key);
  }

  // ---------------------------------------------------------------------------
  // 异步写入：返回是否写入成功
  // ---------------------------------------------------------------------------

  Future<bool> setString(String key, String value) async {
    return (await _instance()).setString(key, value);
  }

  Future<bool> setBool(String key, bool value) async {
    return (await _instance()).setBool(key, value);
  }

  Future<bool> setInt(String key, int value) async {
    return (await _instance()).setInt(key, value);
  }

  Future<bool> setDouble(String key, double value) async {
    return (await _instance()).setDouble(key, value);
  }

  Future<bool> setStringList(String key, List<String> value) async {
    return (await _instance()).setStringList(key, value);
  }

  // ---------------------------------------------------------------------------
  // 管理操作
  // ---------------------------------------------------------------------------

  Future<bool> containsKey(String key) async {
    return (await _instance()).containsKey(key);
  }

  Future<bool> remove(String key) async {
    return (await _instance()).remove(key);
  }

  Future<Set<String>> keys() async {
    return (await _instance()).getKeys();
  }

  /// 清空本应用的全部 SharedPreferences 数据，谨慎调用。
  Future<bool> clear() async {
    return (await _instance()).clear();
  }

  // ---------------------------------------------------------------------------
  // 同步读取：仅在 init / 异步读写之后可用
  // ---------------------------------------------------------------------------

  String? getStringSync(String key) => _sync.getString(key);

  bool? getBoolSync(String key) => _sync.getBool(key);

  int? getIntSync(String key) => _sync.getInt(key);

  double? getDoubleSync(String key) => _sync.getDouble(key);

  List<String>? getStringListSync(String key) => _sync.getStringList(key);
}
