import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pre_ui/core/controllers/file_browser_controller.dart';
import 'package:pre_ui/core/models/element_data.dart';
import 'package:pre_ui/core/utils/virtual_path.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/manager/file.dart';
import 'package:pre_ui/manager/tile_context_menu.dart';
import 'package:pre_ui/utils/message_service.dart';
import 'package:pre_ui/utils/standrand_widgets.dart';
import 'package:share/share.dart';

class FileManager extends StatefulWidget {
  const FileManager({super.key, required this.controller});

  /// 由 Manager 持有，方便版本切换时驱动文件列表刷新。
  final FileBrowserController controller;

  @override
  _FileManagerState createState() => _FileManagerState();
}

class _FileManagerState extends State<FileManager> {
  final TextEditingController directoryController = TextEditingController();

  /// 目录模式 / 搜索模式各自的输入内容，互不覆盖。
  String _directoryText = '';
  String _searchText = '';

  /// 上一次看到的浏览器状态，用来识别「
  /// 目录变了」和「模式变了」。
  String? _lastDirectory;
  bool _lastSearchMode = false;

  int _updateSelectedOption = 0;

  FileBrowserController get _browser => widget.controller;

  @override
  void initState() {
    super.initState();
    _lastDirectory = _browser.currentDirectory;
    _lastSearchMode = _browser.isSearchMode;
    _directoryText = _browser.currentDirectory;
    directoryController.text = _directoryText;
    _browser.addListener(_onBrowserChanged);
  }

  @override
  void dispose() {
    _browser.removeListener(_onBrowserChanged);
    directoryController.dispose();
    super.dispose();
  }

  void _onBrowserChanged() {
    if (!mounted) {
      return;
    }
    final directory = _browser.currentDirectory;
    final searchMode = _browser.isSearchMode;

    // 只有目录真的变了（点文件夹 / 返回上级 / 跳转）才更新输入框，
    // 其它通知（加载状态、上传、拖拽等）不再覆盖用户输入的内容。
    if (directory != _lastDirectory) {
      _lastDirectory = directory;
      _directoryText = directory;
      if (!searchMode) {
        _setFieldText(directory);
      }
    }

    // 切换模式时换成该模式缓存的内容：搜索词不会被目录覆盖，反之亦然。
    if (searchMode != _lastSearchMode) {
      _lastSearchMode = searchMode;
      _setFieldText(searchMode ? _searchText : _directoryText);
      if (searchMode) {
        // 恢复到搜索模式时，列表也跟着缓存的搜索词走，避免输入框与列表不一致。
        _browser.search(_searchText);
      }
    }

    setState(() {});
  }

