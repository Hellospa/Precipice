import 'dart:convert';
import 'dart:io';

import 'package:share/share.dart';
import 'package:sqlite3/sqlite3.dart';

/// 一条后台任务的持久化记录。
class JobRecord {
  const JobRecord({
    required this.id,
    required this.type,
    required this.status,
    required this.payload,
    required this.progress,
    required this.message,
    required this.result,
    required this.errorCode,
    required this.errorMessage,
    required this.createdAt,
    required this.startedAt,
    required this.finishedAt,
    required this.updatedAt,
  });

  final int id;
  final String type;
  final String status;
  final Map<String, dynamic> payload;
  final double progress;
  final String? message;
  final Map<String, dynamic>? result;
  final String? errorCode;
  final String? errorMessage;
  final DateTime createdAt;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  final DateTime? updatedAt;

  bool get isTerminal => WireJobStatus.terminal.contains(status);

  Map<String, dynamic> toJson() {
    return {
      WireKey.id: id,
      WireKey.type: type,
      WireKey.status: status,
      WireKey.progress: progress,
      WireKey.message: message,
      WireKey.result: result,
      WireKey.errorCode: errorCode,
      WireKey.errorMessage: errorMessage,
      WireKey.createdAt: createdAt.toIso8601String(),
      WireKey.startedAt: startedAt?.toIso8601String(),
      WireKey.finishedAt: finishedAt?.toIso8601String(),
      WireKey.updatedAt: updatedAt?.toIso8601String(),
    };
  }
}

/// 后台任务表（`base/indexer/jobs.db`）。
///
/// 状态与最小结果都落盘，服务重启后可以把上次中断的任务明确标成 failed，
/// 而不是让客户端永远等一个已经不存在的内存任务。
class JobStore {
  JobStore(this.folderPath);

  final String folderPath;

  Database? _database;

  String get _databasePath => '$folderPath/indexer/jobs.db';
  bool get isOpen => _database != null;

  void open() {
    if (_database != null) {
      return;
    }
    File(_databasePath).parent.createSync(recursive: true);
    final database = sqlite3.open(_databasePath);
    _database = database;
    database
      ..execute('''
        CREATE TABLE IF NOT EXISTS jobs (
          id            INTEGER PRIMARY KEY AUTOINCREMENT,
          type          TEXT NOT NULL,
          status        TEXT NOT NULL,
          payload       TEXT NOT NULL,
          progress      REAL NOT NULL DEFAULT 0,
          message       TEXT,
          result        TEXT,
          error_code    TEXT,
          error_message TEXT,
          created_at    TEXT NOT NULL,
          started_at    TEXT,
          finished_at   TEXT,
          updated_at    TEXT NOT NULL
        )
      ''')
      ..execute(
        'CREATE INDEX IF NOT EXISTS idx_jobs_status ON jobs (status, id)',
      );
  }

  void close() {
    _database?.close();
    _database = null;
  }

  Database get _db {
    final database = _database;
    if (database == null) {
      throw StateError('JobStore is not open.');
    }
    return database;
  }

  int createJob({
    required String type,
    Map<String, dynamic> payload = const {},
  }) {
    final now = DateTime.now().toUtc().toIso8601String();
    _db.execute(
      'INSERT INTO jobs (type, status, payload, progress, created_at, updated_at) '
      'VALUES (?, ?, ?, 0, ?, ?)',
      [type, WireJobStatus.queued, jsonEncode(payload), now, now],
    );
    return _db.lastInsertRowId;
  }

