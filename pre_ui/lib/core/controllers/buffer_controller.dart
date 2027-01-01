import 'package:flutter/foundation.dart';

import '../api/api_exception.dart';
import '../api/file_repository.dart';
import '../models/buffer_task.dart';
import '../../utils/message_service.dart';

/// 上传缓冲区状态：当前版本还没发布到版本的改动。
///
/// 缓冲区在服务端按版本分桶：`Manager` 在启动/切换版本时调用 [refresh]，
/// 发布或丢弃成功后本类自己再拉一次，保证工具栏徽标与缓冲面板一致。
class BufferController extends ChangeNotifier {
  /// 创建缓冲区状态；[repository] 仅测试时注入。
  BufferController({FileRepository? repository})
    : _repository = repository ?? FileRepository();

  final FileRepository _repository;

  String _version = '';
  List<BufferTask> _tasks = const [];
  bool _loading = false;
  bool _busy = false;
  bool _disposed = false;
  int _requestSeq = 0;

  /// 当前查看的版本（缓冲区按版本分桶）。
  String get version => _version;

  /// 该版本还没发布的改动。
  List<BufferTask> get tasks => _tasks;

  /// 待发布改动数量（工具栏徽标用）。
  int get pending => _tasks.length;

  /// 是否有待发布改动。
  bool get hasPending => _tasks.isNotEmpty;

  /// 是否正在拉取缓冲区。
  bool get loading => _loading;

  /// 是否正在发布/丢弃。
  bool get busy => _busy;

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// 切到 [version] 并刷新它的缓冲区；空版本直接清空。
  Future<void> refresh(String version) async {
    final seq = ++_requestSeq;
    _version = version;
    if (version.isEmpty) {
      _tasks = const [];
      _loading = false;
      _notify();
      return;
    }
    _loading = true;
    _notify();
    try {
      final tasks = await _repository.listBuffer(version: version);
      if (_disposed || seq != _requestSeq) {
        return;
      }
      _tasks = tasks;
    } on ApiException catch (error) {
      if (_disposed || seq != _requestSeq) {
        return;
      }
      _tasks = const [];
      MsgStackData().pushError(error);
    } finally {
      if (!_disposed && seq == _requestSeq) {
        _loading = false;
        _notify();
      }
    }
  }

  /// 把当前版本的缓冲区发布到一个**新版本**。
  ///
  /// 返回 `(applied: 应用的任务数, version: 新版本名)`。成功后本控制器跟着切到
  /// 新版本（缓冲区按版本分桶，新版本自然是空的）；文件浏览器与版本树的切换
  /// 由调用方处理。
  Future<({int applied, String version, String name})> publish() async {
    if (_version.isEmpty || _busy) {
      return (applied: 0, version: _version, name: '');
    }
    _busy = true;
    _notify();
    try {
      final result = await _repository.publishBuffer(version: _version);
      final version = result.version.isEmpty ? _version : result.version;
      await refresh(version);
      return (applied: result.applied, version: version, name: result.name);
    } on ApiException catch (error) {
      MsgStackData().pushError(error);
      rethrow;
    } finally {
      _busy = false;
      _notify();
    }
  }

  /// 丢弃当前版本的缓冲区，返回被丢掉的任务数。
  Future<int> discard() => _run(_repository.discardBuffer);

  /// 丢弃专用：置忙、执行、成功后刷新缓冲区。
  Future<int> _run(Future<int> Function({String? version}) action) async {
    if (_version.isEmpty || _busy) {
      return 0;
    }
    _busy = true;
    _notify();
    try {
      final count = await action(version: _version);
      await refresh(_version);
      return count;
    } on ApiException catch (error) {
      MsgStackData().pushError(error);
      rethrow;
    } finally {
      _busy = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
