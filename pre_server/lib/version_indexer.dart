import 'dart:async';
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

  // 临时目录放在 blob 目录旁边而不是里面：`Directory(blob).listSync()` 的
  // 统计/备份逻辑只应看到最终 `.blob` 文件。
  String get _tempDir => '$folderPath/.blob_tmp';

  int _tempSeq = 0;

  String _pathFor(String hash) => '$_blobDir/$hash.blob';

  /// 把 [source] 流式写到同目录临时文件，校验哈希后原子改名为最终 blob。
  ///
  /// 不再把整个文件读进内存；[expectedHash] 与 [expectedSize] 都由调用方声明时，
  /// 任何不一致都会在临时文件里被拒绝，最终路径不会出现半截/错内容的 blob。
  /// 落盘成功返回实际哈希、字节数和此前是否已存在。
  Future<StoredBlob> storeStream(
    Stream<List<int>> source, {
    String? expectedHash,
    int? expectedSize,
  }) async {
    await Directory(_tempDir).create(recursive: true);
    await Directory(_blobDir).create(recursive: true);
    final tag = '${DateTime.now().microsecondsSinceEpoch}-${_tempSeq++}';
    final temp = File('$_tempDir/$tag.tmp');
    final digestSink = _DigestSink();
    final hashSink = sha256.startChunkedConversion(digestSink);
    RandomAccessFile? handle;
    var digestClosed = false;
    var size = 0;
    try {
      handle = await temp.open(mode: FileMode.write);
      await for (final chunk in source) {
        size += chunk.length;
        if (expectedSize != null && size > expectedSize) {
          throw const BlobVerificationException(
            WireError.sizeMismatch,
            'Uploaded bytes exceed the declared size.',
          );
        }
        hashSink.add(chunk);
        await handle.writeFrom(chunk);
      }
      hashSink.close();
      digestClosed = true;
      await handle.flush();
      await handle.close();
      handle = null;

      final hash = digestSink.digest?.toString();
      if (hash == null) {
        throw StateError('SHA-256 did not produce a digest.');
      }
      if (expectedHash != null && hash != expectedHash) {
        throw BlobVerificationException(
          WireError.hashMismatch,
          'SHA-256 mismatch: declared $expectedHash, got $hash.',
        );
      }
      if (expectedSize != null && size != expectedSize) {
        throw BlobVerificationException(
          WireError.sizeMismatch,
          'Size mismatch: declared $expectedSize, got $size.',
        );
      }

      final destination = File(_pathFor(hash));
      var existed = destination.existsSync();
      if (existed && destination.lengthSync() == size) {
        // 内容寻址：同样长度的已有 blob 就是同一份内容。Windows 不允许在目标
        // 存在时直接 rename，直接丢掉已经校验过的临时副本即可。
        await temp.delete();
      } else {
        // 目标不存在，或历史中断留下的大小不符文件：替换它。
        if (existed) {
          await destination.delete();
        }
        try {
          await temp.rename(destination.path);
        } on FileSystemException {
          // 相同内容并行入库时，另一个 worker 可能刚刚写完同一个哈希。
          // 目标已经存在且大小一致就视为完成；否则保留原始异常（临时文件在
          // finally 里清掉）。
          if (destination.existsSync() &&
              destination.lengthSync() == size) {
            existed = true;
            if (await temp.exists()) {
              await temp.delete();
            }
          } else {
            rethrow;
          }
        }
      }
      return StoredBlob(hash: hash, size: size, existed: existed);
    } finally {
      if (!digestClosed) {
        try {
          hashSink.close();
        } catch (_) {
          // 输入流出错时关闭摘要器只是收尾，不覆盖原始异常。
        }
      }
      try {
        await handle?.close();
      } catch (_) {
        // 清理阶段忽略二次异常。
      }
      if (await temp.exists()) {
        try {
          await temp.delete();
        } catch (_) {
          // 临时文件清理失败不影响原始结果。
        }
      }
    }
  }

  /// 以流的方式把本地文件存入 blob，返回内容哈希。
  Future<String> storeLocalFile(File source) async {
    final stored = await storeStream(source.openRead());
    return stored.hash;
  }

  /// 启动时清理上次进程中断留下的 `.blob_tmp` 临时文件。
  void cleanupTemporaryFiles() {
    final directory = Directory(_tempDir);
    if (!directory.existsSync()) {
      return;
    }
    for (final entity in directory.listSync()) {
      if (entity is File) {
        try {
          entity.deleteSync();
        } catch (_) {
          // 清理失败不影响启动；下一次写入仍会用新的唯一临时文件名。
        }
      }
    }
  }

  /// 存储 [source]，返回内容的 SHA-256 哈希。
  String storeFile(Uint8List source) {
    final hash = sha256.convert(source).toString();
    final file = File(_pathFor(hash));
    final tempDir = Directory(_tempDir)..createSync(recursive: true);
    file.parent.createSync(recursive: true);
    final temp = File(
      '${tempDir.path}/${DateTime.now().microsecondsSinceEpoch}-${_tempSeq++}.tmp',
    )..writeAsBytesSync(source, flush: true);
    try {
      if (file.existsSync() && file.lengthSync() == source.length) {
        temp.deleteSync();
      } else {
        if (file.existsSync()) {
          file.deleteSync();
        }
        temp.renameSync(file.path);
      }
    } catch (_) {
      if (temp.existsSync()) temp.deleteSync();
      rethrow;
    }
    return hash;
  }

  /// 返回 [hash] 对应的 blob 文件，不存在时返回 null。
  File? getFile(String hash) {
    final file = File(_pathFor(hash));
    return file.existsSync() ? file : null;
  }

  /// [hash] 对应的 blob 是否已存在。
  bool contains(String hash) => getFile(hash) != null;

  /// 删除 [hash] 对应的 blob（仅当存在时）。
  void delete(String hash) {
    getFile(hash)?.deleteSync();
  }

  /// [hash] 对应 blob 的字节数；不存在时返回 0。
  int sizeOf(String hash) {
    return getFile(hash)?.lengthSync() ?? 0;
  }

  /// 磁盘上 blob 的总数与总字节数（去重后的实际占用）。
  ({int count, int bytes}) get stats {
    final directory = Directory(_blobDir);
    if (!directory.existsSync()) {
      return (count: 0, bytes: 0);
    }
    var count = 0;
    var bytes = 0;
    for (final entity in directory.listSync()) {
      if (entity is! File || !entity.path.endsWith('.blob')) {
        continue;
      }
      count++;
      bytes += entity.lengthSync();
    }
    return (count: count, bytes: bytes);
  }
}

