import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../i18n/locale_controller.dart';
import '../storage/app_preferences.dart';
import '../storage/pref_keys.dart';

/// 本机界面偏好：目前只有文本编辑器的排版参数。
///
/// 设置项都是“改了立刻生效”的，所以这里只做三件事：读取时纠正非法值、
/// 修改时先更新内存再写盘、写盘失败时回滚。界面通过 [ChangeNotifier]
/// 监听，不依赖设置页是否还在前台。
class AppSettings extends ChangeNotifier {
  AppSettings._();

  static final AppSettings instance = AppSettings._();

  static const int minEditorFontSize = 10;
  static const int maxEditorFontSize = 20;
  static const int defaultEditorFontSize = 12;
  static const double defaultEditorLineHeight = 1.4;

  /// 允许的字体粗细；只提供常用档位，读取旧值时归一到最近的一档。
  ///
  /// 字体资源只有 FiraCode Regular，w700 由引擎合成粗体；中间档位在
  /// 当前字体下看不出区别，所以不放进界面。
  static const List<FontWeight> editorFontWeights = [
    FontWeight.w400,
    FontWeight.w700,
  ];

  static const FontWeight defaultEditorFontWeight = FontWeight.w400;

  /// 默认不显示行号，保持加入该选项之前的编辑器外观。
  static const bool defaultEditorLineCountEnabled = false;

  /// 允许的行高；界面只提供这几档，读取旧值时也归一到最近的一档。
  static const List<double> editorLineHeights = [1.2, 1.4, 1.6, 1.8];

  int _editorFontSize = defaultEditorFontSize;
  double _editorLineHeight = defaultEditorLineHeight;
  FontWeight _editorFontWeight = defaultEditorFontWeight;
  bool _editorLineCountEnabled = defaultEditorLineCountEnabled;

  int get editorFontSize => _editorFontSize;

  double get editorLineHeight => _editorLineHeight;

  FontWeight get editorFontWeight => _editorFontWeight;

  /// 是否在编辑器左侧显示行号。
  bool get editorLineCountEnabled => _editorLineCountEnabled;

  /// 启动时在 `AppPreferences.init()` 之后调用。
  ///
  /// 使用同步读取：此时偏好已经预热，页面构建时不需要再等一次 Future。
  void load() {
    if (!AppPreferences.instance.isReady) {
      return;
    }

    final fontSize = AppPreferences.instance.getIntSync(
      PrefKeys.settingsEditorFontSize,
    );
    if (fontSize != null) {
      _editorFontSize = fontSize
          .clamp(minEditorFontSize, maxEditorFontSize)
          .toInt();
    }

    final lineHeight = AppPreferences.instance.getDoubleSync(
      PrefKeys.settingsEditorLineHeight,
    );
    if (lineHeight != null) {
      _editorLineHeight = _nearestLineHeight(lineHeight);
    }

    final fontWeight = AppPreferences.instance.getIntSync(
      PrefKeys.settingsEditorFontWeight,
    );
    if (fontWeight != null) {
      _editorFontWeight = _nearestFontWeight(fontWeight);
    }

    final lineCount = AppPreferences.instance.getBoolSync(
      PrefKeys.settingsEditorLineCount,
    );
    if (lineCount != null) {
      _editorLineCountEnabled = lineCount;
    }
  }

  /// 设置编辑器字号；返回是否成功写盘。
  Future<bool> setEditorFontSize(int value) async {
    final next = value.clamp(minEditorFontSize, maxEditorFontSize).toInt();
    if (next == _editorFontSize) {
      return true;
    }

    final previous = _editorFontSize;
    _editorFontSize = next;
    notifyListeners();

    final saved = await AppPreferences.instance.setInt(
      PrefKeys.settingsEditorFontSize,
      next,
    );
    if (!saved) {
      _editorFontSize = previous;
      notifyListeners();
    }
    return saved;
  }

  /// 设置编辑器行高；不在预设档位里的值会归一到最近的一档。
  Future<bool> setEditorLineHeight(double value) async {
    final next = _nearestLineHeight(value);
    if (next == _editorLineHeight) {
      return true;
    }

    final previous = _editorLineHeight;
    _editorLineHeight = next;
    notifyListeners();

    final saved = await AppPreferences.instance.setDouble(
      PrefKeys.settingsEditorLineHeight,
      next,
    );
    if (!saved) {
      _editorLineHeight = previous;
      notifyListeners();
    }
    return saved;
  }

  /// 设置编辑器字体粗细；不在预设档位里的值会归一到最近的一档。
  Future<bool> setEditorFontWeight(FontWeight value) async {
    final next = _nearestFontWeight(value.value);
    if (next == _editorFontWeight) {
      return true;
    }

    final previous = _editorFontWeight;
    _editorFontWeight = next;
    notifyListeners();

    final saved = await AppPreferences.instance.setInt(
      PrefKeys.settingsEditorFontWeight,
      next.value,
    );
    if (!saved) {
      _editorFontWeight = previous;
      notifyListeners();
    }
    return saved;
  }

  /// 是否在编辑器左侧显示行号。
  Future<bool> setEditorLineCountEnabled(bool value) async {
    if (value == _editorLineCountEnabled) {
      return true;
    }

    final previous = _editorLineCountEnabled;
    _editorLineCountEnabled = value;
    notifyListeners();

    final saved = await AppPreferences.instance.setBool(
      PrefKeys.settingsEditorLineCount,
      value,
    );
    if (!saved) {
      _editorLineCountEnabled = previous;
      notifyListeners();
    }
    return saved;
  }

  /// 恢复所有页面设置：语言跟随系统，其余清掉 `settings.*`。
  ///
  /// 不碰 `token`、版本缓存和布局比例：退出登录/清除缓存是各自独立的动作，
  /// 不能因为“重置设置”顺手把用户踢下线。
  Future<void> resetAll() async {
    _editorFontSize = defaultEditorFontSize;
    _editorLineHeight = defaultEditorLineHeight;
    _editorFontWeight = defaultEditorFontWeight;
    _editorLineCountEnabled = defaultEditorLineCountEnabled;
    notifyListeners();

    await LocaleController.instance.followSystem();

    final keys = await AppPreferences.instance.keys();
    for (final key in keys) {
      if (key.startsWith(PrefKeys.settingsPrefix)) {
        await AppPreferences.instance.remove(key);
      }
    }
  }

  /// 测试用：把内存值恢复到默认，不触碰 SharedPreferences。
  @visibleForTesting
  void resetForTest() {
    _editorFontSize = defaultEditorFontSize;
    _editorLineHeight = defaultEditorLineHeight;
    _editorFontWeight = defaultEditorFontWeight;
    _editorLineCountEnabled = defaultEditorLineCountEnabled;
    notifyListeners();
  }

  /// 取离 [value] 最近的一档行高；正好在中间时保留靠前的一档。
  static double _nearestLineHeight(double value) {
    var best = editorLineHeights.first;
    for (final candidate in editorLineHeights.skip(1)) {
      if ((candidate - value).abs() < (best - value).abs()) {
        best = candidate;
      }
    }
    return best;
  }

  /// 取离 [value] 最近的一档字重；正好在中间时保留靠前的一档。
  static FontWeight _nearestFontWeight(int value) {
    var best = editorFontWeights.first;
    for (final candidate in editorFontWeights.skip(1)) {
      if ((candidate.value - value).abs() < (best.value - value).abs()) {
        best = candidate;
      }
    }
    return best;
  }
}
