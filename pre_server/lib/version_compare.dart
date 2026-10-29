import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';

/// 对比里对单个文件要做的事。
///
/// 取值与客户端的 `FileTaskType` 同名，客户端拿到结果可以直接翻成任务/下载清单。
enum CompareOperation {
  /// 目标有、基线没有：客户端要新增（下载）。
  add,

  /// 两边都有但内容（哈希）不同：客户端要覆盖。
  modify,

  /// 基线有、目标没有：客户端要删除。
  delete,
}

/// 一条"要动手"的记录。
class FileChange {
  /// 建一条记录；[blobHash] 只有 `add` / `modify` 才给。
  const FileChange({
    required this.path,
    required this.operation,
    required this.syncMode,
    this.blobHash,
  });

  /// 版本内虚拟路径（`/` 分隔，无开头斜杠）。
  final String path;

  /// 要做什么。
  final CompareOperation operation;

  /// 目标版本里这条记录的同步模式（决定它为什么会出现在这里）。
  final SyncMode syncMode;

  /// 目标版本里的 blob 哈希；[CompareOperation.delete] 时为 null（目标没有它）。
  final String? blobHash;

  /// 线上形状：`{"path": ..., "operation": ..., "syncMode": ..., "blobHash": ...}`。
  Map<String, Object?> toJson() => {
    WireKey.path: path,
    WireKey.operation: operation.name,
    WireKey.syncMode: syncMode.name,
    if (blobHash != null) WireKey.blobHash: blobHash,
  };
}

/// 一次对比的完整结果。
///
/// [operations] 只放"要动手"的；其余三类各自只留一个计数（见下面三个字段的说明）。
class CompareReport {
  /// 建一份结果；[baseVersion] 只在"版本 vs 版本"时给。
  const CompareReport({
    required this.version,
    required this.operations,
    required this.unchanged,
    required this.ignored,
    required this.kept,
    this.baseVersion,
  });

  /// 目标版本。
  final String version;

  /// 基线版本；"客户端哈希 vs 版本"这种对比没有基线版本，为 null。
  final String? baseVersion;

  /// 要动手的操作，按路径排序。
  final List<FileChange> operations;

  /// 两边一致、什么都不用做的文件数。
  final int unchanged;

  /// 同步模式是 `ignore`、不管哪边有/没有都不动的文件数。
  final int ignored;

  /// 同步模式是 `optional` 且基线已经有内容：不覆盖、也不删的文件数。
  final int kept;

  int _count(CompareOperation operation) =>
      operations.where((change) => change.operation == operation).length;

  /// 要新增几个文件。
  int get addCount => _count(CompareOperation.add);

  /// 要覆盖几个文件。
  int get modifyCount => _count(CompareOperation.modify);

  /// 要删除几个文件。
  int get deleteCount => _count(CompareOperation.delete);

  /// 完全一致（没有要动的）。
  bool get isIdentical => operations.isEmpty;

  /// 线上形状：`{version, baseVersion?, counts, operations}`。
  Map<String, Object?> toJson() => {
    WireKey.version: version,
    if (baseVersion != null) WireKey.baseVersion: baseVersion,
    WireKey.counts: {
      WireKey.countAdd: addCount,
      WireKey.countModify: modifyCount,
      WireKey.countDelete: deleteCount,
      WireKey.unchanged: unchanged,
      WireKey.ignored: ignored,
      WireKey.kept: kept,
    },
    WireKey.operations: [for (final change in operations) change.toJson()],
  };
}

