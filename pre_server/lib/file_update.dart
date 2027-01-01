import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:pre_server/protocol.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';

/// 把 [tasks] 应用到 [version] 的索引快照上：写 blob、改索引，不触碰实体文件。
///
/// `/api/finder` 的 `update`（直接上传到版本）与 `/api/buffer` 的 `publish`
/// （把缓冲区发布到版本）共用这一份实现：两条路径最终落到版本上的结果必须一致。
void applyFileTasks({
  required BlobStore blob,
  required IndexerDatabase indexer,
  required String version,
  required List<FileTask> tasks,
  void Function(int done, int total)? onProgress,
}) {
  for (var index = 0; index < tasks.length; index++) {
    final task = tasks[index];
    switch (task.type) {
      case FileTaskType.add:
      case FileTaskType.modify:
        final hash = blob.storeFile(task.appendData);
        indexer.addFile(version, task.path, hash);
      case FileTaskType.addByHash:
      case FileTaskType.modifyByHash:
        // 文件内容已经由 PUT /api/blobs/<hash> 原始流上传。这里只校验引用，
        // 不再把大块内容塞进 JSON 请求体。
        final hash = _hashOf(task);
        if (!blob.contains(hash)) {
          throw WireException.invalidArgument(
            'Blob has not been uploaded: $hash',
          );
        }
        indexer.addFile(version, task.path, hash);
      case FileTaskType.delete:
        // 目录在索引里不单独存条目，所以删目录要连它下面的整棵子树一起删。
        indexer.removeFile(version, task.path);
        indexer.removeFilesUnder(version, task.path);
      case FileTaskType.rename:
        _rename(indexer, version, task);
      case FileTaskType.changeSyncMode:
        final modeName = utf8.decode(task.appendData).trim();
        final mode = SyncMode.values.asNameMap()[modeName];
        if (mode == null) {
          throw WireException.invalidArgument('Invalid sync mode: $modeName');
        }
        // 路径已经在索引里就直接改那一行；还没有就先记一条按文件名匹配的规则，
        // 等它落库时自动套用（规则同样存在库里）。
        if (!indexer.setSyncMode(version, task.path, mode)) {
          indexer.setSyncRule(task.path.split('/').last, mode);
        }
    }
    onProgress?.call(index + 1, tasks.length);
  }
}

/// 把 [tasks] 应用到一个**新版本**：复制 [baseVersion] 的快照，应用任务，
/// 再追加版本节点并把新版本设为当前版本。
///
/// `/api/finder` 的 `update`（直接上传到版本）与 `/api/buffer` 的 `publish`
/// （把缓冲区发布到版本）共用这一条路径：两者都会生成一个新版本，
/// [baseVersion] 本身保持不变，版本树因此多一个节点。
///
/// 任务非法时（比如同步模式写了不认识的值）会删掉刚复制出来的索引行再抛出，
/// 不会在版本树里留下半个版本。
String applyTasksAsNewVersion({
  required IndexerDatabase indexer,
  required BlobStore blob,
  required String baseVersion,
  required List<FileTask> tasks,
  required String description,
  void Function(int done, int total)? onProgress,
}) {
  // ID 与显示名分离：ID 是随机生成、永不复用的稳定键；显示名可以重复
  // 生成后改名，不影响任何索引/引用。
  final version = indexer.newVersionId();
  final name = indexer.newVersionName(
    'update-${DateTime.now().toIso8601String()}',
  );
  final snapshot = indexer.snapshotVersionState();
  try {
    // 复制快照、应用任务、写版本节点、切换当前版本、持久化版本树全部在
    // 同一个 SQLite 事务里：任何一步失败（含进程崩溃）都不会留下半个版本，
    // 基准版本也不会被改动。
    return indexer.transaction(() {
      indexer.copyVersion(baseVersion, version);
      applyFileTasks(
        blob: blob,
        indexer: indexer,
        version: version,
        tasks: tasks,
        onProgress: onProgress,
      );
      _validateVersionReferences(indexer, blob, version);
      indexer.addVersion(
        version: version,
        name: name,
        description: description,
        parentVersion: baseVersion,
      );
      indexer.currentVersion = version;
      indexer.saveVersionData();
      return version;
    });
  } catch (_) {
    // 事务已回滚数据库；把内存缓存也恢复到发布前。
    indexer.restoreVersionState(snapshot);
    rethrow;
  }
}

final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');

/// `addByHash` / `modifyByHash` 的 appendData 是 64 位小写 SHA-256。
String _hashOf(FileTask task) {
  final String hash;
  try {
    hash = utf8.decode(task.appendData).trim();
  } on FormatException {
    throw WireException.invalidArgument(
      'Malformed blob hash for "${task.path}".',
    );
  }
  if (!_sha256Pattern.hasMatch(hash)) {
    throw WireException.invalidArgument(
      'Malformed blob hash for "${task.path}".',
    );
  }
  return hash;
}

/// 发布前校验新版本完整索引引用的每一个 blob 都存在。
///
/// 新建行的哈希在上传时已经校验过内容；这里补的是"完整索引"这一关：
/// 从基准版本继承来的行也要确认对应内容还在，避免发布出一个下载时才发现
/// 缺文件的不完整版本。
void _validateVersionReferences(
  IndexerDatabase indexer,
  BlobStore blob,
  String version,
) {
  for (final entry in indexer.listFiles(version).entries) {
    if (!blob.contains(entry.value)) {
      throw WireException(
        HttpStatus.internalServerError,
        WireError.blobMissing,
        'Blob ${entry.value} referenced by "${entry.key}" is missing.',
      );
    }
  }
}

/// 把 `WireKey.tasks` 的字节解析成任务列表。
///
/// 这段字节是客户端按 `FileTask` 的编码拼出来的，长度字段一旦对不上就会抛
/// `RangeError` 之类——那是客户端的问题，统一翻成 400，而不是 500。
List<FileTask> decodeTasks(List<int> bytes) {
  try {
    return tasksFromBytes(Uint8List.fromList(bytes));
  } catch (error) {
    throw WireException.invalidArgument(
      'Malformed "${WireKey.tasks}" payload: ${error.runtimeType}',
    );
  }
}

/// 重命名：读旧 blob 内容写入新路径，再删除旧索引。
///
/// 同步模式跟着文件走：旧路径上的显式模式会带到新路径，
/// 否则重命名一次就把用户设置好的同步策略弄丢了。
void _rename(IndexerDatabase indexer, String version, FileTask task) {
  final newPath = utf8.decode(task.appendData);
  final oldHash = indexer.getBlobHash(version, task.path);
  final oldMode = indexer.syncModeOf(version, task.path);
  if (oldHash != null) {
    // 内容寻址：同一份 blob 直接换路径引用，不需要重新读/写文件内容。
    indexer.addFile(version, newPath, oldHash, syncMode: oldMode);
  }
  indexer.removeFile(version, task.path);
}
