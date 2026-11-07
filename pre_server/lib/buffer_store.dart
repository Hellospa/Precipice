import 'dart:io';
import 'dart:typed_data';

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
  BufferStore(this.folderPath);

  /// 存储根目录，数据库位于 `<folderPath>/indexer/buffer.db`。
  final String folderPath;

  late Database _database;
  bool _opened = false;

  String get _databasePath => '$folderPath/indexer/buffer.db';

  /// 打开数据库（必要时创建 indexer 目录与表）。
  void open() {
    if (_opened) {
      return;
    }
    File(_databasePath).parent.createSync(recursive: true);
    _database = sqlite3.open(_databasePath);
    _opened = true;
    _database.execute('''
      CREATE TABLE IF NOT EXISTS buffer (
        version    TEXT PRIMARY KEY,
        tasks      BLOB NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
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

  /// 关闭数据库。
  void close() {
    if (_opened) {
      _database.close();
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
