import 'package:pre_ui/core/api/api_exception.dart';
import 'package:pre_ui/core/api/version_repository.dart';
import 'package:pre_ui/core/storage/manager_store.dart';
import 'package:pre_ui/utils/message_service.dart';
import 'package:share/share.dart';
import 'package:flutter/foundation.dart';

/// 版本列表状态与刷新逻辑。
class VersionController extends ChangeNotifier {
  VersionController({
    VersionRepository? repository,
    Future<String?> Function()? readCachedVersion,
  }) : _repository = repository ?? VersionRepository(),
       _readCachedVersion =
           readCachedVersion ?? ManagerStore.instance.readCurrentVersion;

  final VersionRepository _repository;
  final Future<String?> Function() _readCachedVersion;

  List<VersionData> _versions = [];
  String? _selectedVersion;
  String? _currentVersion;
  bool _loading = false;
  bool _disposed = false;
  int _requestSeq = 0;

  List<VersionData> get versions => _versions;
  bool get loading => _loading;
  String? get selectedVersion => _selectedVersion;

  /// 服务端当前正在运行的版本（与 [selectedVersion] 无关，只用于打标记）。
  /// 旧服务端不返回该字段时为 null。
  String? get currentVersion => _currentVersion;

  /// 版本 ID 对应的显示名；找不到时回退为 ID 本身。
  String nameOf(String version) {
    for (final node in _versions) {
      if (node.version == version) {
        return node.name;
      }
    }
    return version;
  }

  /// 标记当前选中的版本；持久化由 `FileBrowserController.setVersion` 负责。
  void select(String? version) {
    if (_selectedVersion == version) {
      return;
    }
    _selectedVersion = version;
    _notify();
  }

  Future<void> refresh() async {
    final seq = ++_requestSeq;
    _loading = true;
    _notify();
    try {
      final result = await _repository.list();
      if (_disposed || seq != _requestSeq) {
        return;
      }
      _versions = result.versions;
      final current = result.currentVersion;
      _currentVersion = current.isEmpty ? null : current;
      await _ensureSelection(seq);
    } on ApiException catch (error) {
      if (_disposed || seq != _requestSeq) {
        return;
      }
      MsgStackData().pushError(error);
    } finally {
      if (!_disposed && seq == _requestSeq) {
        _loading = false;
        _notify();
      }
    }
  }

  /// 把 [version] 设为服务端的当前运行版本。
  ///
  /// 成功后立即更新“运行中”标记；失败时错误已统一弹出，返回 false。
  Future<bool> setRunning(String version) async {
    try {
      final current = await _repository.setRunning(version);
      _currentVersion = current.isEmpty ? null : current;
      _notify();
      return true;
    } on ApiException catch (error) {
      MsgStackData().pushError(error);
      return false;
    }
  }

  /// 只改显示名，版本 ID 保持不变；成功后更新本地版本树里的名字。
  Future<bool> renameVersion(String version, String name) async {
    try {
      final confirmed = await _repository.rename(version, name);
      for (final node in _versions) {
        if (node.version == version) {
          node.name = confirmed;
          break;
        }
      }
      _notify();
      return true;
    } on ApiException catch (error) {
      MsgStackData().pushError(error);
      return false;
    }
  }

  /// 删除 [version] 以及版本树上从它派生出来的所有版本。
  ///
  /// 返回服务端实际删掉的版本名；失败时错误已统一弹出，返回 null。
  /// 删掉的是当前选中版本时，自动切到新的运行版本（没有就切到最新剩下的版本），
  /// 文件浏览器/本地缓存会跟着选中变化一起更新。
  Future<List<String>?> deleteVersionTree(String version) async {
    final ({List<String> deleted, String currentVersion}) result;
    try {
      result = await _repository.deleteVersionTree(version);
    } on ApiException catch (error) {
      MsgStackData().pushError(error);
      return null;
    }

    final deleted = result.deleted.isEmpty ? <String>[version] : result.deleted;
    final deletedSet = deleted.toSet();

    // 换一个新的列表实例：VersionView 通过列表身份判断要不要重算布局。
    _versions = [
      for (final node in _versions)
        if (!deletedSet.contains(node.version)) node,
    ];
    for (final node in _versions) {
      // 重新赋值而不是 removeWhere：版本数据可能来自别处的不可变列表。
      node.childVersions = [
        for (final child in node.childVersions)
          if (!deletedSet.contains(child)) child,
      ];
    }
    _currentVersion = result.currentVersion.isEmpty
        ? null
        : result.currentVersion;

    if (deletedSet.contains(_selectedVersion)) {
      select(_currentVersion ?? _latestVersion()?.version);
    } else {
      _notify();
    }
    return deleted;
  }

  /// 拉完列表后确定选中项：
  /// 有本地缓存就用缓存；没有缓存则默认选时间最新的版本。
  ///
  /// 这里只负责“选中”，写回 prefs 由 `FileBrowserController.setVersion` 统一处理。
  Future<void> _ensureSelection(int seq) async {
    if (_versions.isEmpty) {
      return;
    }
    final cached = await _readCachedVersion();
    if (_disposed || seq != _requestSeq) {
      return;
    }
    if (cached != null && cached.isNotEmpty) {
      select(cached);
      return;
    }
    select(_latestVersion()?.version);
  }

  /// 时间最晚的版本；时间相同则取列表里靠前的那个。
  VersionData? _latestVersion() {
    VersionData? latest;
    for (final version in _versions) {
      if (latest == null || version.timestamp.isAfter(latest.timestamp)) {
        latest = version;
      }
    }
    return latest;
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
