import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:pre_server/server_context.dart';
import 'package:pre_server/server_logger.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';

/// 同步进度：当前阶段、已完成数量、总数（总数未知时为 0）。
typedef SyncProgressCallback = void Function(String phase, int done, int total);

/// 把 Minecraft 目录中 coveredDirs 覆盖的文件同步进 blob 存储，
/// 并为 [version] 建立或更新快照索引。
///
/// [config] 缺省时从 resources/config.toml 读取；
/// 并行度取 [maxThreads] 或配置里的 copyThreadCount，缺省 4。
///
/// [skipIfUnchanged] 为 true（默认）时，会先和最近一次已有快照比较；
/// 如果文件集合和内容哈希完全一致，则不会创建/更新新版本索引，
/// 也不会追加版本记录，直接返回 false。
///
/// 返回 true 表示创建/更新了 [version]，false 表示内容未变化已跳过。
Future<bool> copyFrom({
  required BlobStore store,
  required IndexerDatabase indexer,
  String? version,
  String? name,
  Map<String, dynamic>? config,
  int? maxThreads,
  bool skipIfUnchanged = true,
  SyncProgressCallback? onProgress,
}) async {
  final cfg = config ?? await loadConfig();
  final minecraftDir = cfg[WireConfig.minecraftDir] as String;
  final coveredDirs = (cfg[WireConfig.coveredDirs] as List).cast<String>();
  final threads = maxThreads ?? cfg[WireConfig.copyThreadCount] as int? ?? 4;

  if (!Directory(minecraftDir).existsSync()) {
    serverLogger.insideLog(
      'Minecraft directory "$minecraftDir" not found',
      stackTrace: StackTrace.current,
    );
    return false;
  }

  final files = <(File, String)>[];
  onProgress?.call('scan', 0, 0);
  await walkCoveredFiles(minecraftDir, coveredDirs, (file, relPath) async {
    files.add((file, relPath));
  });

  final snapshot = <String, String>{};
  var completed = 0;
  onProgress?.call('hash', 0, files.length);
  await forEachParallel(files, threads, ((File, String) entry) async {
    final (file, relPath) = entry;
    // 流式读取/哈希/落盘，不再把每个文件整体读进内存。
    final hash = await store.storeLocalFile(file);
    snapshot[relPath] = hash;
    completed++;
    onProgress?.call('hash', completed, files.length);
  });

  if (skipIfUnchanged) {
    final baseVersion = _comparisonVersion(indexer, version);
    if (baseVersion != null &&
        _sameFileMap(indexer.listFiles(baseVersion), snapshot)) {
      return false;
    }
  }

  final existing = version == null ? null : indexer.findVersion(version);
  final targetId = existing?.version ?? version ?? indexer.newVersionId();
  final targetName = existing != null
      ? existing.name
      : (name ??
            version ??
            indexer.newVersionName(
              'copy-${DateTime.now().toIso8601String()}',
            ));

  final state = indexer.snapshotVersionState();
  try {
    indexer.transaction(() {
      for (final entry in snapshot.entries) {
        indexer.addFile(targetId, entry.key, entry.value);
      }

      // 把快照里已不存在的文件清掉，保证快照与源目录一致。
      final seenPaths = snapshot.keys.toSet();
      for (final path
          in indexer.listFiles(targetId).keys.toSet().difference(seenPaths)) {
        indexer.removeFile(targetId, path);
      }

      _recordVersion(indexer, targetId, targetName, minecraftDir);
      indexer.saveVersionData();
    });
    return true;
  } catch (_) {
    indexer.restoreVersionState(state);
    rethrow;
  }
}

/// 返回用于判断“内容未变化”的已有版本：
/// 如果 [version] 已经存在，则和它自身比较（避免重复更新）；
/// 否则取最近一次版本（优先内存中的 versionData，其次数据库里最后的版本 ID）。
String? _comparisonVersion(IndexerDatabase indexer, String? version) {
  if (version != null && indexer.listFiles(version).isNotEmpty) {
    return version;
  }
  if (indexer.versionData.isNotEmpty) {
    return indexer.versionData.last.version;
  }
  final versions = indexer.versions();
  return versions.isEmpty ? null : versions.last;
}

/// 两个 path -> blob_hash 快照是否完全一致。
bool _sameFileMap(Map<String, String> a, Map<String, String> b) {
  if (a.length != b.length) {
    return false;
  }
  for (final entry in a.entries) {
    if (b[entry.key] != entry.value) {
      return false;
    }
  }
  return true;
}

