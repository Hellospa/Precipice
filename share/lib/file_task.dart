import 'dart:typed_data';
import 'dart:convert';
import 'byte_cast.dart';

class FileTask {
  FileTask(this.path, this.type, this.appendData);
  final String path;
  final FileTaskType type;
  final Uint8List appendData;

  Uint8List toBytes() {
    final pathBytes = utf8.encode(path);
    return Uint8List.fromList([
      type.index,
      ...encodeVarint(pathBytes.length), // 用变长整数存储长度
      ...pathBytes,
      ...encodeVarint(appendData.length),
      ...appendData,
    ]);
  }

  factory FileTask.fromBytes(Uint8List bytes) {
    var offset = 0;
    final type = FileTaskType.values[bytes[offset++]];
    var resultVarint = decodeVarint(bytes, offset);
    offset = resultVarint.$2;
    final path = utf8.decode(bytes.sublist(offset, offset + resultVarint.$1));
    offset += resultVarint.$1;
    resultVarint = decodeVarint(bytes, offset);
    offset = resultVarint.$2;
    final appendData = bytes.sublist(offset, offset + resultVarint.$1);
    return FileTask(path, type, appendData);
  }
}

enum FileTaskType {
  delete,

  /// append: targetName
  rename,

  /// append: content
  add,

  /// append: content
  modify,

  /// append: changedSyncMode
  changeSyncMode,
}

Uint8List tasksToBytes(List<FileTask> tasks) {
  final result = <int>[];
  for (var task in tasks) {
    final taskBytes = task.toBytes();
    result.addAll(encodeVarint(taskBytes.length));
    result.addAll(taskBytes);
  }
  return Uint8List.fromList(result);
}

List<FileTask> tasksFromBytes(Uint8List bytes) {
  final result = <FileTask>[];
  var offset = 0;
  while (offset < bytes.length) {
    final resultVarint = decodeVarint(bytes, offset);
    offset = resultVarint.$2;
    final taskBytes = bytes.sublist(offset, offset + resultVarint.$1);
    offset += resultVarint.$1;
    result.add(FileTask.fromBytes(taskBytes));
  }
  return result;
}

List<FileTask> optimizeTasks(List<FileTask> tasks) {
  final Map<String, FileTask> taskMap = {};

  for (final task in tasks) {
    final key = task.path;

    if (taskMap.containsKey(key)) {
      final existing = taskMap[key]!;

      if ((existing.type == FileTaskType.add &&
              task.type == FileTaskType.delete) ||
          (existing.type == FileTaskType.delete &&
              task.type == FileTaskType.add)) {
        taskMap.remove(key);
      } else {
        taskMap[key] = task;
      }
    } else {
      taskMap[key] = task;
    }
  }

  return taskMap.values.toList();
}
