import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:pre_ui/core/api/api_exception.dart';
import 'package:pre_ui/core/api/file_repository.dart';
import 'package:pre_ui/core/models/element_data.dart';
import 'package:pre_ui/core/models/file_content.dart';
import 'package:pre_ui/core/storage/manager_store.dart';
import 'package:pre_ui/core/utils/virtual_path.dart';
import 'package:pre_ui/utils/message_service.dart';
import 'package:pre_ui/utils/undo_list.dart';
import 'package:share/share.dart';
import 'package:flutter/foundation.dart';

/// 文件浏览器状态与异步操作。
///
/// 目录/搜索/undo 任务等状态全部收拢到这里，页面只负责渲染与转发事件。
///
/// 列表的单一数据源是「服务端列出的 [_baseline]」+「本地待上传的 [fileTasks]」，
/// [_files] 永远是这两者算出来的投影。于是新增、删除、重命名、改同步模式都只要
/// 往任务列表里追加一条再重建投影，撤销和重做不必各自手工修补 UI 状态。
///
/// 这里不碰拖拽、剪贴板之类的平台能力：由界面层把事件转成 [addFiles] 之类的调用，
/// 从而这个类不依赖任何 Web 专有的库，可以脱离浏览器测试。
class FileBrowserController extends ChangeNotifier {
  FileBrowserController({FileRepository? repository})
    : _repository = repository ?? FileRepository();

  final FileRepository _repository;

  String currentDirectory = '';
  String _currentVersion = '';
  final UndoList<FileTask> fileTasks = UndoList<FileTask>();

  /// 服务端列出的当前目录内容，是投影的基准。
  List<ElementData> _baseline = [];

  /// [_baseline] 应用待上传任务后的结果，也是界面展示的那一份。
  List<ElementData> _files = [];
  List<ElementData> _uiFiles = [];
  bool _isSearchMode = false;
  String _searchQuery = '';
  FileSearchScope _searchScope = FileSearchScope.current;
  List<ElementData> _searchResults = [];
  bool _isSearching = false;
  bool _isLoading = false;
  bool _disposed = false;
  int _requestSeq = 0;

  /// 搜索请求的序号：只接受最后一次发出的搜索结果。
  int _searchSeq = 0;

  List<ElementData> get files => _files;
  List<ElementData> get uiFiles => _uiFiles;
  bool get isSearchMode => _isSearchMode;
  bool get isLoading => _isLoading;

  /// 当前选中的搜索范围（搜索框左侧的标签）。
  FileSearchScope get searchScope => _searchScope;

  /// 最近一次提交的搜索关键字（已去掉首尾空白）；空串表示还没搜索。
  String get searchQuery => _searchQuery;

  /// 搜索请求是否还在路上。
  bool get isSearching => _isSearching;

  String get currentVersion => _currentVersion;

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // 列表投影
  // ---------------------------------------------------------------------------

  /// 重建列表：把服务端结果和待上传任务合成界面要显示的那一份。
  void _rebuild() {
    _files = _project(_baseline, _localTasks());
    _refreshUiFiles();
    _notify();
  }

  /// 只取作用于当前目录**直接子项**的任务。
  ///
  /// 任务列表是跨目录累积的（一次上传全部提交），而列表只描述单个目录，所以投影
  /// 前必须按目录过滤：否则在 A 目录的新增/删除会改到 B 目录里的同名文件。
  List<FileTask> _localTasks() {
    return [
      for (final task in fileTasks.getHistory())
        if (_isDirectChildOfCurrentDirectory(task.path)) task,
    ];
  }

  bool _isDirectChildOfCurrentDirectory(String path) {
    return _isDirectChildOf(path, currentDirectory);
  }

  /// [path] 是否正好是 [directory] 的直接子项（不递归）。
  static bool _isDirectChildOf(String path, String directory) {
    if (directory.isEmpty) {
      return !path.contains('/');
    }
    final prefix = '$directory/';
    if (!path.startsWith(prefix)) {
      return false;
    }
    return !path.substring(prefix.length).contains('/');
  }