  JobRecord? getJob(int id) {
    final rows = _db.select('SELECT * FROM jobs WHERE id = ?', [id]);
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  List<JobRecord> recent({int limit = 50}) {
    final safeLimit = limit.clamp(1, 200);
    final rows = _db.select(
      'SELECT * FROM jobs ORDER BY id DESC LIMIT ?',
      [safeLimit],
    );
    return [for (final row in rows) _fromRow(row)];
  }

  bool get hasUnfinished {
    final rows = _db.select(
      "SELECT COUNT(*) AS count FROM jobs WHERE status IN (?, ?)",
      [WireJobStatus.queued, WireJobStatus.running],
    );
    return (rows.first['count'] as int) > 0;
  }

  /// 取出最早入队的 queued 任务并原子地标记成 running。
  JobRecord? claimNextQueued() {
    final rows = _db.select(
      "SELECT * FROM jobs WHERE status = ? ORDER BY id ASC LIMIT 1",
      [WireJobStatus.queued],
    );
    if (rows.isEmpty) {
      return null;
    }
    final id = rows.first['id'] as int;
    final now = DateTime.now().toUtc().toIso8601String();
    _db.execute(
      'UPDATE jobs SET status = ?, started_at = ?, updated_at = ? '
      'WHERE id = ? AND status = ?',
      [WireJobStatus.running, now, now, id, WireJobStatus.queued],
    );
    if (_db.updatedRows == 0) {
      return null;
    }
    return getJob(id);
  }

  void updateProgress(int id, double progress, String? message) {
    final clamped = progress.clamp(0.0, 1.0).toDouble();
    _db.execute(
      'UPDATE jobs SET progress = ?, message = COALESCE(?, message), '
      'updated_at = ? WHERE id = ? AND status = ?',
      [
        clamped,
        message,
        DateTime.now().toUtc().toIso8601String(),
        id,
        WireJobStatus.running,
      ],
    );
  }

  void succeed(int id, Map<String, dynamic> result) {
    final now = DateTime.now().toUtc().toIso8601String();
    _db.execute(
      'UPDATE jobs SET status = ?, progress = 1, result = ?, finished_at = ?, '
      'updated_at = ? WHERE id = ?',
      [WireJobStatus.succeeded, jsonEncode(result), now, now, id],
    );
  }

  void fail(int id, {required String message, String? code}) {
    final now = DateTime.now().toUtc().toIso8601String();
    _db.execute(
      'UPDATE jobs SET status = ?, error_code = ?, error_message = ?, '
      'finished_at = ?, updated_at = ? WHERE id = ?',
      [WireJobStatus.failed, code, message, now, now, id],
    );
  }

  /// 进程启动或关闭时调用：上次没跑完的任务不会被悄悄重新执行。
  int failUnfinished(String message, {String code = 'interrupted'}) {
    final now = DateTime.now().toUtc().toIso8601String();
    _db.execute(
      'UPDATE jobs SET status = ?, error_code = ?, error_message = ?, '
      'finished_at = ?, updated_at = ? WHERE status IN (?, ?)',
      [
        WireJobStatus.failed,
        code,
        message,
        now,
        now,
        WireJobStatus.queued,
        WireJobStatus.running,
      ],
    );
    return _db.updatedRows;
  }

  /// 只保留最近 [keep] 条已结束的任务记录，避免历史表无限增长。
  void pruneFinished({int keep = 200}) {
    _db.execute(
      "DELETE FROM jobs WHERE status IN (?, ?) AND id NOT IN ("
      "SELECT id FROM jobs WHERE status IN (?, ?) ORDER BY id DESC LIMIT ?"
      ")",
      [
        WireJobStatus.succeeded,
        WireJobStatus.failed,
        WireJobStatus.succeeded,
        WireJobStatus.failed,
        keep,
      ],
    );
  }

  JobRecord _fromRow(Row row) {
    final payloadJson = row['payload'] as String? ?? '{}';
    final resultJson = row['result'] as String?;
    return JobRecord(
      id: row['id'] as int,
      type: row['type'] as String,
      status: row['status'] as String,
      payload: Map<String, dynamic>.from(jsonDecode(payloadJson) as Map),
      progress: (row['progress'] as num?)?.toDouble() ?? 0,
      message: row['message'] as String?,
      result: resultJson == null
          ? null
          : Map<String, dynamic>.from(jsonDecode(resultJson) as Map),
      errorCode: row['error_code'] as String?,
      errorMessage: row['error_message'] as String?,
      createdAt: DateTime.parse(row['created_at'] as String),
      startedAt: _parse(row['started_at'] as String?),
      finishedAt: _parse(row['finished_at'] as String?),
      updatedAt: _parse(row['updated_at'] as String?),
    );
  }

  static DateTime? _parse(String? value) =>
      value == null ? null : DateTime.tryParse(value);
}
