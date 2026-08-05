import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pre_ui/manager/file.dart';
import 'package:pre_ui/utils/drag_service.dart';
import 'package:pre_ui/utils/server.dart';
import 'package:pre_ui/utils/standrand_widgets.dart';
import 'package:pre_ui/utils/undo_list.dart';
import 'package:share/share.dart';

class FileManager extends StatefulWidget {
  const FileManager({super.key});

  @override
  _FileManagerState createState() => _FileManagerState();
}

class _FileManagerState extends State<FileManager> {
  /// 当前浏览的虚拟路径，'' 为版本根目录（对应服务器 finder 的 list）。
  String currentDirectory = '';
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
          final path = joinPath(currentDirectory, data.$1);
          fileTasks.add(FileTask(path, FileTaskType.add, data.$2));
          debugPrint('Added task: $path');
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
                if (currentDirectory.isEmpty) {
                  return;
                }
                currentDirectory = parentPath(currentDirectory);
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
                              currentDirectory = joinPath(
                                currentDirectory,
                                file.fileName,
                              );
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
            currentDirectory.isEmpty ? '/' : currentDirectory,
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
                    currentDirectory = normalizePath(value);
                    requestFiles(currentDirectory);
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
              currentDirectory = normalizePath(directoryController.text);
              requestFiles(currentDirectory);
              setState(() {});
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
              if (fileTasks.currentIndex <= 0) {
                return;
              }
              fileTasks.undo();
              if (files.isNotEmpty) {
                files.removeLast();
              }
              setState(() {});
            },
          ),
          PreicpreIconButton(
            child: Image.asset(
              'assets/images/manager/redo.png',
              width: 30,
              height: 30,
            ),
            onPressed: () {
              if (fileTasks.currentIndex >= fileTasks.items.length - 1) {
                return;
              }
              fileTasks.redo();
              final redo = fileTasks.getNow()!;
              files.add(
                ElementData(
                  fileName: baseName(redo.path),
                  syncMode: SyncMode.must,
                  isDirectory: false,
                ),
              );
              setState(() {});
            },
          ),
        ],
      ),
    );
  }

  void loadFiles(String responseString) {
    final listData = jsonDecode(responseString) as Map<String, dynamic>;
    files = (listData['elements'] as List<dynamic>).map((file) {
      final json = file as Map<String, dynamic>;
      return ElementData(
        fileName: json['name'] as String,
        syncMode: SyncMode.values.byName(json['syncMode'] as String),
        isDirectory: json['isDirectory'] as bool,
      );
    }).toList();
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

  void _syncModeChanged(String fileName, SyncMode syncMode) {
    fileTasks.add(
      FileTask(
        joinPath(currentDirectory, fileName),
        FileTaskType.changeSyncMode,
        Uint8List.fromList(utf8.encode(syncMode.name)),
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

/// 把虚拟路径规范化为不带首尾斜杠的相对路径（'' 为根）。
String normalizePath(String path) {
  var normalized = path.replaceAll(r'\', '/').trim();
  while (normalized.startsWith('/')) {
    normalized = normalized.substring(1);
  }
  while (normalized.endsWith('/') && normalized.isNotEmpty) {
    normalized = normalized.substring(0, normalized.length - 1);
  }
  return normalized;
}

/// 拼接虚拟路径，自动规范化。
String joinPath(String parent, String name) {
  final base = normalizePath(parent);
  final child = normalizePath(name);
  return base.isEmpty ? child : '$base/$child';
}

/// 返回父目录，根目录返回 ''。
String parentPath(String path) {
  final normalized = normalizePath(path);
  if (normalized.isEmpty) {
    return '';
  }
  final index = normalized.lastIndexOf('/');
  return index < 0 ? '' : normalized.substring(0, index);
}

/// 返回路径最后一段（文件名/文件夹名）。
String baseName(String path) {
  final normalized = normalizePath(path);
  if (normalized.isEmpty) {
    return normalized;
  }
  return normalized.substring(normalized.lastIndexOf('/') + 1);
}