  /// 把 [tasks] 依次作用到 [baseline] 上，得到要显示的列表。
  ///
  /// 只处理列表层面看得见的东西：存在与否、名字、同步模式。文件内容留在任务里，
  /// 不参与投影。
  static List<ElementData> _project(
    List<ElementData> baseline,
    List<FileTask> tasks,
  ) {
    final result = List.of(baseline);
    for (final task in tasks) {
      final name = baseName(task.path);
      switch (task.type) {
        case FileTaskType.add:
        case FileTaskType.modify:
        case FileTaskType.addByHash:
        case FileTaskType.modifyByHash:
          // 拖拽进来的都是文件；同名文件只是换内容，不重复加一条。
          if (!result.any((entry) => entry.name == name)) {
            result.add(
              ElementData(
                name: name,
                syncMode: SyncMode.must,
                isDirectory: false,
              ),
            );
          }
        case FileTaskType.delete:
          result.removeWhere((entry) => entry.name == name);
        case FileTaskType.rename:
          final newName = utf8.decode(task.appendData);
          final renameIndex = result.indexWhere((entry) => entry.name == name);
          if (renameIndex >= 0) {
            result[renameIndex] = result[renameIndex].copyWith(name: newName);
          }
        case FileTaskType.changeSyncMode:
          final mode = SyncMode.values
              .asNameMap()[utf8.decode(task.appendData).trim()];
          final modeIndex = result.indexWhere((entry) => entry.name == name);
          if (mode != null && modeIndex >= 0) {
            result[modeIndex] = result[modeIndex].copyWith(syncMode: mode);
          }
      }
    }
    return result;
  }

  // ---------------------------------------------------------------------------
  // 目录 / 版本
  // ---------------------------------------------------------------------------

