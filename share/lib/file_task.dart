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

  /// append: 64 位小写 SHA-256（UTF-8）。内容已经通过
  /// `PUT /api/blobs/<hash>` 上传，这里只引用 blob，不再携带文件内容。
  addByHash,

  /// append: 64 位小写 SHA-256（UTF-8）。语义与 [modify] 相同，只是按哈希引用。
  modifyByHash,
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

/// 上传前的任务归并。
///
/// 一条路径在一次上传里只关心两件互不影响的事：**最终内容**是什么、
/// **最终同步模式**是什么。中间的过渡状态没有意义，所以按这两个维度分别只
/// 保留最后一次操作：
///
/// - 内容类：`add` / `modify` / `delete` / `rename`，后一次覆盖前一次；
/// - 同步模式类：`changeSyncMode`，后一次覆盖前一次。
///
/// 两类分开归并，才不会把「改同步模式」和「换文件内容」这两件正交的事误合并：
/// 例如先给 `a.jar` 改同步模式、再拖入同名新文件，两条任务都应该保留。
///
/// 结果顺序按各自最后一次出现的下标排列，避免跨路径的依赖（例如 rename 之后
/// 又操作新路径）被重排。
List<FileTask> optimizeTasks(List<FileTask> tasks) {
  // key: (路径, 是否同步模式类)；value: 最后一次出现的下标。
  final lastIndexByKey = <(String, bool), int>{};
  for (var index = 0; index < tasks.length; index++) {
    final task = tasks[index];
    // 内容类操作：所有非同步模式任务都改变文件内容/存在性。addByHash /
    // modifyByHash 只是换了一种内容引用方式，归并规则必须和 add / modify 一致。
    final key = (task.path, task.type == FileTaskType.changeSyncMode);
    lastIndexByKey[key] = index;
  }

  final keptIndexes = lastIndexByKey.values.toList()..sort();
  return [for (final index in keptIndexes) tasks[index]];
}
