import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:share/share.dart';
import 'package:sqlite3/sqlite3.dart';

/// 内容寻址的 blob 存储。
///
/// 每个 blob 是一个文件，文件名是内容的 SHA-256（如 blob/<hash>.blob）。
/// blob 自身不保存 version 和 path，也不使用数据库；
/// 哪些文件属于哪个版本由 [IndexerDatabase] 负责。
///
/// 相同内容的文件只会落盘一份，新建版本时无需复制任何 blob。
class BlobStore {
  /// 以 [folderPath] 为根创建 blob 存储。
  BlobStore(this.folderPath);

  /// 存储根目录，blob 文件位于 `<folderPath>/blob/`。
  final String folderPath;

  String get _blobDir => '$folderPath/blob';

  /// 存储 [source]，返回内容的 SHA-256 哈希。
  String storeFile(Uint8List source) {
    final hash = sha256.convert(source).toString();
    final file = File('$_blobDir/$hash.blob');
    if (!file.existsSync()) {
      file.parent.createSync(recursive: true);
      file.writeAsBytesSync(source, flush: true);
    }
    return hash;
  }

  /// 返回 [hash] 对应的 blob 文件，不存在时返回 null。
  File? getFile(String hash) {
    final file = File('$_blobDir/$hash.blob');
    return file.existsSync() ? file : null;
  }

  /// [hash] 对应的 blob 是否已存在。
  bool contains(String hash) => getFile(hash) != null;

  /// 删除 [hash] 对应的 blob（仅当存在时）。
  void delete(String hash) {
    getFile(hash)?.deleteSync();
  }
}

/// 版本文件索引。
///
/// 一张 `files` 表记录 (version, path) -> blob_hash，这就是"某个版本有哪些
/// 内容"的答案来源。每个版本还可以创建一个 `version_<name>` 视图，
/// 查询时就像一张独立的表。
class IndexerDatabase {
  /// 以 [folderPath] 为根创建版本索引。
  IndexerDatabase(this.folderPath);

  /// 存储根目录，数据库文件位于 `<folderPath>/indexer/indexer.db`。
  final String folderPath;
  late Database _database;
  bool _opened = false;

  /// 当前版本名，通常是最新的版本。
  String currentVersion = '';

  /// 当前版本数据 存储着每一个版本的信息
  List<VersionData> versionData = [];

  String get _databasePath => '$folderPath/indexer/indexer.db';

  String get _versionDataPath => '$folderPath/indexer/versions.json';

  /// 打开数据库（必要时创建 indexer 目录）。
  void open() {
    if (!_opened) {
      File(_databasePath).parent.createSync(recursive: true);
      _database = sqlite3.open(_databasePath);
      _opened = true;
      _loadVersionData();
    }
  }

