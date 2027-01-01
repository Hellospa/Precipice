import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';
import 'package:sqlite3/sqlite3.dart';

/// 上传缓冲区：暂存还没发布到版本的 [FileTask]。
///
/// 每个版本一行，`tasks` 列是 [tasksToBytes] 编码后的任务列表。多次上传会先和
/// 已有任务按 [optimizeTasks] 的规则归并（同一路径的内容/模式只保留最后一次），
/// 所以反复上传同一批文件不会让缓冲区无限膨胀。
///
/// 缓冲区只属于它自己：`/api/finder` 的 list/update、`/download/*` 都看不到
/// 这里的内容；只有把它发布到某个版本（写 blob + 改版本索引）之后，
/// 客户端对比版本时才会同步到这些改动。
class BufferStore {
  /// 以 [folderPath] 为根创建缓冲区，数据库位于
  /// `<folderPath>/indexer/buffer.db`（和版本索引放在同一个目录下）。
  ///
  /// 生产环境优先用 [BufferStore.fromIndexer]：缓冲区表与版本索引共用同一个
  /// SQLite 连接，发布事务才能把「写索引 + 写版本树 + 清缓冲区」原子提交。
  /// 这个独立构造器保留给单元测试/离线工具。
  BufferStore(this.folderPath) : _sharedIndexer = null;

  /// 与 [indexer] 共用数据库连接的缓冲区（表 `buffer` 建在 `indexer.db` 中）。
  BufferStore.fromIndexer(IndexerDatabase indexer)
    : folderPath = indexer.folderPath,
      _sharedIndexer = indexer;

  /// 存储根目录，数据库位于 `<folderPath>/indexer/buffer.db`。
  final String folderPath;

  final IndexerDatabase? _sharedIndexer;

  late Database _database;
  bool _opened = false;

  String get _databasePath => '$folderPath/indexer/buffer.db';

  /// 是否与版本索引共用同一个连接（生产环境为 true）。
  bool get sharesIndexerDatabase => _sharedIndexer != null;

  /// 打开数据库（必要时创建 indexer 目录与表）。
  void open() {
    if (_opened) {
      return;
    }
    final shared = _sharedIndexer;
    if (shared != null) {
      _database = shared.database;
      _opened = true;
      _ensureTable();
      _migrateLegacyIfNeeded();
      return;
    }
    File(_databasePath).parent.createSync(recursive: true);
    _database = sqlite3.open(_databasePath);
    _opened = true;
    _ensureTable();
  }

