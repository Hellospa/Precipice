import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

/// 下载历史：按天累计完成次数与实际发出的字节数。
///
/// 只用于仪表盘统计，和版本索引分开放在
/// `<folderPath>/indexer/downloads.db`，避免动版本库的表结构。
class DownloadStore {
  DownloadStore(this.folderPath);

  final String folderPath;
  late Database _database;
  bool _opened = false;

  String get _databasePath => '$folderPath/indexer/downloads.db';

  void open() {
    if (_opened) {
      return;
    }
    File(_databasePath).parent.createSync(recursive: true);
    _database = sqlite3.open(_databasePath);
    _opened = true;
    _database.execute('''
      CREATE TABLE IF NOT EXISTS download_days (
        day       TEXT PRIMARY KEY,
        completed INTEGER NOT NULL,
        bytes     INTEGER NOT NULL,
        last_at   TEXT
      )
    ''');
  }

  /// 记录一次下载结束。
  ///
  /// [completed] 为 false 表示客户端中断/出错：次数不加，但已经发出的字节
  /// 仍然计入流量，因为那部分数据确实占用了带宽。
  void record({
    required DateTime at,
    required int bytes,
    required bool completed,
  }) {
    open();
    final day = dayKey(at);
    _database.execute(
      'INSERT INTO download_days (day, completed, bytes, last_at) '
      'VALUES (?, ?, ?, ?) '
      'ON CONFLICT(day) DO UPDATE SET '
      'completed = download_days.completed + excluded.completed, '
      'bytes = download_days.bytes + excluded.bytes, '
      'last_at = excluded.last_at',
      [day, if (completed) 1 else 0, bytes, at.toIso8601String()],
    );
  }

  DownloadSummary summary({DateTime? now}) {
    open();
    final current = now ?? DateTime.now();
    final today = dayKey(current);
    final weekStart = dayKey(current.subtract(const Duration(days: 6)));

    var totalCount = 0;
    var totalBytes = 0;
    var todayCount = 0;
    var todayBytes = 0;
    var weekCount = 0;
    var weekBytes = 0;
    DateTime? lastAt;

    for (final row in _database.select(
      'SELECT day, completed, bytes, last_at FROM download_days',
    )) {
      final day = row['day'] as String;
      final count = (row['completed'] as int?) ?? 0;
      final bytes = (row['bytes'] as int?) ?? 0;
      totalCount += count;
      totalBytes += bytes;
      if (day == today) {
        todayCount += count;
        todayBytes += bytes;
      }
      if (day.compareTo(weekStart) >= 0) {
        weekCount += count;
        weekBytes += bytes;
      }
      final at = DateTime.tryParse(row['last_at'] as String? ?? '');
      if (at != null && (lastAt == null || at.isAfter(lastAt))) {
        lastAt = at;
      }
    }

    return DownloadSummary(
      totalCount: totalCount,
      totalBytes: totalBytes,
      todayCount: todayCount,
      todayBytes: todayBytes,
      weekCount: weekCount,
      weekBytes: weekBytes,
      lastAt: lastAt,
    );
  }

  /// 关闭数据库。
  void close() {
    if (_opened) {
      _database.close();
      _opened = false;
    }
  }

  /// 本地日期键 `YYYY-MM-DD`，按字符串排序就是按日期排序。
  static String dayKey(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.year.toString().padLeft(4, '0')}-'
        '${two(time.month)}-${two(time.day)}';
  }
}

/// 下载历史汇总；没有记录时各项都是 0。
class DownloadSummary {
  const DownloadSummary({
    required this.totalCount,
    required this.totalBytes,
    required this.todayCount,
    required this.todayBytes,
    required this.weekCount,
    required this.weekBytes,
    required this.lastAt,
  });

  static const empty = DownloadSummary(
    totalCount: 0,
    totalBytes: 0,
    todayCount: 0,
    todayBytes: 0,
    weekCount: 0,
    weekBytes: 0,
    lastAt: null,
  );

  final int totalCount;
  final int totalBytes;
  final int todayCount;
  final int todayBytes;
  final int weekCount;
  final int weekBytes;
  final DateTime? lastAt;
}