  /// 写入输入框，并把光标放到末尾。
  void _setFieldText(String text) {
    if (directoryController.text == text) {
      return;
    }
    directoryController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _rememberFieldText(String value) {
    if (_browser.isSearchMode) {
      _searchText = value;
    } else {
      _directoryText = value;
    }
  }

  // ---------------------------------------------------------------------------
  // 右键菜单
  // ---------------------------------------------------------------------------

  /// 文件 tile 的菜单：切换同步模式 + 复制路径 + 删除。
  List<TileMenuItem> _fileMenuItems(ElementData file) {
    final l10n = AppLocalizations.of(context);
    final path = joinPath(_browser.currentDirectory, file.name);
    return [
      TileMenuItem.header(l10n.tileMenuSyncMode),
      for (final mode in SyncMode.values)
        TileMenuItem.action(
          syncModeLabel(l10n, mode),
          leading: _syncModeDot(mode),
          trailing: file.syncMode == mode ? _checkMark : null,
          onSelected: () => _browser.changeSyncMode(file.name, mode),
        ),
      const TileMenuItem.divider(),
      TileMenuItem.header(l10n.tileMenuActions),
      TileMenuItem.action(
        l10n.tileMenuCopyPath,
        leading: _menuIcon(Icons.copy_rounded),
        onSelected: () => _copyPath(path),
      ),
      _deleteMenuItem(file.name, isDirectory: false),
    ];
  }

  /// 目录 tile 的菜单：进入目录（`..` 为返回上级）+ 复制路径 + 删除。
  ///
  /// `..` 不是真实条目，没有可删的东西，所以不给删除项。
  List<TileMenuItem> _directoryMenuItems(String name, {bool isParent = false}) {
    final l10n = AppLocalizations.of(context);
    final path = isParent
        ? parentPath(_browser.currentDirectory)
        : joinPath(_browser.currentDirectory, name);
    return [
      TileMenuItem.action(
        isParent ? l10n.tileMenuGoUp : l10n.tileMenuOpen,
        leading: _menuIcon(Icons.folder_open_rounded),
        onSelected: isParent
            ? _browser.goUp
            : () => _browser.openDirectory(name),
      ),
      TileMenuItem.action(
        l10n.tileMenuCopyPath,
        leading: _menuIcon(Icons.copy_rounded),
        onSelected: () => _copyPath(path),
      ),
      if (!isParent) ...[
        const TileMenuItem.divider(),
        _deleteMenuItem(name, isDirectory: true),
      ],
    ];
  }

  TileMenuItem _deleteMenuItem(String name, {required bool isDirectory}) {
    return TileMenuItem.action(
      AppLocalizations.of(context).tileMenuDelete,
      leading: _menuIcon(Icons.delete_outline_rounded, color: PColors.roseRed),
      onSelected: () => _confirmDelete(name, isDirectory: isDirectory),
    );
  }

  /// 删除是不可逆的界面操作，先确认再入队。
  ///
  /// 入队后只是本地列表变化，点「上传」才会提交到服务端，所以文案里要说清楚。
  Future<void> _confirmDelete(String name, {required bool isDirectory}) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        title: Text(
          isDirectory ? l10n.tileMenuDeleteDirectory : l10n.tileMenuDeleteFile,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: PColors.darkTextColor,
          ),
        ),
        content: Text(
          isDirectory
              ? l10n.tileMenuDeleteDirectoryHint(name)
              : l10n.tileMenuDeleteFileHint(name),
          style: const TextStyle(fontSize: 12, color: PColors.darkTextColor),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              l10n.tileMenuDelete,
              style: const TextStyle(color: PColors.roseRed),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }
    _browser.deleteEntry(name);
  }

  /// 复制虚拟路径到剪贴板，并给一个轻提示。
  Future<void> _copyPath(String path) async {
    final l10n = AppLocalizations.of(context);
    await Clipboard.setData(ClipboardData(text: path));
    if (!mounted) {
      return;
    }
    MsgStackData().push(MessageType.info, l10n.tileMenuCopied);
  }

  Widget _syncModeDot(SyncMode mode) {
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: syncModeDotColor(mode),
      ),
    );
  }

  Widget _menuIcon(IconData icon, {Color color = PColors.primaryColor}) {
    return Icon(icon, size: 14, color: color);
  }

  static const Widget _checkMark = Icon(
    Icons.check,
    size: 16,
    color: PColors.primaryColor,
  );

  int _showUpdateOptionDialog(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    showGeneralDialog(
      context: context,
      transitionDuration: const Duration(milliseconds: 120),
      transitionBuilder: (context, animation, secondAnimation, child) {
        return FadeTransition(opacity: animation, child: child);
      },
      pageBuilder: (context, animation, secondAnimation) {
        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          constraints: const BoxConstraints(maxWidth: 400, maxHeight: 300),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 24,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      l10n.updateTitle,
                      style: const TextStyle(
                        color: PColors.darkTextColor,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    _updateSelectedOption = 1;
                  },
                  child: Row(
                    spacing: 16,
                    children: [
                      Image.asset(
                        'assets/images/manager/update-buffer.png',
                        width: 28,
                        height: 28,
                        color: PColors.roseRed,
                      ),
                      Text(
                        l10n.updateToBuffer,
                        style: const TextStyle(color: PColors.roseRed),
                      ),
                    ],
                  ),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    _updateSelectedOption = 2;
                  },
                  child: Row(
                    spacing: 16,
                    children: [
                      Image.asset(
                        'assets/images/manager/update-version.png',
                        width: 28,
                        height: 28,
                        color: PColors.lightGreen,
                      ),
                      Text(
                        l10n.updateToVersion,
                        style: const TextStyle(color: PColors.lightGreen),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withAlpha(200), width: 3),
        color: PColors.lightBlue.withAlpha(45),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Column(
          spacing: 8,
          children: [
            _showTopToolbar(context),
            DirectoryTile(
              directoryName: '..',
              onTap: _browser.goUp,
              onSecondaryTap: (position) => showTileContextMenu(
                context,
                position,
                _directoryMenuItems('..', isParent: true),
              ),
            ),
            Expanded(
              child: RepaintBoundary(
                child: ListView.builder(
                  itemExtent: 48,
                  itemCount: _browser.uiFiles.length,
                  itemBuilder: (context, index) {
                    final file = _browser.uiFiles[index];
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: file.isDirectory
                          ? DirectoryTile(
                              directoryName: file.name,
                              onTap: () {
                                _browser.openDirectory(file.name);
                              },
                              onSecondaryTap: (position) => showTileContextMenu(
                                context,
                                position,
                                _directoryMenuItems(file.name),
                              ),
                            )
                          : FileTile(
                              fileName: file.name,
                              syncMode: file.syncMode,
                              parentDir: _browser.currentDirectory,
                              onSyncModeChanged: _browser.changeSyncMode,
                              onSecondaryTap: (position) => showTileContextMenu(
                                context,
                                position,
                                _fileMenuItems(file),
                              ),
                            ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _toolbarTooltip(String message, Widget child) {
    return Tooltip(
      message: message,
      waitDuration: const Duration(milliseconds: 400),
      preferBelow: true,
      verticalOffset: 10,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: Colors.white70,
      ),
      textStyle: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: Color.fromARGB(197, 96, 125, 139),
      ),
      child: child,
    );
  }

  Widget _showTopToolbar(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final buttonText = _browser.isSearchMode
        ? l10n.managerSearch
        : l10n.managerGo;
    final fieldHint = _browser.isSearchMode
        ? l10n.managerHintSearchFile
        : l10n.managerHintDirectoryPath;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: Colors.white,
        boxShadow: [
          const BoxShadow(
            color: Colors.black38,
            blurRadius: 4,
            spreadRadius: 0,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: _toolbarTooltip(
              _browser.isSearchMode
                  ? l10n.managerToolModeSearch
                  : l10n.managerToolModeFolder,
              SizedBox(
                width: 28,
                height: 28,
                child: PageView(
                  scrollDirection: Axis.vertical,
                  onPageChanged: _browser.changeMode,
                  children: [
                    Image.asset(
                      'assets/images/manager/folder.png',
                      color: const Color.fromARGB(255, 178, 208, 228),
                      width: 28,
                      height: 28,
                    ),
                    Image.asset(
                      'assets/images/manager/search.png',
                      color: const Color.fromARGB(255, 178, 208, 228),
                      width: 28,
                      height: 28,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Flexible(
            flex: 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _browser.currentDirectory.isEmpty
                      ? '/'
                      : _browser.currentDirectory,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Color.fromARGB(200, 96, 125, 139),
                  ),
                ),
                Tooltip(
                  waitDuration: const Duration(milliseconds: 500),
                  verticalOffset: -10,
                  message: _browser.currentVersion.isEmpty
                      ? l10n.unknownVersion
                      : _browser.currentVersion,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    color: Colors.white70,
                  ),
                  textStyle: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Color.fromARGB(197, 147, 163, 170),
                    fontFamily: 'FiraCode-Regular',
                  ),
                  child: Text(
                    _browser.currentVersion.isEmpty
                        ? l10n.unknownVersion
                        : _browser.currentVersion,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10,
                      height: 1.0,
                      fontWeight: FontWeight.normal,
                      color: Color.fromARGB(197, 147, 163, 170),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 5,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 100),
                child: SizedBox(
                  height: 36,
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: TextField(
                      controller: directoryController,
                      onChanged: _rememberFieldText,
                      style: const TextStyle(
                        color: Color.fromARGB(197, 38, 40, 41),
                      ),
                      decoration: InputDecoration(
                        focusColor: Colors.blueGrey,
                        hintText: fieldHint,
                        hintStyle: const TextStyle(
                          color: Color.fromARGB(198, 112, 120, 124),
                        ),
                      ),
                      onSubmitted: (value) {
                        if (_browser.isSearchMode) {
                          _browser.search(value);
                          return;
                        }
                        _browser.goTo(value);
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
          _toolbarTooltip(
            _browser.isSearchMode ? l10n.managerToolSearch : l10n.managerToolGo,
            ElevatedButton(
              onPressed: () {
                if (_browser.isSearchMode) {
                  _browser.search(directoryController.text);
                  return;
                }
                _browser.goTo(directoryController.text);
              },
              child: AnimatedSwitcher(
                duration: Durations.short4,
                transitionBuilder: (child, animation) =>
                    FadeTransition(opacity: animation, child: child),
                child: Text(buttonText, key: ValueKey(buttonText)),
              ),
            ),
          ),
          _toolbarTooltip(
            l10n.managerToolRefresh,
            CircleLoadingButton(
              enableFaild: true,
              onPressed: _browser.reload,
              child: Image.asset(
                'assets/images/manager/refresh.png',
                width: 30,
                height: 30,
              ),
            ),
          ),
          _toolbarTooltip(
            l10n.managerToolUpload,
            SizedBox(
              width: 40,
              height: 40,
              child: CircleLoadingButton(
                enableFaild: true,
                onPressed: () async {
                  _showUpdateOptionDialog(context);
                  _browser.upload();
                },
                child: Image.asset(
                  'assets/images/manager/upload.png',
                  width: 30,
                  height: 30,
                ),
              ),
            ),
          ),
          _toolbarTooltip(
            l10n.managerToolUndo,
            PrecipiceIconButton(
              onPressed: _browser.undo,
              child: Image.asset(
                'assets/images/manager/undo.png',
                width: 30,
                height: 30,
              ),
            ),
          ),
          _toolbarTooltip(
            l10n.managerToolRedo,
            PrecipiceIconButton(
              onPressed: _browser.redo,
              child: Image.asset(
                'assets/images/manager/redo.png',
                width: 30,
                height: 30,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