  void _ensureTable() {
    _database.execute('''
      CREATE TABLE IF NOT EXISTS buffer (
        version    TEXT PRIMARY KEY,
        tasks      BLOB NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  /// 从旧的独立 `buffer.db` 迁移尚未发布的任务到共享的连接。
  ///
  /// 迁移成功后把旧文件改名为 `.migrated`，下次启动不会重复导入。
  void _migrateLegacyIfNeeded() {
    final count = _database.select('SELECT COUNT(*) AS n FROM buffer');
    if ((count.first['n'] as int) > 0) {
      return;
    }
    final legacy = File(_databasePath);
    if (!legacy.existsSync()) {
      return;
    }
    Database? old;
    var migrated = false;
    try {
      old = sqlite3.open(legacy.path);
      final rows = old.select(
        'SELECT version, tasks, updated_at FROM buffer',
      );
      for (final row in rows) {
        _database.execute(
          'INSERT OR REPLACE INTO buffer (version, tasks, updated_at) '
          'VALUES (?, ?, ?)',
          [row['version'], row['tasks'], row['updated_at']],
        );
      }
      migrated = true;
    } catch (_) {
      // 旧缓冲区损坏时忽略，不影响共享表继续工作。
    } finally {
      old?.close();
    }
    if (migrated) {
      try {
        legacy.renameSync('${legacy.path}.migrated');
      } catch (_) {
        // 改名失败最多导致下次启动再次尝试（表中非空后也不会重复导入）。
      }
    }
  }

  /// 把 [tasks] 追加进 [version] 的缓冲区，返回归并后待发布的任务数。
  ///
  /// 同一个版本重复上传不会产生重复任务：归并规则与客户端上传前一致
  /// （见 [optimizeTasks]），缓冲区里永远只有“最终要做的事”。
  int addTasks(String version, List<FileTask> tasks) {
    open();
    final merged = optimizeTasks([...pendingTasks(version), ...tasks]);
    if (merged.isEmpty) {
      // 空上传不留下"pending: 0"的空记录，免得 list 里出现没有任务的版本。
      clear(version);
      return 0;
    }
    _database.execute(
      'INSERT INTO buffer (version, tasks, updated_at) VALUES (?, ?, ?) '
      'ON CONFLICT(version) DO UPDATE SET '
      'tasks = excluded.tasks, updated_at = excluded.updated_at',
      [version, tasksToBytes(merged), DateTime.now().toIso8601String()],
    );
    return merged.length;
  }

  /// [version] 的待发布任务；没有记录时返回空列表。
  List<FileTask> pendingTasks(String version) {
    open();
    final rows = _database.select(
      'SELECT tasks FROM buffer WHERE version = ?',
      [version],
    );
    return rows.isEmpty ? const [] : _decodeTasks(rows.first['tasks']);
  }

  /// 缓冲区记录；[version] 为 null 时返回全部版本，按最近上传时间倒序。
  List<BufferEntry> entries({String? version}) {
    open();
    final ResultSet rows;
    if (version == null) {
      rows = _database.select(
        'SELECT version, tasks, updated_at FROM buffer '
        'ORDER BY updated_at DESC',
      );
    } else {
      rows = _database.select(
        'SELECT version, tasks, updated_at FROM buffer WHERE version = ? '
        'ORDER BY updated_at DESC',
        [version],
      );
    }
    return [
      for (final row in rows)
        BufferEntry(
          version: row['version'] as String,
          tasks: _decodeTasks(row['tasks']),
          updatedAt: DateTime.parse(row['updated_at'] as String),
        ),
    ];
  }

  /// 清空 [version] 的缓冲区；没有记录时返回 false。
  bool clear(String version) {
    open();
    _database.execute('DELETE FROM buffer WHERE version = ?', [version]);
    return _database.updatedRows > 0;
  }

  /// 缓冲区里所有未发布任务引用到的 blob 哈希（GC 的 mark 集合之一）。
  ///
  /// 任务只保存哈希引用；这些 blob 已经落盘但还不属于任何版本。只按版本
  /// 索引做 GC 会把它们当成垃圾删掉。
  Set<String> referencedHashes() {
    open();
    final rows = _database.select('SELECT tasks FROM buffer');
    final hashes = <String>{};
    final pattern = RegExp(r'^[0-9a-f]{64}$');
    for (final row in rows) {
      try {
        for (final task in _decodeTasks(row['tasks'])) {
          if (task.type != FileTaskType.addByHash &&
              task.type != FileTaskType.modifyByHash) {
            continue;
          }
          final hash = utf8.decode(task.appendData).trim().toLowerCase();
          if (pattern.hasMatch(hash)) {
            hashes.add(hash);
          }
        }
      } catch (_) {
        // 单条缓冲区记录损坏不应让整个 GC 失败；它不参与 mark。
      }
    }
    return hashes;
  }

  /// 清掉不属于任何存活版本的缓冲区记录（版本树为空时不动，避免误删）。
  int removeOrphanEntries(Set<String> validVersionIds) {
    open();
    if (validVersionIds.isEmpty) {
      return 0;
    }
    final placeholders = List.filled(validVersionIds.length, '?').join(',');
    _database.execute(
      'DELETE FROM buffer WHERE version NOT IN ($placeholders)',
      validVersionIds.toList(),
    );
    return _database.updatedRows;
  }

  /// 关闭数据库。
  void close() {
    if (_opened) {
      // 共享连接由 IndexerDatabase 负责关闭。
      if (_sharedIndexer == null) {
        _database.close();
      }
      _opened = false;
    }
  }

  /// 库里存的是 [tasksToBytes] 的字节；损坏时抛 [FormatException]，
  /// 由接口层统一变成 500，避免悄悄丢掉用户的待发布内容。
  static List<FileTask> _decodeTasks(Object? value) {
    final Uint8List bytes;
    if (value is Uint8List) {
      bytes = value;
    } else if (value is List<int>) {
      bytes = Uint8List.fromList(value);
    } else {
      throw FormatException('Unexpected buffer payload: ${value.runtimeType}');
    }
    return tasksFromBytes(bytes);
  }
}

/// 缓冲区里一个版本待发布的全部任务。
class BufferEntry {
  /// 构造一条缓冲区记录。
  const BufferEntry({
    required this.version,
    required this.tasks,
    required this.updatedAt,
  });

  /// 这条记录属于哪个版本（发布时默认写回这个版本）。
  final String version;

  /// 还没发布的任务，已经按 [optimizeTasks] 归并过。
  final List<FileTask> tasks;

  /// 最近一次上传到缓冲区的时间。
  final DateTime updatedAt;
}