  /// 刷新当前目录。返回的 Future 完成时间即请求完成时间，
  /// 供按钮做 loading 态；调用方不需要时可以忽略返回值。
  Future<void> reload() async {
    final seq = ++_requestSeq;
    // 目录或版本变了，之前在路上的搜索已经过时，结果回来时会被丢掉。
    _searchSeq++;
    _isSearching = false;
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
      _baseline = loaded;
      _rebuild();
    } on ApiException catch (error) {
      if (_disposed || seq != _requestSeq) {
        return;
      }
      MsgStackData().pushError(error);
      return;
    } finally {
      if (!_disposed && seq == _requestSeq) {
        _isLoading = false;
        _notify();
      }
    }
    // 刷新按钮或切换版本时如果正在搜索，用同一关键字在新目录/版本里重搜。
    if (_isSearchMode && _searchQuery.isNotEmpty) {
      await search(_searchQuery);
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
      // 离开搜索模式后，晚到的搜索结果不应再影响列表。
      _searchSeq++;
      _isSearching = false;
      _isSearchMode = false;
      _refreshUiFiles();
      _notify();
    }
  }

  /// 提交一次搜索（搜索框回车、点「搜索」按钮或切换范围标签时调用）。
  ///
  /// [query] 去掉首尾空白后为空时只清空搜索结果、展示当前目录；[scope] 不传
  /// 则沿用当前选中的标签。搜索是异步的，只接受最后一次请求的结果；旧目录或
  /// 旧版本的结果会被丢弃。搜索失败通过全局消息提示，列表回到空结果。
  Future<void> search(String query, {FileSearchScope? scope}) async {
    final trimmed = query.trim();
    _searchQuery = trimmed;
    if (scope != null) {
      _searchScope = scope;
    }
    final seq = ++_searchSeq;

    if (trimmed.isEmpty) {
      _searchResults = [];
      _isSearching = false;
      _refreshUiFiles();
      _notify();
      return;
    }

    _searchResults = [];
    _isSearching = true;
    _refreshUiFiles();
    _notify();

    final directory = currentDirectory;
    final version = _currentVersion;
    final searchScope = _searchScope;
    try {
      final results = await _repository.search(
        path: directory,
        query: trimmed,
        scope: searchScope,
        version: version,
      );
      if (_disposed || seq != _searchSeq) {
        return;
      }
      _searchResults = results;
    } on ApiException catch (error) {
      if (_disposed || seq != _searchSeq) {
        return;
      }
      _searchResults = [];
      MsgStackData().pushError(error);
    } finally {
      if (!_disposed && seq == _searchSeq) {
        _isSearching = false;
        _refreshUiFiles();
        _notify();
      }
    }
  }

  // ---------------------------------------------------------------------------
  // 待上传任务
  // ---------------------------------------------------------------------------

  void changeSyncMode(String name, SyncMode syncMode) {
    changeSyncModeAt(joinPath(currentDirectory, name), syncMode);
  }

  /// 修改 [path]（完整虚拟路径）的同步模式。
  ///
  /// 搜索结果可能来自别的目录，不能再用「当前目录 + name」拼路径，
  /// 所以单独给一个按完整路径操作的入口。
  void changeSyncModeAt(String path, SyncMode syncMode) {
    fileTasks.add(
      FileTask(
        path,
        FileTaskType.changeSyncMode,
        Uint8List.fromList(utf8.encode(syncMode.name)),
      ),
    );
    _rebuild();
  }

  /// 把当前目录下的 [name]（文件或目录）加入删除队列。
  ///
  /// 目录不需要客户端展开成逐文件删除：服务端会按路径前缀连整棵子树一起删。
  void deleteEntry(String name) {
    deleteEntryAt(joinPath(currentDirectory, name));
  }

  /// 把 [path]（完整虚拟路径）加入删除队列；目录会连同子树一起删。
  void deleteEntryAt(String path) {
    fileTasks.add(FileTask(path, FileTaskType.delete, Uint8List(0)));
    _rebuild();
  }

  /// 撤销最后一步操作。
  ///
  /// 只移动任务游标再重建投影，所以对每种任务类型都成立。若被撤销的任务属于别的
  /// 目录，当前目录的列表不会变化——这正是想要的：不会误删当前目录里的同名文件。
  void undo() {
    if (fileTasks.currentIndex < 0) {
      return;
    }
    fileTasks.undo();
    _rebuild();
  }

  void redo() {
    if (fileTasks.currentIndex >= fileTasks.items.length - 1) {
      return;
    }
    fileTasks.redo();
    _rebuild();
  }

  /// 上传当前所有 pending 任务到**新版本**；失败时抛异常让调用方处理。
  ///
  /// 服务端会基于当前版本复制出新版本再应用任务，返回值就是新版本名；
  /// 调用方（`FileManager`）负责用它切换当前版本（`setVersion`），
  /// 因为切换要写本地缓存，而本控制器不做持久化。
  ///
  /// 返回 `null` 表示没有 pending 任务（或服务端没有换版本）。
  Future<String?> upload() async {
    final tasks1 = fileTasks.getHistory();
    if (tasks1.isEmpty) {
      return null;
    }
    final tasks = optimizeTasks(tasks1);
    final String newVersion;
    try {
      final prepared = await _prepareTasksForUpload(tasks);
      newVersion = await _repository.update(prepared, version: _currentVersion);
    } on ApiException catch (error) {
      MsgStackData().pushError(error);
      rethrow;
    }
    // 上传成功后当前投影就是新版本的基准，清空任务队列。
    _baseline = List.of(_files);
    fileTasks.clearFrom(0);
    _rebuild();
    if (newVersion.isEmpty || newVersion == _currentVersion) {
      // 服务端没换版本（理论上不会发生）：照旧向服务端确认一次。
      await reload();
      return null;
    }
    return newVersion;
  }

  /// 把当前 pending 任务上传到服务端缓冲区。
  ///
  /// 缓冲区不是版本：`list` / `download` 都看不到里面的内容，客户端也不会同步，
  /// 要等缓冲区发布到版本后才生效。任务已经交给服务端暂存，所以这里清空本地
  /// 队列并刷新列表——这些改动之后从「缓冲区」面板查看/发布，不再算本地待上传。
  ///
  /// 返回是否真的提交了任务。
  Future<bool> uploadToBuffer() async {
    final tasks1 = fileTasks.getHistory();
    if (tasks1.isEmpty) {
      return false;
    }
    final tasks = optimizeTasks(tasks1);
    try {
      final prepared = await _prepareTasksForUpload(tasks);
      await _repository.updateToBuffer(prepared, version: _currentVersion);
    } on ApiException catch (error) {
      MsgStackData().pushError(error);
      rethrow;
    }
    fileTasks.clearFrom(0);
    _rebuild();
    await reload();
    return true;
  }

  /// 内容类任务先按原始二进制上传到内容寻址的 blob，再把本地任务替换成
  /// `addByHash` / `modifyByHash`（appendData 是 64 位 SHA-256 的 UTF-8）。
  ///
  /// 这样交给 `/api/finder` 或 `/api/buffer` 的 JSON tasks 只包含路径、操作
  /// 和哈希，不再携带大文件字节。上传失败时任务仍留在本地队列，重试可继续；
  /// 相同哈希在本次提交里只上传一次，之前已存在的 blob 通过 HEAD 跳过。
  Future<List<FileTask>> _prepareTasksForUpload(List<FileTask> tasks) async {
    final prepared = <FileTask>[];
    final handledHashes = <String>{};
    for (final task in tasks) {
      final isAdd = task.type == FileTaskType.add;
      final isModify = task.type == FileTaskType.modify;
      if (!isAdd && !isModify) {
        prepared.add(task);
        continue;
      }
      final bytes = task.appendData;
      final hash = sha256.convert(bytes).toString();
      if (handledHashes.add(hash)) {
        if (!await _repository.blobExists(hash, size: bytes.length)) {
          await _repository.uploadBlob(hash, bytes);
        }
      }
      prepared.add(
        FileTask(
          task.path,
          isAdd ? FileTaskType.addByHash : FileTaskType.modifyByHash,
          Uint8List.fromList(utf8.encode(hash)),
        ),
      );
    }
    return prepared;
  }

  void _refreshUiFiles() {
    if (_isSearchMode && _searchQuery.isNotEmpty) {
      _uiFiles = _projectSearchResults();
    } else {
      _uiFiles = List.of(_files);
    }
  }

  /// [path] 是否落在当前搜索范围（全局 / 本层 / 下层）内。
  bool _isInSearchScope(String path) {
    switch (_searchScope) {
      case FileSearchScope.global:
        return true;
      case FileSearchScope.current:
        return _isDirectChildOf(path, currentDirectory);
      case FileSearchScope.subtree:
        final directory = currentDirectory;
        return directory.isEmpty || path.startsWith('$directory/');
    }
  }

  /// 把本地待上传任务应用到服务端搜索结果上，得到界面显示的列表。
  ///
  /// 和目录列表的 [_project] 一样：改名、删除、改同步模式即时生效，撤销/重做
  /// 后从原始搜索结果重算即可还原；新拖入且文件名命中关键字的文件也会出现。
  List<ElementData> _projectSearchResults() {
    final query = _searchQuery.toLowerCase();
    final results = List.of(_searchResults);
    for (final task in fileTasks.getHistory()) {
      final index = results.indexWhere((entry) => entry.path == task.path);
      final name = baseName(task.path);
      switch (task.type) {
        case FileTaskType.add:
        case FileTaskType.modify:
        case FileTaskType.addByHash:
        case FileTaskType.modifyByHash:
          if (index >= 0) {
            continue;
          }
          if (_isInSearchScope(task.path) &&
              name.toLowerCase().contains(query)) {
            results.add(
              ElementData(
                name: name,
                path: task.path,
                syncMode: SyncMode.must,
                isDirectory: false,
              ),
            );
          }
        case FileTaskType.delete:
          if (index >= 0) {
            results.removeAt(index);
          }
        case FileTaskType.rename:
          if (index < 0) {
            continue;
          }
          final newName = utf8.decode(task.appendData);
          final newPath = joinPath(parentPath(task.path), newName);
          if (!_isInSearchScope(newPath) ||
              !newName.toLowerCase().contains(query)) {
            results.removeAt(index);
          } else {
            results[index] = results[index].copyWith(
              name: newName,
              path: newPath,
            );
          }
        case FileTaskType.changeSyncMode:
          if (index < 0) {
            continue;
          }
          final mode = SyncMode.values
              .asNameMap()[utf8.decode(task.appendData).trim()];
          if (mode != null) {
            results[index] = results[index].copyWith(syncMode: mode);
          }
      }
    }
    results.sort((a, b) => (a.path ?? a.name).compareTo(b.path ?? b.name));
    return results;
  }

  /// 把一批文件（拖拽进来的）加入当前目录的新增队列。
  void addFiles(List<(String, Uint8List)> files) {
    for (final (name, bytes) in files) {
      final path = joinPath(currentDirectory, name);
      fileTasks.add(FileTask(path, FileTaskType.add, bytes));
    }
    _rebuild();
  }

  /// 读取 [path] 的文本内容，供在线编辑器使用。
  ///
  /// [version] 缺省用当前版本；调用方可以传打开编辑器时锁定的版本。
  Future<FileContent> readFile(String path, {String? version}) {
    return _repository.read(path: path, version: version ?? _currentVersion);
  }

  /// 把在线编辑器保存的内容加入本地上传队列。
  ///
  /// 和拖拽进来的文件一样，这里只改本地任务；点「上传」生成新版本后才落到服务端。
  void updateFileContent(String path, Uint8List bytes) {
    fileTasks.add(FileTask(path, FileTaskType.modify, bytes));
    _rebuild();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
