import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pre_ui/core/controllers/buffer_controller.dart';
import 'package:pre_ui/core/controllers/file_browser_controller.dart';
import 'package:pre_ui/core/models/element_data.dart';
import 'package:pre_ui/core/utils/virtual_path.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/manager/buffer_dialog.dart';
import 'package:pre_ui/manager/file.dart';
import 'package:pre_ui/manager/tile_context_menu.dart';
import 'package:pre_ui/manager/update_option_dialog.dart';
import 'package:pre_ui/utils/message_service.dart';
import 'package:pre_ui/utils/standrand_widgets.dart';
import 'package:share/share.dart';

class FileManager extends StatefulWidget {
  const FileManager({
    super.key,
    required this.controller,
    required this.bufferController,
    this.onVersionCreated,
    this.onEditFile,
    this.versionLabel,
  });

  /// 由 Manager 持有，方便版本切换时驱动文件列表刷新。
  final FileBrowserController controller;

  /// 上传缓冲区状态（当前版本还没发布到版本的改动）。
  final BufferController bufferController;

  /// 上传/发布产生了新版本时回调：由 Manager 刷新版本树并选中新版本。
  final Future<void> Function(String version)? onVersionCreated;

  /// 右键「编辑」文件时回调（版本内完整路径）：由 Manager 打开文本编辑视图。
  final ValueChanged<String>? onEditFile;

  /// 把版本 ID 映射成显示名；只影响界面文案，请求里仍传 ID。
  final String Function(String version)? versionLabel;

  @override
  _FileManagerState createState() => _FileManagerState();
}

class _FileManagerState extends State<FileManager> {
  final TextEditingController directoryController = TextEditingController();
  final FocusNode _fieldFocusNode = FocusNode();

  /// 目录模式 / 搜索模式各自的输入内容，互不覆盖。
  String _directoryText = '';
  String _searchText = '';

  /// 上一次看到的浏览器状态，用来识别「
  /// 目录变了」和「模式变了」。
  String? _lastDirectory;
  bool _lastSearchMode = false;

  FileBrowserController get _browser => widget.controller;
  BufferController get _buffer => widget.bufferController;

  String get _currentVersionLabel {
    final version = _browser.currentVersion;
    if (version.isEmpty) {
      return '';
    }
    return widget.versionLabel?.call(version) ?? version;
  }

  @override
  void initState() {
    super.initState();
    _lastDirectory = _browser.currentDirectory;
    _lastSearchMode = _browser.isSearchMode;
    _directoryText = _browser.currentDirectory;
    directoryController.text = _directoryText;
    _fieldFocusNode.addListener(_onFieldFocusChanged);
    _browser.addListener(_onBrowserChanged);
  }

  @override
  void dispose() {
    _browser.removeListener(_onBrowserChanged);
    _fieldFocusNode.removeListener(_onFieldFocusChanged);
    _fieldFocusNode.dispose();
    directoryController.dispose();
    super.dispose();
  }

  /// 焦点变化只影响输入框外壳的描边，重建一次让整块 RRect 一起亮。
  void _onFieldFocusChanged() {
    if (mounted) {
      setState(() {});
    }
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

  /// 文件 tile 的菜单：切换同步模式 + 编辑 + 复制路径 + 删除。
  List<TileMenuItem> _fileMenuItems(ElementData file) {
    final l10n = AppLocalizations.of(context);
    // 搜索结果可能来自别的目录：优先用服务端给的完整路径，别拿当前目录硬拼。
    final path = file.path ?? joinPath(_browser.currentDirectory, file.name);
    return [
      TileMenuItem.header(l10n.tileMenuSyncMode),
      for (final mode in SyncMode.values)
        TileMenuItem.action(
          syncModeLabel(l10n, mode),
          leading: _syncModeDot(mode),
          trailing: file.syncMode == mode ? _checkMark : null,
          onSelected: () => _browser.changeSyncModeAt(path, mode),
        ),
      const TileMenuItem.divider(),
      TileMenuItem.header(l10n.tileMenuActions),
      if (widget.onEditFile != null)
        TileMenuItem.action(
          l10n.tileMenuEdit,
          leading: _menuIcon(Icons.edit_note_rounded),
          onSelected: () => widget.onEditFile!(path),
        ),
      TileMenuItem.action(
        l10n.tileMenuCopyPath,
        leading: _menuIcon(Icons.copy_rounded),
        onSelected: () => _copyPath(path),
      ),
      _deleteMenuItem(file.name, isDirectory: false, path: path),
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
        _deleteMenuItem(name, isDirectory: true, path: path),
      ],
    ];
  }

  TileMenuItem _deleteMenuItem(
    String name, {
    required bool isDirectory,
    required String path,
  }) {
    return TileMenuItem.action(
      AppLocalizations.of(context).tileMenuDelete,
      leading: _menuIcon(Icons.delete_outline_rounded, color: PColors.roseRed),
      onSelected: () =>
          _confirmDelete(name, isDirectory: isDirectory, path: path),
    );
  }