/// 一次流式写入的结果。
class StoredBlob {
  const StoredBlob({
    required this.hash,
    required this.size,
    required this.existed,
  });

  final String hash;
  final int size;

  /// 写入前目标哈希文件是否已经存在。
  final bool existed;
}

/// 流式上传内容与调用方声明的哈希/大小不一致。
class BlobVerificationException implements Exception {
  const BlobVerificationException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'BlobVerificationException($code: $message)';
}

class _DigestSink implements Sink<Digest> {
  Digest? digest;

  @override
  void add(Digest data) {
    digest = data;
  }

  @override
  void close() {}
}

/// 版本文件索引。
///
/// 一张 `files` 表记录 (version, path) -> blob_hash，这就是"某个版本有哪些
/// 内容"的答案来源。每个版本还可以创建一个 `version_<name>` 视图，
/// 查询时就像一张独立的表。
///
/// 同步模式（[SyncMode]，库里存 `SyncMode.index`：0 = must、1 = optional、
/// 2 = ignore）全部**只**存在这个库里，不再有内存副本：
///
/// - `files.sync_mode`：每个文件各自的模式，落库时就把规则/默认解析成确定值；
/// - `sync_settings.default_mode`：全局默认模式（单行表，id 恒为 1）；
/// - `sync_rules.name -> sync_mode`：按文件名匹配的规则，新行落库时套用。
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

  /// `sync_settings` / `sync_rules` 的进程内缓存。
  ///
  /// 批量落库（`copyFrom` 一个目录几百个文件）时，若每次 `addFile` 都查一遍
  /// 规则和默认值，会把库打成筛子；这里缓存一份，写操作时失效。
  bool _syncSettingsLoaded = false;
  Map<String, SyncMode> _syncRuleCache = const {};
  SyncMode _defaultModeCache = SyncMode.must;

  String get _databasePath => '$folderPath/indexer/indexer.db';

  String get _versionDataPath => '$folderPath/indexer/versions.json';

  /// 打开数据库（必要时创建 indexer 目录），并保证表结构是最新的。
  void open() {
    if (_opened) {
      return;
    }
    File(_databasePath).parent.createSync(recursive: true);
    _database = sqlite3.open(_databasePath);
    _opened = true;
    _ensureSchema();
    _loadVersionData();
  }

  /// 建表、建索引，补上老库缺的列，并把缺的同步模式物化出来。
  ///
  /// `CREATE TABLE IF NOT EXISTS` 对已存在的表什么都不做，所以
  /// `sync_mode` 需要单独用 `ALTER TABLE` 补，补完之后再把 NULL 一次性解析成
  /// 确定的模式（规则优先、否则默认），从此这一列不再有 NULL。
  void _ensureSchema() {
    _database
      ..execute('''
        CREATE TABLE IF NOT EXISTS files (
          version   TEXT NOT NULL,
          path      TEXT NOT NULL,
          blob_hash TEXT NOT NULL,
          sync_mode INTEGER,
          PRIMARY KEY (version, path)
        )
      ''')
      ..execute(
        'CREATE INDEX IF NOT EXISTS idx_files_blob ON files (blob_hash)',
      )
      ..execute('''
        CREATE TABLE IF NOT EXISTS sync_settings (
          id           INTEGER PRIMARY KEY CHECK (id = 1),
          default_mode INTEGER NOT NULL
        )
      ''')
      ..execute('''
        CREATE TABLE IF NOT EXISTS sync_rules (
          name      TEXT PRIMARY KEY,
          sync_mode INTEGER NOT NULL
        )
      ''')
      ..execute(
        'INSERT OR IGNORE INTO sync_settings (id, default_mode) VALUES (1, ?)',
        [SyncMode.must.index],
      );
    _syncSettingsLoaded = false;
    if (!_hasSyncModeColumn()) {
      _database.execute('ALTER TABLE files ADD COLUMN sync_mode INTEGER');
      _materializeSyncModes();
    }
  }

  /// `files` 表里是否已经有 `sync_mode` 列。
  bool _hasSyncModeColumn() {
    for (final column in _database.select('PRAGMA table_info(files)')) {
      if (column['name'] == _syncModeColumn) {
        return true;
      }
    }
    return false;
  }

  /// 把 `files.sync_mode` 还是 NULL 的行按「规则 -> 默认」解析成确定值。
  ///
  /// 只在补列那一次跑；之后的 `addFile` 已经在写入时就物化了。
  void _materializeSyncModes() {
    final rows = _database.select(
      'SELECT version, path FROM files WHERE $_syncModeColumn IS NULL',
    );
    if (rows.isEmpty) {
      return;
    }
    _syncSettingsLoaded = false;
    final rules = syncRules();
    final fallback = defaultSyncMode;
    _database.execute('BEGIN');
    try {
      for (final row in rows) {
        final path = row['path'] as String;
        _database.execute(
          'UPDATE files SET $_syncModeColumn = ? '
          'WHERE version = ? AND path = ?',
          [
            _encodeSyncMode(_matchRule(rules, path) ?? fallback),
            row['version'],
            path,
          ],
        );
      }
      _database.execute('COMMIT');
    } catch (_) {
      _database.execute('ROLLBACK');
      rethrow;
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

  /// 追加一个新版本节点，并把它挂到 [parentVersion] 下面。
  ///
  /// [parentVersion] 找不到（或没给）时挂到版本树末尾，和 `copyFrom` 追加
  /// 新版本的规则一致。只改内存里的版本树，落盘由调用方调 [saveVersionData]。
  VersionData addVersion({
    required String version,
    required String description,
    String? parentVersion,
    DateTime? timestamp,
  }) {
    final node = VersionData(
      version: version,
      description: description,
      timestamp: timestamp ?? DateTime.now(),
      childVersions: [],
    );
    VersionData? parent;
    for (final candidate in versionData) {
      if (candidate.version == parentVersion) {
        parent = candidate;
        break;
      }
    }
    if (parent == null && versionData.isNotEmpty) {
      parent = versionData.last;
    }
    parent?.childVersions.add(version);
    versionData.add(node);
    return node;
  }

  /// 把 [version] 记为当前版本并立即写盘。
  ///
  /// “当前版本”是客户端 `get_current_version` 拿到的值，改了就必须落盘，
  /// 否则下次启动读到的是 versions.json 里的旧值。
  void markCurrentVersion(String version) {
    currentVersion = version;
    saveVersionData();
  }

  /// 版本树里从 [version] 开始的那棵子树（含自身），按“父在前、子在后”排列。
  ///
  /// [version] 不在树里时返回空列表；`childVersions` 指向不存在版本时忽略那一项。
  /// 循环引用由去重挡住，不会无限递归。
  List<String> versionTreeOf(String version) {
    final byName = {for (final node in versionData) node.version: node};
    if (!byName.containsKey(version)) {
      return const [];
    }
    final result = <String>[];
    void visit(String name) {
      final node = byName[name];
      if (node == null || result.contains(name)) {
        return;
      }
      result.add(name);
      for (final child in node.childVersions) {
        visit(child);
      }
    }

    visit(version);
    return result;
  }

  /// 删除 [version] 以及版本树上从它派生出来的所有版本。
  ///
  /// - 索引行、版本节点和父节点里的引用一起清掉，并把版本树写回 versions.json；
  /// - 被删的版本里有当前运行版本时，退回它最近的存活祖先（没有祖先则退回最新版本），
  ///   保证客户端拿到的 `currentVersion` 永远指向一个存在的版本；
  /// - blob 是内容寻址、可能被其他版本共享的，这里不清理。
  ///
  /// 返回被删掉的版本名；[version] 不存在时返回空列表。
  List<String> deleteVersionTree(String version) {
    final deleted = versionTreeOf(version);
    if (deleted.isEmpty) {
      return const [];
    }
    final deletedSet = deleted.toSet();

    // 离被删子树最近的存活祖先（版本只存父 -> 子，得反着找）。
    String? parent;
    for (final node in versionData) {
      if (node.childVersions.contains(version)) {
        parent = node.version;
        break;
      }
    }

    for (final node in versionData) {
      node.childVersions.removeWhere(deletedSet.contains);
    }
    for (final name in deleted) {
      removeVersion(name);
      dropVersionView(name);
    }
    versionData.removeWhere((node) => deletedSet.contains(node.version));

    if (deletedSet.contains(currentVersion)) {
      currentVersion = parent ?? _latestVersionName(versionData) ?? '';
    }
    saveVersionData();
    return deleted;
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

  /// 建表并创建索引（幂等）。
  ///
  /// 表结构的实际保证在 [open] 里做，这里只为兼容旧调用点保留；
  /// 无论数据库文件是否已存在，`open` 都会补齐缺失的表/列。
  void init({bool alwaysCreate = false}) {
    open();
  }

  /// 在 [version] 中记录 [path] -> [blobHash]，已存在则更新。
  ///
  /// 同步模式在写入时就物化：新行取 [syncMode]，没给就按
  /// [resolveSyncMode]（规则 -> 默认）解析——所以库里不会留下"待定"的行。
  /// 已存在的行，[syncMode] 为 null 时**保持原样**：重新上传内容不应该顺手
  /// 把同步策略重置掉。
  void addFile(
    String version,
    String path,
    String blobHash, {
    SyncMode? syncMode,
  }) {
    open();
    final stored = _encodeSyncMode(syncMode ?? resolveSyncMode(path));
    _database.execute(
      'INSERT INTO files (version, path, blob_hash, $_syncModeColumn) '
      'VALUES (?, ?, ?, ?) '
      'ON CONFLICT(version, path) DO UPDATE SET '
      'blob_hash = excluded.blob_hash, '
      '$_syncModeColumn = COALESCE(?, files.$_syncModeColumn)',
      [version, path, blobHash, stored, _encodeSyncMode(syncMode)],
    );
  }

  /// 写入 [version] 中 [path] 的同步模式；该行不存在时返回 false（不新建行）。
  bool setSyncMode(String version, String path, SyncMode mode) {
    open();
    _database.execute(
      'UPDATE files SET $_syncModeColumn = ? WHERE version = ? AND path = ?',
      [_encodeSyncMode(mode), version, path],
    );
    return _database.updatedRows > 0;
  }

  /// 全局默认同步模式（`sync_settings` 表的唯一一行）。
  SyncMode get defaultSyncMode {
    open();
    _ensureSyncSettings();
    return _defaultModeCache;
  }

  /// 改写全局默认模式；只影响之后落库的行，已物化的行不动。
  void setDefaultSyncMode(SyncMode mode) {
    open();
    _database.execute(
      'INSERT INTO sync_settings (id, default_mode) VALUES (1, ?) '
      'ON CONFLICT(id) DO UPDATE SET default_mode = excluded.default_mode',
      [_encodeSyncMode(mode)],
    );
    _syncSettingsLoaded = false;
  }

  /// 按文件名匹配的同步模式规则：name -> mode，按写入顺序排列（先写先匹配）。
  Map<String, SyncMode> syncRules() {
    open();
    _ensureSyncSettings();
    return Map<String, SyncMode>.of(_syncRuleCache);
  }

  /// 新增或改写一条规则（同名覆盖）。
  void setSyncRule(String name, SyncMode mode) {
    open();
    _database.execute(
      'INSERT INTO sync_rules (name, $_syncModeColumn) VALUES (?, ?) '
      'ON CONFLICT(name) DO UPDATE SET '
      '$_syncModeColumn = excluded.$_syncModeColumn',
      [name, _encodeSyncMode(mode)],
    );
    _syncSettingsLoaded = false;
  }

  /// 删除一条规则；不存在时返回 false。
  bool removeSyncRule(String name) {
    open();
    _database.execute('DELETE FROM sync_rules WHERE name = ?', [name]);
    final removed = _database.updatedRows > 0;
    _syncSettingsLoaded = false;
    return removed;
  }

  /// [path] 落库时该用哪个模式：命中规则用规则，否则用默认模式。
  SyncMode resolveSyncMode(String path) {
    open();
    _ensureSyncSettings();
    return _matchRule(_syncRuleCache, path) ?? _defaultModeCache;
  }

  /// 按文件名匹配规则：只看路径末段，`contains` 语义（与历史行为一致）。
  static SyncMode? _matchRule(Map<String, SyncMode> rules, String path) {
    final name = path.split('/').last;
    for (final entry in rules.entries) {
      if (name.contains(entry.key)) {
        return entry.value;
      }
    }
    return null;
  }

  /// 载入并缓存 `sync_settings` 与 `sync_rules`。
  void _ensureSyncSettings() {
    if (_syncSettingsLoaded) {
      return;
    }
    final settings = _database.select(
      'SELECT default_mode FROM sync_settings WHERE id = 1',
    );
    _defaultModeCache = settings.isEmpty
        ? SyncMode.must
        : _decodeSyncMode(settings.first['default_mode']) ?? SyncMode.must;
    final rules = _database.select(
      'SELECT name, $_syncModeColumn FROM sync_rules ORDER BY rowid',
    );
    _syncRuleCache = {
      for (final row in rules)
        row['name'] as String:
            _decodeSyncMode(row[_syncModeColumn]) ?? _defaultModeCache,
    };
    _syncSettingsLoaded = true;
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

  /// [version] 中 [path] 的同步模式；该路径不在索引里时返回 null。
  SyncMode? syncModeOf(String version, String path) {
    open();
    final result = _database.select(
      'SELECT $_syncModeColumn FROM files WHERE version = ? AND path = ?',
      [version, path],
    );
    if (result.isEmpty) {
      return null;
    }
    return _decodeSyncMode(result.first[_syncModeColumn]) ?? defaultSyncMode;
  }

  /// [version] 全部文件的同步模式：path -> SyncMode。
  ///
  /// 一次查询拿全，列表接口按路径查表比逐个 [syncModeOf] 少一堆往返。
  Map<String, SyncMode> syncModes(String version) {
    open();
    _ensureSyncSettings();
    final result = _database.select(
      'SELECT path, $_syncModeColumn FROM files WHERE version = ?',
      [version],
    );
    return {
      for (final row in result)
        row['path'] as String:
            _decodeSyncMode(row[_syncModeColumn]) ?? _defaultModeCache,
    };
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
  /// 只复制索引行（含同步模式）；blob 因内容寻址天然共享，无需复制文件。
  void copyVersion(String fromVersion, String toVersion) {
    open();
    const columns = 'version, path, blob_hash, $_syncModeColumn';
    _database.execute(
      'INSERT OR REPLACE INTO files ($columns) '
      'SELECT ?, path, blob_hash, $_syncModeColumn '
      'FROM files WHERE version = ?',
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

  /// 同步模式列名（读写都走这一个常量，改名时只改这里）。
  static const String _syncModeColumn = 'sync_mode';

  /// 同步模式入库：直接用 [SyncMode.index]，即 0 = must、1 = optional、2 = ignore。
  static int? _encodeSyncMode(SyncMode? mode) => mode?.index;

  /// 出库：NULL 或越界值一律当成「没有记录」，由调用方给兜底值。
  static SyncMode? _decodeSyncMode(Object? value) {
    if (value is! int || value < 0 || value >= SyncMode.values.length) {
      return null;
    }
    return SyncMode.values[value];
  }

  /// 关闭数据库。
  void close() {
    if (_opened) {
      _database.close();
      _opened = false;
      _syncSettingsLoaded = false;
    }
  }
}
