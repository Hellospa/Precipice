import 'package:flutter/material.dart';
import 'package:pre_ui/core/controllers/file_browser_controller.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/manager/file.dart';
import 'package:pre_ui/utils/standrand_widgets.dart';

class FileManager extends StatefulWidget {
  const FileManager({super.key, required this.controller});

  /// 由 Manager 持有，方便版本切换时驱动文件列表刷新。
  final FileBrowserController controller;

  @override
  _FileManagerState createState() => _FileManagerState();
}

class _FileManagerState extends State<FileManager> {
  final TextEditingController directoryController = TextEditingController();

  FileBrowserController get _browser => widget.controller;

  @override
  void initState() {
    super.initState();
    directoryController.text = _browser.currentDirectory;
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
    if (directoryController.text != _browser.currentDirectory) {
      directoryController.text = _browser.currentDirectory;
    }
    setState(() {});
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
            DirectoryTile(directoryName: '..', onTap: _browser.goUp),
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
                              directoryName: file.fileName,
                              onTap: () {
                                _browser.openDirectory(file.fileName);
                              },
                            )
                          : FileTile(
                              fileName: file.fileName,
                              syncMode: file.syncMode,
                              parentDir: _browser.currentDirectory,
                              onSyncModeChanged: _browser.changeSyncMode,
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
            child: SizedBox(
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
                Text(
                  _browser.currentVersion.isEmpty
                      ? 'unknown version'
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
          CircleLoadingButton(
            enableFaild: true,
            onPressed: _browser.reload,
            child: Image.asset(
              'assets/images/manager/refresh.png',
              width: 30,
              height: 30,
            ),
          ),
          SizedBox(
            width: 40,
            height: 40,
            child: CircleLoadingButton(
              enableFaild: true,
              onPressed: _browser.upload,
              child: Image.asset(
                'assets/images/manager/upload.png',
                width: 30,
                height: 30,
              ),
            ),
          ),
          PreicpreIconButton(
            onPressed: _browser.undo,
            child: Image.asset(
              'assets/images/manager/undo.png',
              width: 30,
              height: 30,
            ),
          ),
          PreicpreIconButton(
            onPressed: _browser.redo,
            child: Image.asset(
              'assets/images/manager/redo.png',
              width: 30,
              height: 30,
            ),
          ),
        ],
      ),
    );
  }
}
