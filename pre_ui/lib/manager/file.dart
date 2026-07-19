import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pre_ui/utils/server.dart';
import 'package:pre_ui/utils/pwidgets.dart';
import 'package:pre_ui/utils/drag_service.dart';
import 'package:pre_ui/utils/pcolor.dart';
import 'package:share/share.dart';

class UndoList<T> {
  List<T> items = [];
  int currentIndex = -1;

  UndoList();

  void add(T item) {
    if (currentIndex < items.length - 1) {
      items = items.sublist(0, currentIndex + 1);
    }
    items.add(item);
    currentIndex++;
  }

  void removeLast() {
    if (currentIndex > 0) {
      currentIndex--;
    }
  }

  void clearFrom(int index) {
    if (index < 0 || index > items.length) {
      throw RangeError('Index out of range');
    }
    if (index == items.length) {
      return;
    }
    items = items.sublist(0, index);
    currentIndex = index - 1;
  }

  void undo() {
    if (currentIndex >= 0) {
      currentIndex--;
    }
  }

  void redo() {
    if (currentIndex < items.length - 1) {
      currentIndex++;
    }
  }

  T? getNow() {
    if (currentIndex >= 0 && currentIndex < items.length) {
      return items[currentIndex];
    }
    return null;
  }
}

enum FileTaskType {
  delete,

  /// metadata: targetName
  rename,

  /// metadata: content
  add,

  /// metadata: content
  modify,
}

class FileTask {
  FileTask(this.path, this.type, this.metadata);
  final String path;
  final FileTaskType type;
  final Map<String, Uint8List> metadata;
}

class FileTile extends StatelessWidget {
  final String fileName;
  final SyncMode syncMode;
  final String? parentDir;
  final Function(SyncMode)? onSyncModeChanged;

  const FileTile({
    super.key,
    required this.fileName,
    required this.syncMode,
    this.parentDir,
    this.onSyncModeChanged,
  });

  Widget getSyncModeIcon(SyncMode syncMode) {
    Color backgroundColor = const Color.fromARGB(255, 218, 122, 115);
    Color textColor = PColors.roseRed;
    String modString = "Must";
    switch (syncMode) {
      case SyncMode.optional:
        backgroundColor = const Color.fromARGB(255, 252, 208, 158);
        textColor = PColors.lightOrange;
        modString = "Optional";
        break;
      case SyncMode.ignore:
        backgroundColor = const Color.fromARGB(255, 166, 212, 214);
        textColor = PColors.lightBlue;
        modString = "Ignore";
        break;
      default:
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: backgroundColor,
          ),
        ),
        Text(
          modString,
          style: TextStyle(
            fontSize: 10,
            color: textColor,
            fontFamily: "FiraCode-Regluar",
          ),
        ),
      ],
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
        padding: const EdgeInsets.all(8),
        child: Image.asset(
          imagePath,
          color: Colors.white70,
          fit: BoxFit.scaleDown,
        ),
      ),
    );
  }

  // void _showSyncModeChangeDialog(BuildContext context) {
  //   showDialog(
  //     context: context,
  //     builder: (context) {
  //       return Dialog(
  //         backgroundColor: Colors.transparent,
  //         child: Container(
  //           decoration: BoxDecoration(
  //             color: Colors.white,
  //             borderRadius: BorderRadius.circular(8),
  //             boxShadow: [BoxShadow(color: Colors.black38, blurRadius: 4, spreadRadius: 0, offset: Offset(0, 2))]
  //           ),
  //           child: Column(

  //           )
  //         )
  //       )
  //     }
  //   )
  // }

  // Widget _selectSyncMode(SyncMode syncMode) {
  //   Container(
  //     decoration: BoxDecoration(

  //   )
  // }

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
            getFileTileIcon(),
            const SizedBox(width: 10),
            Text(
              fileName,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            ),
            const SizedBox(width: 10),
            getSyncModeIcon(syncMode),
          ],
        ),
      ),
    );
  }
}

class DirectoryTile extends StatefulWidget {
  final String directoryName;
  final void Function()? onTap;

  DirectoryTile({super.key, required this.directoryName, this.onTap});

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
  final String fileName;
  final SyncMode syncMode;
  final bool isDirectory;

  ElementData({
    required this.fileName,
    required this.syncMode,
    required this.isDirectory,
  });
}

// class PathExpoler extends StatefulWidget {
//   final List<String> basePath;
//   final void Function(String)? onPathSubmit;
//   final int maxShownText;

//   PathExpoler({
//     super.key,
//     required this.basePath,
//     this.onPathSubmit,
//     this.maxShownText = 25,
//   });

//   @override
//   _PathExpolerState createState() => _PathExpolerState();
// }

// class _PathExpolerState extends State<PathExpoler> {
//   TextEditingController directoryController = TextEditingController();
//   List<String> currentPath = [];
//   bool isFoucs = false;

//   @override
//   void initState() {
//     super.initState();
//     currentPath = widget.basePath;
//     directoryController.text = currentPath.join('/');
//   }

//   @override
//   Widget build(BuildContext context) {

//   }

//   Widget _showNormalState() {
//     return Container(
//       width: widget.maxShownText * 10 + 10,
//       height: 40,
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(8),
//         boxShadow: [
//           const BoxShadow(
//             color: Colors.black38,
//             blurRadius: 4,
//             spreadRadius: 0,
//             offset: Offset(0, 2),
//           ),
//         ]
//       ),
//       child: Padding(
//         padding: const EdgeInsets.all(4),
//         child: Row()
//     )
//   }

//   List<Widget> _generateDirectoryList() {
//     List<Widget> directoryList= [];
//     if (directoryList.length > widget.maxShownText) {
//       directoryList.add(Text('...', style: TextStyle(color: Colors.grey, fontSize: 10)));
//     }
//     String
//   }
// }

class FileManager extends StatefulWidget {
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
          fileTasks.clearFrom(fileTasks.currentIndex + 1);
        }
        for (final data in dragging.value.data) {
          fileTasks.add(
            FileTask(data.$1, FileTaskType.add, {'content': data.$2}),
          );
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
        color: const Color.fromARGB(255, 180, 205, 218),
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
              color: Color.fromARGB(200, 96, 125, 139),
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
          RefreshButton(
            onPressed: () async {
              requestFiles(currentDirectory);
              setState(() {});
            },
          ),
          SizedBox(
            width: 40,
            height: 40,
            child: CicleLoadingButton(
              enableFaild: true,
              child: Image.asset(
                'assets/images/manager/upload.png',
                width: 30,
                height: 30,
              ),
              onPressed: () async {
                final response = await postData('api/finder', {
                  'command': "update",
                  'tasks': fileTasks.items.map((task) {
                    return {
                      'path': task.path,
                      'type': task.type.index,
                      'metadata': task.metadata,
                    };
                  }).toList(),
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
    debugPrint('statusCode: ${response.statusCode}');
    if (response.statusCode == 200) {
      loadFiles(response.body);
    }
  }
}
