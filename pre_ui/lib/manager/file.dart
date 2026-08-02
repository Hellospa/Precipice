import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pre_ui/utils/server.dart';
import 'package:pre_ui/utils/drag_service.dart';
import 'package:pre_ui/utils/standrand_widgets.dart';
import 'package:share/share.dart';
import 'package:pre_ui/utils/undo_list.dart';

class FileTile extends StatelessWidget {
  final String fileName;
  final SyncMode syncMode;
  final String? parentDir;
  final Function(String, SyncMode)? onSyncModeChanged;

  const FileTile({
    super.key,
    required this.fileName,
    required this.syncMode,
    this.parentDir,
    this.onSyncModeChanged,
  });

  Widget _getSyncModeIcon(SyncMode syncMode, {double size = 10}) {
    Color backgroundColor = const Color.fromARGB(255, 218, 122, 115);
    switch (syncMode) {
      case SyncMode.optional:
        backgroundColor = const Color.fromARGB(255, 252, 208, 158);
        break;
      case SyncMode.ignore:
        backgroundColor = const Color.fromARGB(255, 166, 212, 214);
        break;
      default:
        break;
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: backgroundColor),
    );
  }

  Widget _getSyncModeText(SyncMode syncMode, {double fontSize = 10}) {
    Color textColor = PColors.roseRed;
    String modString = "Must";
    switch (syncMode) {
      case SyncMode.optional:
        textColor = PColors.lightOrange;
        modString = "Optional";
        break;
      case SyncMode.ignore:
        textColor = PColors.lightBlue;
        modString = "Ignore";
        break;
      default:
        break;
    }
    return Text(
      modString,
      style: TextStyle(
        fontSize: fontSize,
        color: textColor,
        fontFamily: "FiraCode-Regluar",
      ),
    );
  }

  Widget getSyncModeIcon(SyncMode syncMode) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [_getSyncModeIcon(syncMode), _getSyncModeText(syncMode)],
    );
  }

  Widget buildChangeSyncModeOption(SyncMode syncMode, BuildContext context) {
    String tipText = "Client must sync this file";
    switch (syncMode) {
      case SyncMode.optional:
        tipText = "Client won't sync this file automatically";
        break;
      case SyncMode.ignore:
        tipText = "Client won't sync this file";
        break;
      default:
        break;
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () {
          onSyncModeChanged!(fileName, syncMode);
          Navigator.of(context).pop();
        },
        child: Row(
          spacing: 4,
          children: [
            _getSyncModeIcon(syncMode, size: 15),
            Column(
              spacing: 2,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _getSyncModeText(syncMode, fontSize: 12),
                Text(
                  tipText,
                  style: TextStyle(fontSize: 10, color: Colors.grey),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget getFileTileIcon() {
    final extension = fileName.split('.').last.toLowerCase();
    Color backgroundColor = PColors.brezze;
    String imagePath = 'assets/images/manager/code-file.png';
    switch (extension) {
      case 'zip':
        if (parentDir != null) {
          backgroundColor = parentDir!.contains('shaderpacks')
              ? PColors.lavender
              : PColors.lightBlue;
          imagePath = parentDir!.contains('shaderpacks')
              ? 'assets/images/manager/shader-file.png'
              : 'assets/images/manager/zip-file.png';
        }
        break;
      case 'toml':
      case 'json':
        backgroundColor = PColors.lightGreen;
        imagePath = 'assets/images/manager/config-file.png';
        break;
      case 'jar':
        backgroundColor = PColors.lightOrange;
        imagePath = 'assets/images/manager/jar-file.png';
        break;
      default:
        break;
    }
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Image.asset(
          imagePath,
          color: Colors.white70,
          fit: BoxFit.fitHeight,
        ),
      ),
    );
  }

  void _showSyncModeChangeDialog(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.transparent,
      builder: (context) {
        return Dialog(
          backgroundColor: Colors.transparent,
          child: Container(
            width: 110,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black38,
                  blurRadius: 4,
                  spreadRadius: 0,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Column(
                spacing: 4,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  buildChangeSyncModeOption(SyncMode.must, context),
                  buildChangeSyncModeOption(SyncMode.optional, context),
                  buildChangeSyncModeOption(SyncMode.ignore, context),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          const BoxShadow(
            color: Colors.black38,
            blurRadius: 4,
            spreadRadius: 0,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          spacing: 10,
          children: [
            Flexible(
              flex: 3,
              child: Row(
                spacing: 10,
                children: [
                  getFileTileIcon(),
                  Text(
                    fileName,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              flex: 1,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () {
                    _showSyncModeChangeDialog(context);
                  },
                  child: getSyncModeIcon(syncMode),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DirectoryTile extends StatefulWidget {
  final String directoryName;
  final void Function()? onTap;

  const DirectoryTile({super.key, required this.directoryName, this.onTap});

  @override
  _DirectoryTileState createState() => _DirectoryTileState();
}

class _DirectoryTileState extends State<DirectoryTile> {
  bool hover = false;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          const BoxShadow(
            color: Colors.black38,
            blurRadius: 4,
            spreadRadius: 0,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: PColors.lightOrange,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Image.asset(
                'assets/images/manager/folder.png',
                color: Colors.white70,
                width: 28,
                height: 28,
              ),
            ),
            const SizedBox(width: 10),
            InkWell(
              onTap: widget.onTap,
              onHover: (value) {
                setState(() {
                  hover = value;
                });
              },
              child: Text(
                widget.directoryName,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: hover ? Colors.blueAccent : Colors.black,
                  decoration: TextDecoration.underline,
                  fontFamily: "FiraCode-Regluar",
                  decorationColor: hover
                      ? Colors.blueAccent
                      : Colors.transparent,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ElementData {
  String fileName;
  SyncMode syncMode;
  final bool isDirectory;

  ElementData({
    required this.fileName,
    required this.syncMode,
    required this.isDirectory,
  });
}

class FileManager extends StatefulWidget {
  const FileManager({super.key});

  @override
  _FileManagerState createState() => _FileManagerState();
}

class _FileManagerState extends State<FileManager> {
  String currentDirectory = 'base/';
  late SyncModeManager syncModeManager = SyncModeManager();
  List<ElementData> files = [];
  UndoList<FileTask> fileTasks = UndoList<FileTask>();

  TextEditingController directoryController = TextEditingController();

  ValueNotifier<DragState> dragging = DragService.instance.dragging;
  late final VoidCallback _draggingListener;

  @override
  void initState() {
    super.initState();

    requestFiles(currentDirectory);
    directoryController.text = currentDirectory;

    _draggingListener = () {
      if (dragging.value.data.isNotEmpty) {
        if (fileTasks.currentIndex < fileTasks.items.length - 1) {
          fileTasks.cover();
        }
        for (final data in dragging.value.data) {
          fileTasks.add(FileTask(data.$1, FileTaskType.add, data.$2));
          debugPrint('Added task: ${data.$1}');
          files.add(
            ElementData(
              fileName: data.$1,
              syncMode: SyncMode.must,
              isDirectory: false,
            ),
          );
          debugPrint('Added ElementData: ${files.last.fileName}');
        }
      }
      setState(() {});
    };
    dragging.addListener(_draggingListener);
  }

  @override
  void dispose() {
    dragging.removeListener(_draggingListener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          const BoxShadow(
            color: Colors.black38,
            blurRadius: 4,
            spreadRadius: 0,
            offset: Offset(0, 2),
          ),
        ],
        border: Border.all(color: Colors.white, width: 3),
        color: PColors.lightBlue,
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Column(
          spacing: 8,
          children: [
            _showTopToolbar(),
            DirectoryTile(
              directoryName: '..',
              onTap: () {
                if (currentDirectory == 'base/') {
                  return;
                }
                currentDirectory = currentDirectory.substring(
                  0,
                  currentDirectory.lastIndexOf('/') + 1,
                );
                requestFiles(currentDirectory);
                setState(() {
                  directoryController.text = currentDirectory;
                });
              },
            ),
            Expanded(
              child: ListView.builder(
                itemCount: files.length,
                itemBuilder: (context, index) {
                  final file = files[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: file.isDirectory
                        ? DirectoryTile(
                            directoryName: file.fileName,
                            onTap: () {
                              currentDirectory =
                                  '$currentDirectory${file.fileName}';
                              requestFiles(currentDirectory);
                              setState(() {
                                directoryController.text = currentDirectory;
                              });
                            },
                          )
                        : FileTile(
                            fileName: file.fileName,
                            syncMode: file.syncMode,
                            parentDir: currentDirectory,
                            onSyncModeChanged: _syncModeChanged,
                          ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _showTopToolbar() {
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
            child: Image.asset(
              'assets/images/manager/folder.png',
              color: const Color.fromARGB(255, 178, 208, 228),
              width: 28,
              height: 28,
            ),
          ),
          Text(
            currentDirectory,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Color.fromARGB(200, 96, 125, 139),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
            child: SizedBox(
              width: 500,
              height: 36,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: TextField(
                  controller: directoryController,
                  decoration: InputDecoration(
                    focusColor: Colors.blueGrey,
                    hintText: 'Enter directory path',
                  ),
                  onSubmitted: (value) {
                    if (!value.startsWith('base/')) return;
                    requestFiles(value);
                    currentDirectory = value;
                    setState(() {
                      directoryController.text = currentDirectory;
                    });
                  },
                ),
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              final newDirectory = directoryController.text;
              if (newDirectory.isNotEmpty && newDirectory.startsWith('base/')) {
                currentDirectory = newDirectory;
                requestFiles(currentDirectory);
                setState(() {});
              }
            },
            child: const Text('Go'),
          ),
          CircleLoadingButton(
            enableFaild: true,
            onPressed: () async {
              requestFiles(currentDirectory);
              setState(() {});
            },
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
              child: Image.asset(
                'assets/images/manager/upload.png',
                width: 30,
                height: 30,
              ),
              onPressed: () async {
                final tasks = optimizeTasks(fileTasks.getHistory());
                final response = await postData('api/finder', {
                  'command': "update",
                  'tasks': tasksToBytes(tasks),
                }, true);
                if (response == null) {
                  throw Exception('Network error');
                }
                if (response.statusCode == 200) {
                  fileTasks.clearFrom(0);
                }
                setState(() {});
              },
            ),
          ),
          PreicpreIconButton(
            child: Image.asset(
              'assets/images/manager/undo.png',
              width: 30,
              height: 30,
            ),
            onPressed: () {
              if (fileTasks.currentIndex == 0) {
                return;
              } else {
                fileTasks.undo();
                files.removeLast();
                setState(() {});
              }
            },
          ),
          PreicpreIconButton(
            child: Image.asset(
              'assets/images/manager/redo.png',
              width: 30,
              height: 30,
            ),
            onPressed: () {
              if (fileTasks.currentIndex == fileTasks.items.length - 1) {
                return;
              } else {
                fileTasks.redo();
                final redo = fileTasks.getNow()!;
                files.add(
                  ElementData(
                    fileName: redo.path,
                    syncMode: SyncMode.must,
                    isDirectory: false,
                  ),
                );
                setState(() {});
              }
            },
          ),
        ],
      ),
    );
  }

  void loadFiles(String responseString) {
    final listData = jsonDecode(responseString) as Map<String, dynamic>;
    final syncModeManagerJson = listData['syncMode'] as String?;
    if (syncModeManagerJson != null && syncModeManagerJson != 'undefined') {
      syncModeManager.fromJson(syncModeManagerJson);
    }
    files = (listData['elements'] as List<dynamic>)
        .map(
          (file) => ElementData(
            fileName: file['name'] as String,
            syncMode: syncModeManager.getSyncMode(file['name'] as String),
            isDirectory: file['isDirectory'] as bool,
          ),
        )
        .toList();
  }

  void requestFiles(String directory) async {
    final response = await postData('api/finder', {
      'path': directory,
      'command': 'list',
    }, true);
    if (response == null) {
      return;
    }
    if (response.statusCode == 200) {
      loadFiles(response.body);
    }
  }

  // Inner methods
  void _syncModeChanged(String fileName, SyncMode syncMode) {
    syncModeManager.addSpecification(fileName, syncMode);
    fileTasks.add(
      FileTask(
        fileName,
        FileTaskType.changeSyncMode,
        Uint8List.fromList([syncMode.index]),
      ),
    );
    fileTasks.cover();
    for (var file in files) {
      if (file.fileName == fileName) {
        file.syncMode = syncMode;
      }
    }
    setState(() {});
  }
}