/// 对比两份快照，算出把 [baseHashs] 变成 [targetHashs] 要做哪些操作。
///
/// 这是整个功能的核心，也是唯一有判断逻辑的地方；两个入口
/// （[compareClientHashes] / [compareVersions]）都只是把数据摆好再调它。
///
/// ## 同步模式怎么参与
///
/// [targetSyncModes] 是目标版本里 `files.sync_mode` 的答案（`IndexerDatabase.syncModes`），
/// 只有目标版本里**有行**的路径才有值；基线独有、或客户端独有的路径查不到模式，
/// 就退回 [fallbackMode]（生产上是版本库的全局默认模式）。
///
/// - `ignore`：两边都不动 —— 服务端有的也不下发，客户端有的也不删；
/// - `optional`：只补缺失。目标有基线没有 → `add`；内容不同 → 保留基线（记进 kept）；
///   基线有目标没有 → 保留基线（记进 kept）；
/// - `must`：完全对齐 —— `add` / `modify` / `delete` 三种都出。
///
/// ## 为什么哈希相等就当"没变化"
///
/// 两边存的都是"文件内容"的 SHA-256（服务端 blob 的命名规则），哈希相同即内容相同，
/// 不用比时间戳/大小；这也是内容寻址带来的好处：同一个文件在任意版本里哈希都一样。
CompareReport compareHashes({
  required Map<String, String> baseHashs,
  required Map<String, String> targetHashs,
  required String version,
  String? baseVersion,
  Map<String, SyncMode> targetSyncModes = const {},
  SyncMode fallbackMode = SyncMode.must,
}) {
  final operations = <FileChange>[];
  var unchanged = 0;
  var ignored = 0;
  var kept = 0;

  // 1) 目标版本里的每个文件：客户端该补齐还是该覆盖？
  for (final entry in targetHashs.entries) {
    final path = entry.key;
    final syncMode = targetSyncModes[path] ?? fallbackMode;
    if (syncMode == SyncMode.ignore) {
      ignored++;
      continue;
    }

    final baseHash = baseHashs[path];
    if (baseHash == null) {
      // 基线里没有 → 不管什么模式都要补（optional 也是"缺了就下"）
      operations.add(
        FileChange(
          path: path,
          operation: CompareOperation.add,
          syncMode: syncMode,
          blobHash: entry.value,
        ),
      );
      continue;
    }
    if (baseHash == entry.value) {
      unchanged++;
      continue;
    }
    if (syncMode == SyncMode.optional) {
      // 可选文件：客户端已经有自己的一份，保留它
      kept++;
      continue;
    }
    operations.add(
      FileChange(
        path: path,
        operation: CompareOperation.modify,
        syncMode: syncMode,
        blobHash: entry.value,
      ),
    );
  }

  // 2) 基线里多出来的文件：该删还是该留？
  for (final path in baseHashs.keys) {
    if (targetHashs.containsKey(path)) {
      continue;
    }
    // 目标版本里没有这一行，查不到它的模式 → 用全局默认模式
    final syncMode = fallbackMode;
    if (syncMode == SyncMode.ignore) {
      ignored++;
      continue;
    }
    if (syncMode == SyncMode.optional) {
      kept++;
      continue;
    }
    operations.add(
      FileChange(
        path: path,
        operation: CompareOperation.delete,
        syncMode: syncMode,
      ),
    );
  }

  operations.sort((a, b) => a.path.compareTo(b.path));
  return CompareReport(
    version: version,
    baseVersion: baseVersion,
    operations: operations,
    unchanged: unchanged,
    ignored: ignored,
    kept: kept,
  );
}

/// 对比"客户端的哈希清单"与某个版本：`/download/compare` 的实现。
///
/// [clientHashs] 是客户端算出来的 `path -> sha256`，形状与
/// `precipiceData/file-hashes.json` 里的 `files` 一致，直接当基线用。
CompareReport compareClientHashes({
  required IndexerDatabase indexer,
  required String version,
  required Map<String, String> clientHashs,
}) {
  return compareHashes(
    baseHashs: clientHashs,
    targetHashs: indexer.listFiles(version),
    version: version,
    targetSyncModes: indexer.syncModes(version),
    fallbackMode: indexer.defaultSyncMode,
  );
}

/// 对比两个版本（把 [baseVersion] 变成 [version] 要做哪些操作）：`/api/version` 的 `diff`。
CompareReport compareVersions({
  required IndexerDatabase indexer,
  required String version,
  required String baseVersion,
}) {
  return compareHashes(
    baseHashs: indexer.listFiles(baseVersion),
    targetHashs: indexer.listFiles(version),
    version: version,
    baseVersion: baseVersion,
    targetSyncModes: indexer.syncModes(version),
    fallbackMode: indexer.defaultSyncMode,
  );
}
