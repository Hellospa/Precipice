import 'package:flutter/material.dart';
import 'package:pre_ui/core/controllers/buffer_controller.dart';
import 'package:pre_ui/core/controllers/file_browser_controller.dart';
import 'package:pre_ui/core/controllers/version_controller.dart';
import 'package:pre_ui/core/storage/manager_store.dart';
import 'package:pre_ui/manager/file_manager.dart';
import 'package:pre_ui/manager/manager_background.dart';
import 'package:pre_ui/manager/manager_split_view.dart';
import 'package:pre_ui/manager/text_editor_panel.dart';
import 'package:pre_ui/manager/version_panel.dart';
import 'package:pre_ui/manager/drop_overlay.dart';
import 'package:pre_ui/utils/drag_service.dart';
import 'package:pre_ui/utils/message_service.dart';

class Manager extends StatefulWidget {
  const Manager({super.key});

  @override
  _ManagerState createState() => _ManagerState();
}

class _ManagerState extends State<Manager> {
  late final VersionController _versionController;
  late final FileBrowserController _fileBrowser;
  late final BufferController _bufferController;

  /// 左右两栏的宽度比例（左栏占可用宽度的比例），持久化在本地。
  late double _splitRatio;

  /// 正在编辑的文件路径；null 表示右栏显示版本面板。
  String? _editingPath;

  /// 打开编辑器时锁定的版本，避免加载途中切版本读到别的内容。
  String _editingVersion = '';

  @override
  void initState() {
    super.initState();
    _splitRatio =
        ManagerStore.instance.readSplitRatioSync() ??
        ManagerSplitView.defaultRatio;
    _fileBrowser = FileBrowserController();
    _bufferController = BufferController();
    _versionController = VersionController();
    _versionController.addListener(_onVersionSelectionChanged);
    DragService.instance.dragging.addListener(_onFilesDropped);
    _bootstrap();
  }

  /// 拖拽是平台能力，由界面层接线：把拖进来的文件交给文件浏览器排队。
  void _onFilesDropped() {
    final dropped = DragService.instance.dragging.value;
    if (dropped.data.isEmpty) {
      return;
    }
    _fileBrowser.addFiles(dropped.data);
  }

  /// 启动时机：先读本地缓存的版本 id。
  ///
  /// - 有缓存：并行加载目录与版本列表；
  /// - 无缓存：等版本列表回来，由 `VersionController` 选中时间最新的版本，
  ///   再经 [_onVersionSelectionChanged] 触发目录加载。
  Future<void> _bootstrap() async {
    final cached = await ManagerStore.instance.readCurrentVersion();
    if (!mounted) {
      return;
    }
    if (cached != null && cached.isNotEmpty) {
      _fileBrowser.restoreVersion(cached);
      _versionController.select(cached);
      await Future.wait([_fileBrowser.reload(), _versionController.refresh()]);
      return;
    }
    await _versionController.refresh();
    if (!mounted) {
      return;
    }
    // 版本列表为空或拉取失败时没有任何选中项，回退到服务端默认版本。
    if ((_versionController.selectedVersion ?? '').isEmpty) {
      await _fileBrowser.reload();
    }
  }

  /// 用户点选版本：只更新选中态，后续统一由监听处理。
  void _onVersionSelected(String version) {
    _versionController.select(version);
  }

  /// 上传/发布生成了新版本：重新拉版本树并选中它。
  ///
  /// `FileManager` 已经先把文件浏览器切到新版本并写回本地缓存，这里刷新列表后
  /// `VersionController` 会按缓存选中新版本，监听再把缓冲区切到同一个版本。
  Future<void> _onVersionCreated(String version) async {
    await _versionController.refresh();
    if (!mounted) {
      return;
    }
    _versionController.select(version);
  }

  /// 用户拖完分隔条或双击复位：记住比例，下次打开 Manager 继续用。
  void _onSplitRatioChanged(double ratio) {
    _splitRatio = ratio;
    ManagerStore.instance.saveSplitRatio(ratio);
  }

  /// 用户右键文件选择「编辑」：把右栏换成文本编辑视图。
  void _onEditFile(String path) {
    setState(() {
      _editingPath = path;
      _editingVersion = _fileBrowser.currentVersion;
    });
  }

  /// 关闭编辑器，回到版本面板。
  void _closeEditor() {
    if (_editingPath == null) {
      return;
    }
    setState(() {
      _editingPath = null;
    });
  }

  /// 选中版本变化（用户点击 / 无缓存时的默认选中）都走这里，
  /// `setVersion` 内部会写回 prefs 并刷新文件列表；缓冲区也跟着切到该版本。
  void _onVersionSelectionChanged() {
    final selected = _versionController.selectedVersion;
    if (selected == null || selected.isEmpty) {
      return;
    }
    // 编辑视图锁定了打开时的版本，切版本后路径可能不存在，直接回到版本面板。
    if (_editingPath != null) {
      setState(() {
        _editingPath = null;
      });
    }
    _fileBrowser.setVersion(selected);
    _bufferController.refresh(selected);
  }

  @override
  void dispose() {
    _versionController.removeListener(_onVersionSelectionChanged);
    DragService.instance.dragging.removeListener(_onFilesDropped);
    _versionController.dispose();
    _fileBrowser.dispose();
    _bufferController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editingPath = _editingPath;
    // Manager 是独立路由，必须自己提供 Material 祖先：FileManager 里的
    // TextField / ElevatedButton / Tooltip 与文件 tile 的 InkWell 都要向上找
    // Material，缺了会直接抛 “No Material widget found.”。
    return Scaffold(
      body: Stack(
        children: [
          ManagerBackground(),
          Positioned.fill(
            child: ManagerSplitView(
              initialRatio: _splitRatio,
              onRatioChanged: _onSplitRatioChanged,
              left: FileManager(
                controller: _fileBrowser,
                bufferController: _bufferController,
                onVersionCreated: _onVersionCreated,
                onEditFile: _onEditFile,
              ),
              // 右栏可以是任意视图：默认版本树，打开编辑器时换成文本编辑视图。
              right: editingPath == null
                  ? VersionPanel(
                      controller: _versionController,
                      onVersionSelected: _onVersionSelected,
                    )
                  : TextEditorPanel(
                      key: ValueKey('editor:$editingPath'),
                      path: editingPath,
                      version: _editingVersion,
                      controller: _fileBrowser,
                      onClose: _closeEditor,
                    ),
            ),
          ),
          MessageStack(),
          ValueListenableBuilder(
            valueListenable: DragService.instance.dragging,
            builder: (_, dragging, _) {
              return dragging.dragging
                  ? DropOverlay()
                  : const SizedBox.shrink();
            },
          ),
        ],
      ),
    );
  }
}