  /// 删除是不可逆的界面操作，先确认再入队。
  ///
  /// 入队后只是本地列表变化，点「上传」才会提交到服务端，所以文案里要说清楚。
  Future<void> _confirmDelete(
    String name, {
    required bool isDirectory,
    required String path,
  }) async {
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
    _browser.deleteEntryAt(path);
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

  /// 打开缓冲区面板；发布成功会生成新版本，要切过去并刷新版本树。
  Future<void> _showBufferDialog() async {
    final newVersion = await showBufferDialog(
      context,
      buffer: _buffer,
      version: _browser.currentVersion,
      versionName: _currentVersionLabel,
    );
    await _applyCreatedVersion(newVersion);
  }

  /// 打开上传选项框；“上传至版本”成功后同样会生成新版本。
  Future<void> _showUpdateDialog() async {
    final newVersion = await showUpdateOptionDialog(
      context,
      controller: _browser,
      bufferController: _buffer,
    );
    await _applyCreatedVersion(newVersion);
  }

  /// 切到服务端刚生成的版本，并让 Manager 刷新版本树。
  ///
  /// 上传/发布接口返回的版本名就是新版本的唯一来源；本方法只负责把它落到
  /// 文件浏览器与本地缓存，再通知上层。
  Future<void> _applyCreatedVersion(String? version) async {
    if (version == null || version.isEmpty || !mounted) {
      return;
    }
    await _browser.setVersion(version);
    if (!mounted) {
      return;
    }
    await widget.onVersionCreated?.call(version);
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final showingSearchResults =
        _browser.isSearchMode && _browser.searchQuery.isNotEmpty;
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
                child: showingSearchResults && _browser.uiFiles.isEmpty
                    ? Center(
                        child: _browser.isSearching
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                l10n.managerSearchEmpty,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF52666F),
                                ),
                              ),
                      )
                    : ListView.builder(
                        // 搜索结果多一行「来自 …」的来源路径，tile 从 40 增高到
                        // 48，加上下各 4 的间距后是 56。
                        itemExtent: showingSearchResults ? 56 : 48,
                        itemCount: _browser.uiFiles.length,
                        itemBuilder: (context, index) {
                          final file = _browser.uiFiles[index];
                          final path =
                              file.path ??
                              joinPath(_browser.currentDirectory, file.name);
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: file.isDirectory
                                ? DirectoryTile(
                                    directoryName: file.name,
                                    onTap: () {
                                      _browser.openDirectory(file.name);
                                    },
                                    onSecondaryTap: (position) =>
                                        showTileContextMenu(
                                          context,
                                          position,
                                          _directoryMenuItems(file.name),
                                        ),
                                  )
                                : FileTile(
                                    fileName: file.name,
                                    syncMode: file.syncMode,
                                    parentDir: parentPath(path),
                                    sourcePath: showingSearchResults
                                        ? path
                                        : null,
                                    onSyncModeChanged: (_, mode) =>
                                        _browser.changeSyncModeAt(path, mode),
                                    onSecondaryTap: (position) =>
                                        showTileContextMenu(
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
    return PrecipiceTooltip(message: message, child: child);
  }

  /// 输入框外壳：圆角填充 + 聚焦描边 + （搜索模式下）左侧范围标签和分割线。
  ///
  /// 填充和描边画在外层 RRect 上，里面的 [TextField] 永远无边框、无下划线。
  /// 以后再加别的标签，只要往标签行里放、输入区域保持透明即可；聚焦时描边
  /// 包住标签、分割线和输入整块，不会只亮输入那一段。
  Widget _buildFieldSurface(AppLocalizations l10n, String hintText) {
    final searchMode = _browser.isSearchMode;
    final focused = _fieldFocusNode.hasFocus;
    const radius = BorderRadius.all(Radius.circular(6));
    const focusColor = Color(0xFF6E98AD);

    return AnimatedContainer(
      key: const ValueKey('manager-search-field'),
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      height: 36,
      decoration: BoxDecoration(
        color: PColors.primaryColor.withValues(alpha: 0.3),
        borderRadius: radius,
        border: Border.all(
          color: focused ? focusColor : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          if (searchMode) ...[
            // 标签和输入属于同一个输入框：点标签时不要让 TextField 失去焦点。
            TextFieldTapRegion(
              child: Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    for (final scope in FileSearchScope.values)
                      _SearchScopeTag(
                        key: ValueKey('manager-search-scope-${scope.name}'),
                        scope: scope,
                        label: _searchScopeLabel(l10n, scope),
                        tooltip: _searchScopeTooltip(l10n, scope),
                        selected: _browser.searchScope == scope,
                        onTap: () => _browser.search(
                          directoryController.text,
                          scope: scope,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Container(
              width: 1,
              height: 18,
              margin: const EdgeInsets.only(left: 8, right: 10),
              color: const Color(0xFFC3D3DB),
            ),
          ],
          Expanded(
            child: TextField(
              controller: directoryController,
              focusNode: _fieldFocusNode,
              onChanged: _rememberFieldText,
              cursorColor: PColors.darkTextColor,
              style: const TextStyle(
                fontSize: 14,
                color: PColors.darkTextColor,
              ),
              decoration: InputDecoration(
                hintText: hintText,
                hintStyle: const TextStyle(
                  fontSize: 14,
                  color: Color(0xFF52666F),
                ),
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                // 外层描边占 1.5，14px 文字行高 21，上下各 6 正好撑满 36。
                // 搜索模式的左侧留白由标签和分割线占位，文字不再额外缩进。
                contentPadding: EdgeInsets.fromLTRB(
                  searchMode ? 0 : 12,
                  6,
                  12,
                  6,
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
        ],
      ),
    );
  }

  Widget _showTopToolbar(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final buttonText = _browser.isSearchMode
        ? l10n.managerSearch
        : l10n.managerGo;
    final fieldHint = _browser.isSearchMode
        ? switch (_browser.searchScope) {
            FileSearchScope.global => l10n.managerHintSearchGlobal,
            FileSearchScope.current => l10n.managerHintSearchFile,
            FileSearchScope.subtree => l10n.managerHintSearchSubtree,
          }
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
                      : _currentVersionLabel,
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
                        : _currentVersionLabel,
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
                child: _buildFieldSurface(l10n, fieldHint),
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
                color: PColors.primaryColor,
              ),
            ),
          ),
          _toolbarTooltip(
            l10n.managerToolUpload,
            PrecipiceIconButton(
              onPressed: _showUpdateDialog,
              child: Image.asset(
                'assets/images/manager/upload.png',
                width: 30,
                height: 30,
                color: PColors.primaryColor,
              ),
            ),
          ),
          _toolbarTooltip(
            l10n.bufferTitle,
            ListenableBuilder(
              listenable: _buffer,
              builder: (context, _) {
                return Badge.count(
                  count: _buffer.pending,
                  isLabelVisible: _buffer.hasPending,
                  child: PrecipiceIconButton(
                    onPressed: _showBufferDialog,
                    child: Icon(
                      Icons.inbox_rounded,
                      size: 24,
                      color: PColors.primaryColor,
                    ),
                  ),
                );
              },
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
                color: PColors.primaryColor,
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
                color: PColors.primaryColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _searchScopeLabel(AppLocalizations l10n, FileSearchScope scope) {
  return switch (scope) {
    FileSearchScope.global => l10n.managerSearchScopeGlobal,
    FileSearchScope.current => l10n.managerSearchScopeCurrent,
    FileSearchScope.subtree => l10n.managerSearchScopeSubtree,
  };
}

String _searchScopeTooltip(AppLocalizations l10n, FileSearchScope scope) {
  return switch (scope) {
    FileSearchScope.global => l10n.managerSearchScopeGlobalTip,
    FileSearchScope.current => l10n.managerSearchScopeCurrentTip,
    FileSearchScope.subtree => l10n.managerSearchScopeSubtreeTip,
  };
}

/// 三个范围标签共用同一套低饱和度的蓝灰配色，不再按范围分色。
typedef _ScopeTagPalette = ({Color foreground, Color background, Color border});

const _ScopeTagPalette _scopeTagSelectedPalette = (
  foreground: Color(0xFF2F4B59),
  background: Color(0xFFD5E3E9),
  border: Color(0xFFA5BECB),
);

/// GitHub label 风格的圆角胶囊标签：选中是统一的蓝灰浅底，未选中只有描边。
class _SearchScopeTag extends StatefulWidget {
  const _SearchScopeTag({
    super.key,
    required this.scope,
    required this.label,
    required this.tooltip,
    required this.selected,
    required this.onTap,
  });

  final FileSearchScope scope;
  final String label;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SearchScopeTag> createState() => _SearchScopeTagState();
}

class _SearchScopeTagState extends State<_SearchScopeTag> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final background = selected
        ? _scopeTagSelectedPalette.background
        : _hovered
        ? Colors.white.withValues(alpha: 0.65)
        : Colors.transparent;
    final borderColor = selected
        ? _scopeTagSelectedPalette.border
        : _hovered
        ? const Color(0xFF9CB7C4)
        : const Color(0xFFBCCDD6);
    final foreground = selected
        ? _scopeTagSelectedPalette.foreground
        : _hovered
        ? const Color(0xFF3E5663)
        : const Color(0xFF52666F);

    return PrecipiceTooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        selected: selected,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              curve: Curves.easeOut,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(100),
                border: Border.all(color: borderColor),
              ),
              child: Text(
                widget.label,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.2,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: foreground,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
