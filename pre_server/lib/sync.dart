import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:pre_server/server_context.dart';
import 'package:pre_server/version_indexer.dart';

/// 版本化存储的根目录，与 main.dart 中注册 BlobStore/IndexerDatabase 的位置一致。
const String defaultStorageRoot = 'base';

/// 把 Minecraft 目录中 coveredDirs 覆盖的文件同步进 blob 存储，
/// 并为 [version] 建立或更新快照索引。
///
/// [config] 缺省时从 resources/config.toml 读取；
/// [storageRoot] 是 BlobStore/IndexerDatabase 的根目录。
/// 并行度取 [maxThreads] 或配置里的 copyThreadCount，缺省 4。
Future<void> copyFrom({
  String version = 'default',
  Map<String, dynamic>? config,
  String storageRoot = defaultStorageRoot,
  int? maxThreads,
}) async {
  final cfg = config ?? loadConfig();
  final minecraftDir = cfg['minecraftDir'] as String;
  final coveredDirs = (cfg['coveredDirs'] as List).cast<String>();
  final threads = maxThreads ?? cfg['copyThreadCount'] as int? ?? 4;
  final store = BlobStore(storageRoot);
  final indexer = IndexerDatabase(storageRoot)..init();

  final files = <(File, String)>[];
  await walkCoveredFiles(minecraftDir, coveredDirs, (file, relPath) async {
    files.add((file, relPath));
  });

  await forEachParallel(files, threads, ((File, String) entry) async {
    final (file, relPath) = entry;
    final hash = store.storeFile(await file.readAsBytes());
    indexer.addFile(version, relPath, hash);
  });

  // 把快照里已不存在的文件清掉，保证快照与源目录一致。
  final seenPaths = {for (final (_, relPath) in files) relPath};
  for (final path
      in indexer.listFiles(version).keys.toSet().difference(seenPaths)) {
    indexer.removeFile(version, path);
  }

  indexer.close();
}

/// 把 [version] 快照中的文件从 blob 存储恢复到 Minecraft 目录。
///
/// [deleteMissing] 为 true 时，会删除 Minecraft 目录中 coveredDirs 下
/// 不在该版本快照里的文件，使目录与快照完全一致。
/// 并行度取 [maxThreads] 或配置里的 copyThreadCount，缺省 4。
Future<void> copyTo({
  required String version,
  Map<String, dynamic>? config,
  String storageRoot = defaultStorageRoot,
  bool deleteMissing = false,
  int? maxThreads,
}) async {
  final cfg = config ?? loadConfig();
  final minecraftDir = cfg['minecraftDir'] as String;
  final coveredDirs = (cfg['coveredDirs'] as List).cast<String>();
  final threads = maxThreads ?? cfg['copyThreadCount'] as int? ?? 4;
  final store = BlobStore(storageRoot);
  final indexer = IndexerDatabase(storageRoot)..init();

  final files = indexer.listFiles(version);
  await forEachParallel(files.entries.toList(), threads, (entry) async {
    final blob = store.getFile(entry.value);
    if (blob == null) {
      throw StateError('blob "${entry.value}" for "${entry.key}" not found');
    }
    final dest = File(p.joinAll([minecraftDir, ...entry.key.split('/')]));
    dest.parent.createSync(recursive: true);
    await blob.copy(dest.path);
  });

  if (deleteMissing) {
    final indexedPaths = files.keys.toSet();
    await walkCoveredFiles(minecraftDir, coveredDirs, (file, relPath) async {
      if (!indexedPaths.contains(relPath)) {
        file.deleteSync();
      }
    });
  }

  indexer.close();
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
