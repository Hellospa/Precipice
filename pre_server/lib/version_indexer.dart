import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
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
        // 刷新修改时间：让 GC 宽限期知道这份内容刚刚被使用过。
        destination.setLastModifiedSync(DateTime.now());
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
          if (destination.existsSync() && destination.lengthSync() == size) {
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
        file.setLastModifiedSync(DateTime.now());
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

  /// 标记-清除垃圾回收：删除不在 [referencedHashes] 里、且修改时间早于
  /// `now - grace` 的 `.blob` 文件。
  ///
  /// 宽限期用来保护"已上传但尚未被任何版本/缓冲区引用"的 blob：上传接口与
  /// 版本发布不在同一个事务里，刚上传的内容可能还在等待任务提交或发布。
  /// 只按引用集合立即删除会把这些在途上传误删。
  GcResult collectGarbage({
    required Set<String> referencedHashes,
    Duration grace = const Duration(hours: 24),
    DateTime? now,
    bool dryRun = false,
  }) {
    final directory = Directory(_blobDir);
    if (!directory.existsSync()) {
      return const GcResult(
        scanned: 0,
        kept: 0,
        skippedByGrace: 0,
        deleted: 0,
        freedBytes: 0,
      );
    }
    final cutoff = (now ?? DateTime.now()).subtract(grace);
    var scanned = 0;
    var kept = 0;
    var skippedByGrace = 0;
    var deleted = 0;
    var freedBytes = 0;
    for (final entity in directory.listSync()) {
      if (entity is! File || !entity.path.endsWith('.blob')) {
        continue;
      }
      scanned++;
      final name = entity.uri.pathSegments.last;
      final hash = name.substring(0, name.length - '.blob'.length);
      if (referencedHashes.contains(hash)) {
        kept++;
        continue;
      }
      final stat = entity.statSync();
      if (stat.modified.isAfter(cutoff)) {
        skippedByGrace++;
        continue;
      }
      if (!dryRun) {
        try {
          entity.deleteSync();
        } on FileSystemException {
          // 文件正被下载/上传占用（Windows 上常见）：本次跳过，下次再回收。
          continue;
        }
      }
      deleted++;
      freedBytes += stat.size;
    }
    return GcResult(
      scanned: scanned,
      kept: kept,
      skippedByGrace: skippedByGrace,
      deleted: deleted,
      freedBytes: freedBytes,
    );
  }
}

/// 一次标记-清除垃圾回收的统计。
class GcResult {
  const GcResult({
    required this.scanned,
    required this.kept,
    required this.skippedByGrace,
    required this.deleted,
    required this.freedBytes,
  });

  /// 扫描到的 `.blob` 总数。
  final int scanned;

  /// 仍被引用的 blob 数。
  final int kept;

  /// 无引用但还在宽限期内、本次跳过的 blob 数。
  final int skippedByGrace;

  /// 本次删除的 blob 数。
  final int deleted;

  /// 本次释放的字节数。
  final int freedBytes;

  Map<String, dynamic> toJson() => {
    'scanned': scanned,
    'kept': kept,
    'skipped': skippedByGrace,
    'deleted': deleted,
    'freedBytes': freedBytes,
  };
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

  /// 当前运行版本的 **ID**（不是显示名），通常是最新的版本。
  String currentVersion = '';

  /// 版本树的内存缓存，内容与数据库里的 `version_meta` 快照保持一致。
  ///
  /// `VersionData.version` 是不可变 ID，`VersionData.name` 是可改的显示名。
  List<VersionData> versionData = [];

  int _transactionDepth = 0;
  int _savepointSeq = 0;
  final List<void Function()> _afterCommit = [];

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

  /// 底层 SQLite 连接。供 [BufferStore] 在同一连接/事务里读写缓冲区。
  Database get database {
    open();
    return _database;
  }

