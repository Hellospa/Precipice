import 'dart:convert';

import 'package:pre_ui/core/api/api_exception.dart';
import 'package:pre_ui/core/api/file_repository.dart';
import 'package:pre_ui/core/models/element_data.dart';
import 'package:pre_ui/core/storage/manager_store.dart';
import 'package:pre_ui/core/utils/virtual_path.dart';
import 'package:pre_ui/utils/drag_service.dart';
import 'package:pre_ui/utils/message_service.dart';
import 'package:pre_ui/utils/undo_list.dart';
import 'package:share/share.dart';
import 'package:flutter/foundation.dart';

/// 文件浏览器状态与异步操作。
///
/// 目录/搜索/undo 任务等状态全部收拢到这里，页面只负责渲染与转发事件。
class FileBrowserController extends ChangeNotifier {
  FileBrowserController({FileRepository? repository})
    : _repository = repository ?? FileRepository() {
    DragService.instance.dragging.addListener(_onDraggingChanged);
  }

  final FileRepository _repository;

  String currentDirectory = '';
  String _currentVersion = '';
  final UndoList<FileTask> fileTasks = UndoList<FileTask>();

  final List<ElementData> _files = [];
  List<ElementData> _uiFiles = [];
  bool _isSearchMode = false;
  String _searchQuery = '';
  bool _isLoading = false;
  bool _disposed = false;
  int _requestSeq = 0;

  List<ElementData> get files => _files;
  List<ElementData> get uiFiles => _uiFiles;
  bool get isSearchMode => _isSearchMode;
  bool get isLoading => _isLoading;
  String get currentVersion => _currentVersion;

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// 刷新当前目录。返回的 Future 完成时间即请求完成时间，
  /// 供按钮做 loading 态；调用方不需要时可以忽略返回值。
  Future<void> reload() async {
    final seq = ++_requestSeq;
    _isLoading = true;
    _notify();
    try {
      final loaded = await _repository.list(
        path: currentDirectory,
        version: _currentVersion,
      );
      if (_disposed || seq != _requestSeq) {
        return;
      }
      _files
        ..clear()
        ..addAll(loaded);
      _refreshUiFiles();
    } on ApiException catch (error) {
      if (_disposed || seq != _requestSeq) {
        return;
      }
      MsgStackData().pushError(error);
    } finally {
      if (!_disposed && seq == _requestSeq) {
        _isLoading = false;
        _notify();
      }
    }
  }

  /// 启动时恢复上次选择的版本：只更新内存状态，不写回、不刷新。
  ///
  /// 由启动流程（Manager）在第一次 [reload] 之前调用。
  void restoreVersion(String version) {
    if (_currentVersion == version) {
      return;
    }
    _currentVersion = version;
    _notify();
  }

  /// 用户切换版本：写回本地并刷新当前目录。
  Future<void> setVersion(String version) async {
    if (_currentVersion == version) {
      return;
    }
    _currentVersion = version;
    _notify();
    await ManagerStore.instance.saveCurrentVersion(version);
    await reload();
  }

  void openDirectory(String name) {
    currentDirectory = joinPath(currentDirectory, name);
    _notify();
    reload();
  }

  void goUp() {
    if (currentDirectory.isEmpty) {
      return;
    }
    currentDirectory = parentPath(currentDirectory);
    _notify();
    reload();
  }

  void goTo(String rawPath) {
    currentDirectory = normalizePath(rawPath);
    _notify();
    reload();
  }

  void changeMode(int page) {
    if (page == 1) {
      _isSearchMode = true;
      _notify();
    } else if (page == 0) {
      _isSearchMode = false;
      _refreshUiFiles();
      _notify();
    }
  }

  void search(String query) {
    _searchQuery = query;
    _refreshUiFiles();
    _notify();
  }

  void changeSyncMode(String fileName, SyncMode syncMode) {
    fileTasks.add(
      FileTask(
        joinPath(currentDirectory, fileName),
        FileTaskType.changeSyncMode,
        Uint8List.fromList(utf8.encode(syncMode.name)),
      ),
    );
    fileTasks.cover();
    final index = _files.indexWhere((file) => file.fileName == fileName);
    if (index >= 0) {
      _files[index] = _files[index].copyWith(syncMode: syncMode);
    }
    _refreshUiFiles();
    _notify();
  }

  void undo() {
    if (fileTasks.currentIndex <= 0) {
      return;
    }
    fileTasks.undo();
    if (_files.isNotEmpty) {
      _files.removeLast();
    }
    _refreshUiFiles();
    _notify();
  }

  void redo() {
    if (fileTasks.currentIndex >= fileTasks.items.length - 1) {
      return;
    }
    fileTasks.redo();
    final redoTask = fileTasks.getNow();
    if (redoTask == null) {
      return;
    }
    _files.add(
      ElementData(
        fileName: baseName(redoTask.path),
        syncMode: SyncMode.must,
        isDirectory: false,
      ),
    );
    _refreshUiFiles();
    _notify();
  }

  /// 上传当前所有 pending 任务；失败时抛异常让按钮显示失败态。
  Future<void> upload() async {
    final tasks = optimizeTasks(fileTasks.getHistory());
    try {
      await _repository.update(tasks, version: _currentVersion);
    } on ApiException catch (error) {
      MsgStackData().pushError(error);
      rethrow;
    }
    fileTasks.clearFrom(0);
    _notify();
  }

  void _refreshUiFiles() {
    if (_isSearchMode && _searchQuery.isNotEmpty) {
      final query = _searchQuery.toLowerCase();
      _uiFiles = _files
          .where((file) => file.fileName.toLowerCase().contains(query))
          .toList();
    } else {
      _uiFiles = List.of(_files);
    }
  }

  void _onDraggingChanged() {
    final dropped = DragService.instance.dragging.value;
    if (dropped.data.isEmpty) {
      return;
    }
    if (fileTasks.currentIndex < fileTasks.items.length - 1) {
      fileTasks.cover();
    }
    for (final (name, bytes) in dropped.data) {
      final path = joinPath(currentDirectory, name);
      fileTasks.add(FileTask(path, FileTaskType.add, bytes));
      _files.add(
        ElementData(
          fileName: name,
          syncMode: SyncMode.must,
          isDirectory: false,
        ),
      );
    }
    _refreshUiFiles();
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    DragService.instance.dragging.removeListener(_onDraggingChanged);
    super.dispose();
  }
}