  /// 从 `<folderPath>/indexer/versions.json` 加载版本树记录。
  ///
  /// 文件形状是 [saveVersionData] 写出的 `{"versions": [...], "current": "..."}`；
  /// 也兼容老版本关闭钩子写下的**裸数组**（那种文件没有 current）。
  /// 无论哪种，current 缺失/为空时都退回“时间最新的版本”，
  /// 免得客户端拿到一个空版本号。
  void _loadVersionData() {
    final file = File(_versionDataPath);
    if (!file.existsSync()) {
      return;
    }
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is List) {
        versionData = VersionData.fromJson(decoded);
        currentVersion = _latestVersionName(versionData) ?? '';
        return;
      }
      final json = decoded as Map<String, dynamic>;
      versionData = VersionData.fromJson(
        json['versions'] as List<dynamic>? ?? const [],
      );
      currentVersion = (json['current'] as String?) ?? '';
      if (currentVersion.isEmpty) {
        currentVersion = _latestVersionName(versionData) ?? '';
      }
    } catch (_) {
      // 版本树数据损坏时不阻塞启动，后续 copyFrom 会重建内存记录。
      versionData = [];
      currentVersion = '';
    }
  }

  /// 把版本树记录写回 `<folderPath>/indexer/versions.json`。
  ///
  /// 写入和读取用同一个形状（见 [_loadVersionData]）。路径跟着 [folderPath] 走，
  /// 所以测试用的临时索引不会碰到真实数据。
  void saveVersionData() {
    final file = File(_versionDataPath);
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(
      jsonEncode({
        'versions': [for (final version in versionData) version.toJson()],
        'current': currentVersion,
      }),
    );
  }

  /// 版本树里时间最新的那个版本名；没有记录时返回 null。
  static String? _latestVersionName(List<VersionData> versions) {
    VersionData? latest;
    for (final version in versions) {
      if (latest == null || version.timestamp.isAfter(latest.timestamp)) {
        latest = version;
      }
    }
    return latest?.version;
  }

  /// 建表并创建索引。
  void init({bool alwaysCreate = false}) {
    if (!alwaysCreate && File(_databasePath).existsSync()) {
      open();
      return;
    }
    open();
    _database
      ..execute('''
        CREATE TABLE IF NOT EXISTS files (
          version   TEXT NOT NULL,
          path      TEXT NOT NULL,
          blob_hash TEXT NOT NULL,
          PRIMARY KEY (version, path)
        )
      ''')
      ..execute(
        'CREATE INDEX IF NOT EXISTS idx_files_blob ON files (blob_hash)',
      );
  }

  /// 在 [version] 中记录 [path] -> [blobHash]，已存在则覆盖。
  void addFile(String version, String path, String blobHash) {
    open();
    _database.execute(
      'INSERT OR REPLACE INTO files (version, path, blob_hash) '
      'VALUES (?, ?, ?)',
      [version, path, blobHash],
    );
  }

  /// 从 [version] 中移除 [path]。
  void removeFile(String version, String path) {
    open();
    _database.execute(
      'DELETE FROM files WHERE version = ? AND path = ?',
      [version, path],
    );
  }

  /// 删除 [version] 中位于 [dirPath] 目录下的全部文件（含更深层的子目录）。
  ///
  /// 目录在索引里不单独存储（见 [listDirectory]），所以删除目录只能按路径
  /// 前缀删；[dirPath] 为空表示清空整个版本。
  void removeFilesUnder(String version, String dirPath) {
    open();
    if (dirPath.isEmpty) {
      _database.execute('DELETE FROM files WHERE version = ?', [version]);
      return;
    }
    _database.execute(
      "DELETE FROM files WHERE version = ? AND path LIKE ? ESCAPE '\\'",
      [version, '${_escapeLike(dirPath)}/%'],
    );
  }

  /// 转义 LIKE 的通配符，让前缀按字面量比较
  /// （`%`、`_` 在文件名里都是合法字符）。
  static String _escapeLike(String value) {
    return value
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
  }

  /// 查询 [version] 中 [path] 的 blob 哈希，不存在时返回 null。
  String? getBlobHash(String version, String path) {
    open();
    final result = _database.select(
      'SELECT blob_hash FROM files WHERE version = ? AND path = ?',
      [version, path],
    );
    return result.isEmpty ? null : result.first['blob_hash'] as String;
  }

  /// [version] 的全部文件：path -> blob_hash。
  Map<String, String> listFiles(String version) {
    open();
    final result = _database.select(
      'SELECT path, blob_hash FROM files WHERE version = ?',
      [version],
    );
    return {
      for (final row in result)
        row['path'] as String: row['blob_hash'] as String,
    };
  }

  /// [version] 中 [dirPath] 目录下的直接子项（文件夹与文件）。
  /// 文件夹不单独存储，从路径前缀推导；返回 (名称, 是否文件夹)，
  /// 文件夹在前，同类按名称排序。
  List<(String, bool)> listDirectory(String version, String dirPath) {
    final prefix = dirPath.isEmpty ? '' : '$dirPath/';
    final children = <String, bool>{};
    for (final path in listFiles(version).keys) {
      if (!path.startsWith(prefix)) {
        continue;
      }
      final rest = path.substring(prefix.length);
      if (rest.isEmpty) {
        continue;
      }
      final name = rest.split('/').first;
      children[name] = rest.contains('/');
    }
    final entries = children.entries.toList()
      ..sort((a, b) {
        if (a.value != b.value) {
          return a.value ? -1 : 1;
        }
        return a.key.compareTo(b.key);
      });
    return [
      for (final entry in entries) (entry.key, entry.value),
    ];
  }

  /// 把 [fromVersion] 的快照复制为 [toVersion]。
  /// 只复制索引行；blob 因内容寻址天然共享，无需复制文件。
  void copyVersion(String fromVersion, String toVersion) {
    open();
    _database.execute(
      'INSERT OR REPLACE INTO files (version, path, blob_hash) '
      'SELECT ?, path, blob_hash FROM files WHERE version = ?',
      [toVersion, fromVersion],
    );
  }

  /// 删除 [version] 的所有索引行。
  void removeVersion(String version) {
    open();
    _database.execute('DELETE FROM files WHERE version = ?', [version]);
  }

  /// 当前索引里出现过的所有版本。
  List<String> versions() {
    open();
    final result = _database.select(
      'SELECT DISTINCT version FROM files ORDER BY version',
    );
    return [for (final row in result) row['version'] as String];
  }

  /// 所有包含 [path] 的版本。
  List<String> versionsContaining(String path) {
    open();
    final result = _database.select(
      'SELECT DISTINCT version FROM files WHERE path = ?',
      [path],
    );
    return [for (final row in result) row['version'] as String];
  }

  /// 为 [version] 创建 `version_<name>` 视图，可像表一样查询。
  void createVersionView(String version) {
    open();
    final viewName = viewNameOf(version);
    _database
      ..execute('DROP VIEW IF EXISTS $viewName')
      ..execute(
        'CREATE VIEW $viewName AS '
        'SELECT path, blob_hash FROM files WHERE version = ${_quote(version)}',
      );
  }

  /// 删除 [version] 对应的视图。
  void dropVersionView(String version) {
    open();
    _database.execute('DROP VIEW IF EXISTS ${viewNameOf(version)}');
  }

  /// 执行任意 SQL 查询（例如跨版本对比），返回行列表。
  List<Map<String, Object?>> query(
    String sql, [
    List<Object?> parameters = const [],
  ]) {
    open();
    return _database
        .select(sql, parameters)
        .map(Map<String, Object?>.from)
        .toList();
  }

  /// 版本名对应的视图名（非法字符替换为下划线）。
  static String viewNameOf(String version) {
    final sanitized = version.replaceAll(RegExp('[^A-Za-z0-9_]'), '_');
    return 'version_$sanitized';
  }

  static String _quote(String value) => "'${value.replaceAll("'", "''")}'";

  /// 关闭数据库。
  void close() {
    if (_opened) {
      _database.close();
      _opened = false;
    }
  }
}