/// 追加或更新内存中的版本树记录；同一个版本 ID 不重复追加。
void _recordVersion(
  IndexerDatabase indexer,
  String version,
  String name,
  String minecraftDir, {
  String? description,
  DateTime? timestamp,
}) {
  final existingIndex = indexer.versionData.indexWhere(
    (v) => v.version == version,
  );
  if (existingIndex >= 0) {
    indexer.versionData[existingIndex]
      ..description = description ?? 'Synced from $minecraftDir'
      ..timestamp = timestamp ?? DateTime.now();
    return;
  }

  indexer.addVersion(
    version: version,
    name: name,
    description: description ?? 'Synced from $minecraftDir',
    parentVersion: indexer.versionData.isEmpty
        ? null
        : indexer.versionData.last.version,
    timestamp: timestamp ?? DateTime.now(),
  );
}

/// 把 [version] 快照中的文件从 blob 存储恢复到 Minecraft 目录。
///
/// [deleteMissing] 为 true 时，会删除 Minecraft 目录中 coveredDirs 下
/// 不在该版本快照里的文件，使目录与快照完全一致。
/// 并行度取 [maxThreads] 或配置里的 copyThreadCount，缺省 4。
Future<void> copyTo({
  required String version,
  required BlobStore store,
  required IndexerDatabase indexer,
  Map<String, dynamic>? config,
  bool deleteMissing = false,
  int? maxThreads,
  SyncProgressCallback? onProgress,
}) async {
  final cfg = config ?? await loadConfig();
  final minecraftDir = cfg[WireConfig.minecraftDir] as String;
  final coveredDirs = (cfg[WireConfig.coveredDirs] as List).cast<String>();
  final threads = maxThreads ?? cfg[WireConfig.copyThreadCount] as int? ?? 4;

  final files = indexer.listFiles(version);
  var completed = 0;
  onProgress?.call('copy', 0, files.length);
  await forEachParallel(files.entries.toList(), threads, (entry) async {
    final blob = store.getFile(entry.value);
    if (blob == null) {
      throw StateError('blob "${entry.value}" for "${entry.key}" not found');
    }
    final dest = File(p.joinAll([minecraftDir, ...entry.key.split('/')]));
    dest.parent.createSync(recursive: true);
    await blob.copy(dest.path);
    completed++;
    onProgress?.call('copy', completed, files.length);
  });

  if (deleteMissing) {
    final indexedPaths = files.keys.toSet();
    await walkCoveredFiles(minecraftDir, coveredDirs, (file, relPath) async {
      if (!indexedPaths.contains(relPath)) {
        file.deleteSync();
      }
    });
  }
}

/// 把 [items] 按 [maxThreads] 路分块并行处理，每块内顺序执行。
Future<void> forEachParallel<T>(
  List<T> items,
  int maxThreads,
  Future<void> Function(T item) action,
) async {
  if (items.isEmpty) {
    return;
  }
  final workerCount = maxThreads < 1 ? 1 : maxThreads;
  final chunks = List<List<T>>.generate(workerCount, (_) => <T>[]);
  for (var i = 0; i < items.length; i++) {
    chunks[i % workerCount].add(items[i]);
  }
  await Future.wait(
    chunks.map((chunk) async {
      for (final item in chunk) {
        await action(item);
      }
    }),
  );
}

/// 递归遍历 [root] 下被 [coveredDirs] 覆盖的文件，
/// 对每个文件以（文件, 相对路径）调用 [visit]。
/// 相对路径统一使用 `/` 分隔，与索引中的存储格式一致。
Future<void> walkCoveredFiles(
  String root,
  List<String> coveredDirs,
  Future<void> Function(File file, String relativePath) visit,
) async {
  final dir = Directory(root);
  if (!dir.existsSync()) {
    return;
  }
  await _walk(dir, '', coveredDirs, visit);
}

Future<void> _walk(
  Directory dir,
  String relative,
  List<String> coveredDirs,
  Future<void> Function(File file, String relativePath) visit,
) async {
  for (final entry in dir.listSync()) {
    final name = p.basename(entry.path);
    final relPath = relative.isEmpty ? name : '$relative/$name';
    if (entry is File) {
      if (_isCovered(relPath, coveredDirs)) {
        await visit(entry, relPath);
      }
    } else if (entry is Directory && _isCovered(relPath, coveredDirs)) {
      await _walk(entry, relPath, coveredDirs, visit);
    }
  }
}

/// 相对路径是否落在某个覆盖目录下（按目录边界匹配，避免 'mods' 误匹配 'modsX'）。
bool _isCovered(String relativePath, List<String> coveredDirs) {
  return coveredDirs.any(
    (dir) => relativePath == dir || relativePath.startsWith('$dir/'),
  );
}