  /// 当前是否处在一个数据库事务里。
  bool get inTransaction => _transactionDepth > 0;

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
        CREATE TABLE IF NOT EXISTS version_meta (
          id      INTEGER PRIMARY KEY CHECK (id = 1),
          payload TEXT NOT NULL
        )
      ''')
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

  /// 加载版本树记录。
  ///
  /// 权威来源是 SQLite 的 `version_meta` 单行快照（与 `files` 行、缓冲区清理
  /// 在同一个事务里提交）。表里还没有记录时，从旧的
  /// `<folderPath>/indexer/versions.json` 迁移一次并写回数据库。
  ///
  /// 兼容两种历史 JSON：`{"versions": [...], "current": "..."}` 和老版本关闭
  /// 钩子写下的裸数组。current 缺失/为空时退回“时间最新的版本”。
  void _loadVersionData() {
    final rows = _database.select(
      'SELECT payload FROM version_meta WHERE id = 1',
    );
    if (rows.isNotEmpty) {
      try {
        _applyVersionPayload(rows.first['payload'] as String);
        return;
      } catch (_) {
        // 数据库里的元数据损坏时继续尝试 JSON 备份；两者都坏才退回空。
      }
    }
    final file = File(_versionDataPath);
    if (!file.existsSync()) {
      versionData = [];
      currentVersion = '';
      return;
    }
    try {
      _applyVersionPayload(file.readAsStringSync());
      // 把旧的 versions.json 迁移进数据库，从此以数据库为准。
      _database.execute(
        'INSERT INTO version_meta (id, payload) VALUES (1, ?) '
        'ON CONFLICT(id) DO UPDATE SET payload = excluded.payload',
        [_encodeVersionPayload()],
      );
    } catch (_) {
      // 版本树数据损坏时不阻塞启动，后续 copyFrom 会重建内存记录。
      versionData = [];
      currentVersion = '';
    }
  }

  /// 解析版本树 JSON（新的对象形状或老的裸数组）到内存。
  void _applyVersionPayload(String raw) {
    final decoded = jsonDecode(raw);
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
  }

  String _encodeVersionPayload() {
    return jsonEncode({
      'versions': [for (final version in versionData) version.toJson()],
      'current': currentVersion,
    });
  }

  /// 把内存里的版本树写入 `version_meta`（调用方负责事务）。
  void _persistVersionMetadataInTransaction() {
    _database.execute(
      'INSERT INTO version_meta (id, payload) VALUES (1, ?) '
      'ON CONFLICT(id) DO UPDATE SET payload = excluded.payload',
      [_encodeVersionPayload()],
    );
  }

  /// 原子写 `<folderPath>/indexer/versions.json`（只作为导出/备份）。
  void _writeVersionFileAtomic() {
    final file = File(_versionDataPath);
    file.parent.createSync(recursive: true);
    final temp = File('${file.path}.tmp-${pid}-${_savepointSeq++}');
    try {
      final handle = temp.openSync(mode: FileMode.write);
      try {
        handle.writeStringSync(_encodeVersionPayload());
        handle.flushSync();
      } finally {
        handle.closeSync();
      }
      // 同目录 rename：Windows 上覆盖已有文件也是原子替换（MoveFileEx）。
      temp.renameSync(file.path);
    } catch (_) {
      if (temp.existsSync()) {
        try {
          temp.deleteSync();
        } catch (_) {
          // 清理临时文件失败不影响已提交的数据库状态。
        }
      }
      rethrow;
    }
  }

  void _deferAfterCommit(void Function() action) {
    if (_transactionDepth > 0) {
      _afterCommit.add(action);
    } else {
      action();
    }
  }

  /// 在事务里执行 [action]。嵌套调用使用 SAVEPOINT；最外层提交后执行
  /// 延后的收尾动作（如原子导出 versions.json），失败则整体回滚。
  T transaction<T>(T Function() action) {
    open();
    if (_transactionDepth > 0) {
      final savepoint = 'sp_${_savepointSeq++}';
      _database.execute('SAVEPOINT $savepoint');
      final pendingBefore = _afterCommit.length;
      _transactionDepth++;
      try {
        final result = action();
        _database.execute('RELEASE $savepoint');
        _transactionDepth--;
        return result;
      } catch (_) {
        _database.execute('ROLLBACK TO $savepoint');
        _database.execute('RELEASE $savepoint');
        _transactionDepth--;
        if (_afterCommit.length > pendingBefore) {
          _afterCommit.removeRange(pendingBefore, _afterCommit.length);
        }
        rethrow;
      }
    }
    _database.execute('BEGIN IMMEDIATE');
    _transactionDepth = 1;
    try {
      final result = action();
      _database.execute('COMMIT');
      _transactionDepth = 0;
      final callbacks = List<void Function()>.of(_afterCommit);
      _afterCommit.clear();
      for (final callback in callbacks) {
        try {
          callback();
        } catch (error) {
          // 数据库已经提交成功，导出文件失败不能反过来让调用方回滚内存。
          stderr.writeln('version metadata export after commit failed: $error');
        }
      }
      return result;
    } catch (_) {
      _database.execute('ROLLBACK');
      _transactionDepth = 0;
      _afterCommit.clear();
      rethrow;
    }
  }

  /// 持久化版本树：写 `version_meta` 并原子导出 versions.json。
  ///
  /// 数据库是权威来源；versions.json 只是给人和离线工具看的备份。
  void saveVersionData() {
    open();
    transaction(() {
      _persistVersionMetadataInTransaction();
      _deferAfterCommit(_writeVersionFileAtomic);
    });
  }

  /// 内存版本树快照（发布/删除/改名失败时回滚内存用）。
  ({List<VersionData> versions, String current}) snapshotVersionState() {
    return (
      versions: [
        for (final node in versionData)
          VersionData(
            version: node.version,
            name: node.name,
            description: node.description,
            childVersions: List<String>.of(node.childVersions),
            timestamp: node.timestamp,
          ),
      ],
      current: currentVersion,
    );
  }

  /// 恢复 [snapshotVersionState] 得到的快照。
  void restoreVersionState(({List<VersionData> versions, String current}) s) {
    versionData = s.versions;
    currentVersion = s.current;
  }

  /// 追加一个新版本节点，并把它挂到 [parentVersion] 下面。
  ///
  /// [parentVersion] 找不到（或没给）时挂到版本树末尾，和 `copyFrom` 追加
  /// 新版本的规则一致。只改内存里的版本树，落盘由调用方调 [saveVersionData]。
  VersionData addVersion({
    required String version,
    required String description,
    String? name,
    String? parentVersion,
    DateTime? timestamp,
  }) {
    final node = VersionData(
      version: version,
      name: name ?? version,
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

  /// 按 ID 找版本节点。
  VersionData? findVersion(String id) {
    for (final node in versionData) {
      if (node.version == id) {
        return node;
      }
    }
    return null;
  }

  /// 按显示名找版本节点（兼容老客户端把版本名当标识传进来的情况）。
  VersionData? findVersionByName(String name) {
    for (final node in versionData) {
      if (node.name == name) {
        return node;
      }
    }
    return null;
  }

  /// 版本 ID 对应的显示名；不存在时返回 null。
  String? versionNameOf(String id) => findVersion(id)?.name;

  /// 当前运行版本的显示名。
  String get currentVersionName => versionNameOf(currentVersion) ?? '';

  /// 生成一个尚未使用的版本 ID。
  ///
  /// ID 与显示名彻底解耦：时间戳保证大致有序，随机后缀避免同微秒碰撞和
  /// 时钟回拨时撞到旧版本。老版本迁移时 ID 直接沿用旧版本名。
  String newVersionId() {
    open();
    final random = Random.secure();
    while (true) {
      final stamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
      final suffix = random.nextInt(1 << 20).toRadixString(36).padLeft(4, '0');
      final id = 'v${stamp}_$suffix';
      if (findVersion(id) != null) {
        continue;
      }
      final inFiles = _database.select(
        'SELECT 1 FROM files WHERE version = ? LIMIT 1',
        [id],
      );
      if (inFiles.isEmpty) {
        return id;
      }
    }
  }

  /// 生成不与现有显示名冲突的新名称；[base] 被占用时追加 `-2`、`-3`…
  String newVersionName(String base) {
    var candidate = base;
    var suffix = 2;
    while (versionData.any((node) => node.name == candidate)) {
      candidate = '$base-$suffix';
      suffix++;
    }
    return candidate;
  }

  /// 只改 [version]（ID）对应的显示名，返回是否找到该版本。
  ///
  /// 版本 ID、父子关系、文件索引、缓冲区和任务参数都不变——这正是引入
  /// 稳定 ID 的意义。改名与元数据持久化在同一个事务里完成。
  bool renameVersion(String version, String newName) {
    open();
    final node = findVersion(version);
    if (node == null) {
      return false;
    }
    final snapshot = snapshotVersionState();
    try {
      transaction(() {
        node.name = newName;
        saveVersionData();
      });
      return true;
    } catch (_) {
      restoreVersionState(snapshot);
      rethrow;
    }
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
  /// - 索引行、版本节点和父节点里的引用在同一个事务里清掉；
  /// - 被删的版本里有当前运行版本时，退回它最近的存活祖先（没有祖先则退回最新版本），
  ///   保证客户端拿到的 `currentVersion` 永远指向一个存在的版本；
  /// - blob 是内容寻址、可能被其他版本共享的，这里不清理。
  ///
  /// 返回被删掉的版本 ID；[version] 不存在时返回空列表。
  List<String> deleteVersionTree(String version) {
    final deleted = versionTreeOf(version);
    if (deleted.isEmpty) {
      return const [];
    }
    final deletedSet = deleted.toSet();
    final snapshot = snapshotVersionState();
    try {
      transaction(() {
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
        for (final id in deleted) {
          removeVersion(id);
          dropVersionView(id);
        }
        versionData.removeWhere((node) => deletedSet.contains(node.version));

        if (deletedSet.contains(currentVersion)) {
          currentVersion = parent ?? _latestVersionName(versionData) ?? '';
        }
        saveVersionData();
      });
      return deleted;
    } catch (_) {
      restoreVersionState(snapshot);
      rethrow;
    }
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
      r"DELETE FROM files WHERE version = ? AND path LIKE ? ESCAPE '\'",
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

  /// 在 [version] 中按文件名搜索 [query]（不区分大小写的包含匹配）。
  ///
  /// [directory] 是当前目录，[scope] 决定搜索范围：
  ///
  /// - [FileSearchScope.global]：整个版本（忽略 [directory]）；
  /// - [FileSearchScope.current]：只搜 [directory] 这一层的直接文件；
  /// - [FileSearchScope.subtree]：[directory] 及其所有子目录。
  ///
  /// 只返回文件（目录不单独入库），结果为完整虚拟路径，按路径排序。
  /// 空关键字没有意义，直接返回空列表；[query] 首尾空白会被忽略。
  List<String> searchFiles(
    String version,
    String query, {
    required String directory,
    required FileSearchScope scope,
  }) {
    open();
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) {
      return const [];
    }
    final prefix = directory.isEmpty ? '' : '$directory/';
    final result = <String>[];
    for (final path in listFiles(version).keys) {
      if (scope != FileSearchScope.global) {
        if (!path.startsWith(prefix)) {
          continue;
        }
        if (scope == FileSearchScope.current &&
            path.substring(prefix.length).contains('/')) {
          continue;
        }
      }
      final name = path.substring(path.lastIndexOf('/') + 1);
      if (name.toLowerCase().contains(needle)) {
        result.add(path);
      }
    }
    result.sort();
    return result;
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

  /// 版本树里所有保留版本当前引用的 blob 哈希（GC 的 mark 集合）。
  ///
  /// 只统计 `files` 里属于 [versionData] 中版本的条目；发布失败/崩溃可能
  /// 留下不属于任何版本节点的孤儿索引行，它们不应让 blob 永久存活。
  Set<String> referencedBlobHashes() {
    open();
    final ids = {for (final node in versionData) node.version};
    if (ids.isEmpty) {
      return const {};
    }
    final result = _database.select(
      'SELECT DISTINCT version, blob_hash FROM files',
    );
    return {
      for (final row in result)
        if (ids.contains(row['version'])) row['blob_hash'] as String,
    };
  }

  /// 删除 `files` 中不属于版本树任何节点的孤儿索引行（GC 前清理）。
  ///
  /// 版本树为空时直接返回 0：宁可不清理，也不能在元数据异常时误删全部索引。
  int removeOrphanVersionRows() {
    open();
    final ids = {for (final node in versionData) node.version};
    if (ids.isEmpty) {
      return 0;
    }
    final placeholders = List.filled(ids.length, '?').join(',');
    _database.execute(
      'DELETE FROM files WHERE version NOT IN ($placeholders)',
      ids.toList(),
    );
    return _database.updatedRows;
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
