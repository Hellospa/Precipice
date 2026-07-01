import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:http/http.dart' as http;
import 'package:pre_ui/server.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pre_ui/manager/buttons.dart';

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
    if (index < 0 || index >= items.length) {
      throw RangeError('Index out of range');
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

enum FileTaskType { delete, rename, add, modify }

class FileTask {
  FileTask(this.path, this.type, this.targetName, this.metadata);
  final String path;
  final FileTaskType type;
  final String? targetName;
  final Map<String, String> metadata;
}

enum SyncMode { must, optional, ignore }

class Specification {
  final String name;
  final SyncMode syncMode;

  Specification(this.name, this.syncMode);
}

class SyncModeManager {
  SyncMode defaultMode = SyncMode.must;
  List<Specification> specifications = [];

  SyncModeManager();

  void fromJson(String json) {
    final Map<String, dynamic> jsonMap = jsonDecode(json);
    defaultMode = SyncMode.values[jsonMap['defaultMode'] as int];
    specifications = (jsonMap['specifications'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(
          (spec) => Specification(
            spec['name'] as String,
            SyncMode.values[spec['syncMode'] as int],
          ),
        )
        .toList();
  }

  Map<String, dynamic> toJson() {
    return {
      'defaultMode': defaultMode.index,
      'specifications': specifications.map((spec) {
        return {'name': spec.name, 'syncMode': spec.syncMode.index};
      }).toList(),
    };
  }

  void addSpecification(String name, SyncMode syncMode) {
    specifications.add(Specification(name, syncMode));
  }

  void removeSpecification(String name) {
    specifications.removeWhere((spec) => spec.name == name);
  }

  void setDefaultMode(SyncMode mode) {
    defaultMode = mode;
  }

  SyncMode getSyncMode(String fileName) {
    for (final spec in specifications) {
      if (fileName.contains(spec.name)) {
        return spec.syncMode;
      }
    }
    return defaultMode;
  }
}

class FileTile extends StatelessWidget {
  final String fileName;
  final SyncMode syncMode;
  final String? parentDir;

  const FileTile({
    super.key,
    required this.fileName,
    required this.syncMode,
    this.parentDir,
  });

  Widget getSyncModeIcon() {
    Color backgroundColor = const Color.fromARGB(55, 255, 52, 52);
    Color borderColor = Colors.red;
    String modString = "Must";
    switch (syncMode) {
      case SyncMode.optional:
        backgroundColor = const Color.fromARGB(55, 255, 152, 52);
        borderColor = Colors.amber;
        modString = "Optional";
        break;
      case SyncMode.ignore:
        backgroundColor = const Color.fromARGB(55, 255, 52, 52);
        borderColor = Colors.red;
        modString = "Ignore";
        break;
      default:
    }
    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Text(
          modString,
          style: TextStyle(color: borderColor.withAlpha(204), fontSize: 10),
        ),
      ),
    );
  }

  Widget getFileTileIcon() {
    final extension = fileName.split('.').last.toLowerCase();
    Color backgroundColor = Colors.grey;
    String svgPicturePath = 'assets/images/manager/file.svg';
    switch (extension) {
      case 'zip':
        if (parentDir != null) {
          backgroundColor = parentDir!.contains('shaderpacks')
              ? Colors.brown
              : Colors.blue;
          svgPicturePath = parentDir!.contains('shaderpacks')
              ? 'assets/images/manager/shader-file.svg'
              : 'assets/images/manager/zip-file.svg';
        }
        break;
      case 'toml':
      case 'json':
        backgroundColor = Colors.green;
        svgPicturePath = 'assets/images/manager/config-file.svg';
        break;
      case 'jar':
        backgroundColor = Colors.deepOrange;
        svgPicturePath = 'assets/images/manager/jar-file.svg';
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
        child: SvgPicture.asset(
          svgPicturePath,
          colorFilter: ColorFilter.mode(Colors.white70, BlendMode.srcOver),
          // width: 30,
          // height: 30,
        ),
      ),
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
          children: [
            getFileTileIcon(),
            const SizedBox(width: 10),
            Text(
              fileName,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            ),
            const SizedBox(width: 10),
            getSyncModeIcon(),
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
                color: Colors.amber,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(Icons.folder, color: Colors.white70),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: InkWell(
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
                    // decorationColor: hover
                    //     ? Colors.blueAccent
                    //     : Colors.transparent,
                  ),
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
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token') ?? 'Unknown';
    final response = await http.post(
      Uri.parse('$serverUrl/api/finder'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({'path': directory, 'command': 'list'}),
    );
    if (response.statusCode == 200) {
      loadFiles(response.body);
    } else {
      print('Error: ${response.statusCode}');
    }
  }

  @override
  void initState() {
    super.initState();
    requestFiles(currentDirectory);
    directoryController.text = currentDirectory;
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
        color: const Color.fromARGB(255, 145, 189, 211),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Column(
          spacing: 8,
          children: [
            Container(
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
                    child: SvgPicture.asset(
                      'assets/images/manager/directory.svg',
                      colorFilter: ColorFilter.mode(
                        Color.fromARGB(200, 96, 125, 139),
                        BlendMode.srcIn,
                      ),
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 4,
                    ),
                    child: SizedBox(
                      width: 500,
                      height: 40,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: TextField(
                          controller: directoryController,
                          decoration: InputDecoration(
                            focusColor: Colors.blueGrey,
                            hintText: 'Enter directory path',
                          ),
                        ),
                      ),
                    ),
                  ),
                  ElevatedButton(
                    onPressed: () async {
                      final newDirectory = directoryController.text;
                      if (newDirectory.isNotEmpty &&
                          newDirectory.contains('base/')) {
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
                  ElevatedButton(
                    child: SvgPicture.asset(
                      'assets/images/manager/arrow-up.svg',
                    ),
                    onPressed: () async {
                      final prefs = await SharedPreferences.getInstance();
                      final token = prefs.getString('token') ?? 'Unknown';
                      final response = await http.post(
                        Uri.parse("$serverUrl/api/finder"),
                        headers: {
                          'Content-Type': 'application/json',
                          'Authorization': 'Bearer $token',
                        },
                        body: jsonEncode({
                          'command': "update",
                          'tasks': fileTasks.items.map((task) {
                            return {
                              'path': task.path,
                              'type': task.type.index,
                              'targetName': task.targetName,
                              'metadata': task.metadata,
                            };
                          }).toList(),
                        }),
                      );
                      setState(() {});
                    },
                  ),
                ],
              ),
            ),
            DirectoryTile(
              directoryName: '..',
              onTap: () {
                if (currentDirectory == 'base/') {
                  return;
                }
                currentDirectory = currentDirectory.substring(
                  0,
                  currentDirectory.lastIndexOf('/'),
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
                              currentDirectory +=
                                  '$currentDirectory/${file.fileName}';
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
}
