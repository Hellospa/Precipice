import 'package:pre_ui/core/api/api_exception.dart';
import 'package:pre_ui/core/api/version_repository.dart';
import 'package:pre_ui/core/storage/manager_store.dart';
import 'package:pre_ui/utils/message_service.dart';
import 'package:share/version_data.dart';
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
  bool _loading = false;
  bool _disposed = false;
  int _requestSeq = 0;

  List<VersionData> get versions => _versions;
  bool get loading => _loading;
  String? get selectedVersion => _selectedVersion;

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
      _versions = result;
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
