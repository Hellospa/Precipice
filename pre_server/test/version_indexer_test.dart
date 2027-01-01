import 'dart:io';
import 'dart:typed_data';

import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('version_indexer_test');
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('BlobStore', () {
    test('storeFile 返回哈希并落盘', () {
      final store = BlobStore(tempDir.path);
      final hash = store.storeFile(Uint8List.fromList([1, 2, 3]));

      expect(hash.length, 64);
      expect(store.contains(hash), isTrue);
      expect(store.getFile(hash), isNotNull);
    });

    test('相同内容去重，只落盘一份', () {
      final store = BlobStore(tempDir.path);
      final data = Uint8List.fromList(List.generate(100, (i) => i));

      final hash1 = store.storeFile(data);
      final hash2 = store.storeFile(Uint8List.fromList(data));

      expect(hash1, hash2);
      final blobFiles = Directory('${tempDir.path}/blob').listSync();
      expect(blobFiles.length, 1);
    });

    test('不同内容产生不同哈希', () {
      final store = BlobStore(tempDir.path);
      final hash1 = store.storeFile(Uint8List.fromList([1]));
      final hash2 = store.storeFile(Uint8List.fromList([2]));

      expect(hash1, isNot(hash2));
    });
  });

  group('IndexerDatabase', () {
    test('init 后可以增删查', () {
      final db = IndexerDatabase(tempDir.path)
        ..init()
        ..addFile('v1', 'mods/a.jar', 'abc');
      expect(db.getBlobHash('v1', 'mods/a.jar'), 'abc');
      expect(db.listFiles('v1'), {'mods/a.jar': 'abc'});

      db.removeFile('v1', 'mods/a.jar');
      expect(db.getBlobHash('v1', 'mods/a.jar'), isNull);
      db.close();
    });

    test('addFile 覆盖已存在的条目', () {
      final db = IndexerDatabase(tempDir.path)
        ..init()
        ..addFile('v1', 'mods/a.jar', 'hash1')
        ..addFile('v1', 'mods/a.jar', 'hash2');

      expect(db.getBlobHash('v1', 'mods/a.jar'), 'hash2');
      db.close();
    });

    test('copyVersion 复制快照，blob 文件不复制', () {
      final store = BlobStore(tempDir.path);
      final db = IndexerDatabase(tempDir.path)..init();
      final hash = store.storeFile(Uint8List.fromList([9, 9]));
      db
        ..addFile('v1', 'mods/a.jar', hash)
        ..copyVersion('v1', 'v2');
      expect(db.listFiles('v2'), {'mods/a.jar': hash});

      db.removeVersion('v1');
      expect(db.listFiles('v1'), isEmpty);
      expect(db.listFiles('v2'), {'mods/a.jar': hash});
      expect(Directory('${tempDir.path}/blob').listSync().length, 1);
      db.close();
    });

    test('versionsContaining 支持跨版本查询', () {
      final db = IndexerDatabase(tempDir.path)
        ..init()
        ..addFile('v1', 'config/x.toml', 'h1')
        ..addFile('v2', 'config/x.toml', 'h1')
        ..addFile('v2', 'mods/b.jar', 'h2');

      expect(db.versions(), containsAll(['v1', 'v2']));
      expect(db.versionsContaining('config/x.toml'), containsAll(['v1', 'v2']));
      expect(db.versionsContaining('mods/b.jar'), ['v2']);
      db.close();
    });

    test('每个版本有对应的视图，可像表一样查询', () {
      final db = IndexerDatabase(tempDir.path)
        ..init()
        ..addFile('v1.0', 'mods/a.jar', 'abc')
        ..createVersionView('v1.0');

      final viewName = IndexerDatabase.viewNameOf('v1.0');
      expect(viewName, 'version_v1_0');
      final rows = db.query('SELECT * FROM $viewName');
      expect(rows, [
        {'path': 'mods/a.jar', 'blob_hash': 'abc'},
      ]);

      db.dropVersionView('v1.0');
      expect(
        () => db.query('SELECT * FROM $viewName'),
        throwsA(isA<SqliteException>()),
      );
      db.close();
    });
  });

  group('IndexerDatabase.listDirectory', () {
    test('根目录只列直接子项，文件夹去重', () {
      final db = IndexerDatabase(tempDir.path)..init();
      db
        ..addFile('v1', 'mods/a.jar', 'h1')
        ..addFile('v1', 'mods/sub/b.jar', 'h2')
        ..addFile('v1', 'config/c.toml', 'h3');

      expect(db.listDirectory('v1', ''), [
        ('config', true),
        ('mods', true),
      ]);
      db.close();
    });

    test('子目录列出文件和文件夹', () {
      final db = IndexerDatabase(tempDir.path)..init();
      db
        ..addFile('v1', 'mods/a.jar', 'h1')
        ..addFile('v1', 'mods/sub/b.jar', 'h2');

      expect(db.listDirectory('v1', 'mods'), [
        ('sub', true),
        ('a.jar', false),
      ]);
      db.close();
    });

    test('不存在的目录返回空列表', () {
      final db = IndexerDatabase(tempDir.path)..init();
      db.addFile('v1', 'mods/a.jar', 'h1');

      expect(db.listDirectory('v1', 'config'), isEmpty);
      db.close();
    });
  });

  group('IndexerDatabase sync_mode 列', () {
    test('addFile 带 syncMode 时按 0/1/2 入库', () {
      final db = IndexerDatabase(tempDir.path)
        ..init()
        ..addFile('v1', 'mods/a.jar', 'h1', syncMode: SyncMode.must)
        ..addFile('v1', 'mods/b.jar', 'h2', syncMode: SyncMode.optional)
        ..addFile('v1', 'mods/c.jar', 'h3', syncMode: SyncMode.ignore);

      expect(db.syncModeOf('v1', 'mods/a.jar'), SyncMode.must);
      expect(db.syncModeOf('v1', 'mods/b.jar'), SyncMode.optional);
      expect(db.syncModeOf('v1', 'mods/c.jar'), SyncMode.ignore);
      expect(
        db.query('SELECT path, sync_mode FROM files ORDER BY path'),
        [
          {'path': 'mods/a.jar', 'sync_mode': 0},
          {'path': 'mods/b.jar', 'sync_mode': 1},
          {'path': 'mods/c.jar', 'sync_mode': 2},
        ],
      );
      db.close();
    });

    test('没给 syncMode 的新行按默认模式物化', () {
      final db = IndexerDatabase(tempDir.path)
        ..init()
        ..addFile('v1', 'mods/a.jar', 'h1');

      expect(db.syncModeOf('v1', 'mods/a.jar'), SyncMode.must);
      expect(
        db.query('SELECT sync_mode FROM files'),
        [
          {'sync_mode': 0},
        ],
      );
      expect(db.listFiles('v1'), {'mods/a.jar': 'h1'});
      db.close();
    });

    test('没给 syncMode 的新行按规则物化', () {
      final db = IndexerDatabase(tempDir.path)
        ..init()
        ..setSyncRule('a.jar', SyncMode.optional)
        ..addFile('v1', 'mods/a.jar', 'h1')
        ..addFile('v1', 'mods/b.jar', 'h2');

      expect(db.syncModeOf('v1', 'mods/a.jar'), SyncMode.optional);
      expect(db.syncModeOf('v1', 'mods/b.jar'), SyncMode.must);
      db.close();
    });

    test('默认模式存在库里，重新打开后还在，并影响新行', () {
      final db = IndexerDatabase(tempDir.path)
        ..init()
        ..setDefaultSyncMode(SyncMode.ignore)
        ..addFile('v1', 'mods/a.jar', 'h1');
      expect(db.syncModeOf('v1', 'mods/a.jar'), SyncMode.ignore);
      db.close();

      final reopened = IndexerDatabase(tempDir.path)..open();
      expect(reopened.defaultSyncMode, SyncMode.ignore);
      reopened.addFile('v1', 'mods/b.jar', 'h2');
      expect(reopened.syncModeOf('v1', 'mods/b.jar'), SyncMode.ignore);
      reopened.close();
    });

    test('规则可按名字增删，且记住写入顺序', () {
      final db = IndexerDatabase(tempDir.path)..init();
      db
        ..setSyncRule('optifine', SyncMode.ignore)
        ..setSyncRule('xaero', SyncMode.optional);

      expect(db.resolveSyncMode('mods/optifine-parallel.jar'), SyncMode.ignore);
      expect(db.resolveSyncMode('mods/xaero-minimap.jar'), SyncMode.optional);
      expect(db.resolveSyncMode('mods/create.jar'), SyncMode.must);
      expect(db.syncRules().keys, ['optifine', 'xaero']);

      db.setSyncRule('xaero', SyncMode.ignore);
      expect(db.resolveSyncMode('mods/xaero-minimap.jar'), SyncMode.ignore);
      expect(db.removeSyncRule('optifine'), isTrue);
      expect(db.removeSyncRule('nope'), isFalse);
      expect(db.resolveSyncMode('mods/optifine-parallel.jar'), SyncMode.must);
      db.close();
    });

    test('规则先写先匹配（同名片段时以先写入的为准）', () {
      final db = IndexerDatabase(tempDir.path)
        ..init()
        ..setSyncRule('a', SyncMode.ignore)
        ..setSyncRule('a.jar', SyncMode.optional);

      expect(db.resolveSyncMode('mods/a.jar'), SyncMode.ignore);
      db.close();
    });

    test('再次 addFile 不传 syncMode 时保留已有模式', () {
      final db = IndexerDatabase(tempDir.path)
        ..init()
        ..addFile('v1', 'mods/a.jar', 'h1', syncMode: SyncMode.ignore)
        ..addFile('v1', 'mods/a.jar', 'h2');

      expect(db.getBlobHash('v1', 'mods/a.jar'), 'h2');
      expect(db.syncModeOf('v1', 'mods/a.jar'), SyncMode.ignore);
      db.close();
    });

    test('再次 addFile 显式传 syncMode 时覆盖旧值', () {
      final db = IndexerDatabase(tempDir.path)
        ..init()
        ..addFile('v1', 'mods/a.jar', 'h1', syncMode: SyncMode.ignore)
        ..addFile('v1', 'mods/a.jar', 'h1', syncMode: SyncMode.optional);

      expect(db.syncModeOf('v1', 'mods/a.jar'), SyncMode.optional);
      db.close();
    });

    test('setSyncMode 只改已存在的行，不会凭空建行', () {
      final db = IndexerDatabase(tempDir.path)
        ..init()
        ..addFile('v1', 'mods/a.jar', 'h1');

      expect(db.setSyncMode('v1', 'mods/a.jar', SyncMode.ignore), isTrue);
      expect(db.syncModeOf('v1', 'mods/a.jar'), SyncMode.ignore);
      expect(db.setSyncMode('v1', 'mods/ghost.jar', SyncMode.ignore), isFalse);
      expect(db.listFiles('v1').keys, ['mods/a.jar']);
      db.close();
    });

    test('syncModes 返回整个版本的模式，且按版本隔离', () {
      final db = IndexerDatabase(tempDir.path)
        ..init()
        ..addFile('v1', 'mods/a.jar', 'h1', syncMode: SyncMode.optional)
        ..addFile('v1', 'mods/b.jar', 'h2')
        ..addFile('v2', 'mods/a.jar', 'h1', syncMode: SyncMode.ignore);

      expect(db.syncModes('v1'), {
        'mods/a.jar': SyncMode.optional,
        'mods/b.jar': SyncMode.must,
      });
      expect(db.syncModes('v2'), {'mods/a.jar': SyncMode.ignore});
      db.close();
    });

    test('copyVersion 连 sync_mode 一起复制', () {
      final db = IndexerDatabase(tempDir.path)
        ..init()
        ..addFile('v1', 'mods/a.jar', 'h1', syncMode: SyncMode.optional)
        ..addFile('v1', 'mods/b.jar', 'h2')
        ..copyVersion('v1', 'v2');

      expect(db.syncModes('v2'), {
        'mods/a.jar': SyncMode.optional,
        'mods/b.jar': SyncMode.must,
      });
      db.close();
    });

    test('删除行时 sync_mode 跟着消失', () {
      final db = IndexerDatabase(tempDir.path)
        ..init()
        ..addFile('v1', 'mods/a.jar', 'h1', syncMode: SyncMode.ignore)
        ..addFile('v1', 'mods/sub/b.jar', 'h2', syncMode: SyncMode.ignore);

      db
        ..removeFile('v1', 'mods/a.jar')
        ..removeFilesUnder('v1', 'mods/sub');

      expect(db.syncModeOf('v1', 'mods/a.jar'), isNull);
      expect(db.syncModeOf('v1', 'mods/sub/b.jar'), isNull);
      db.close();
    });

    test('老库（没有 sync_mode 列）打开时自动补列并物化模式', () {
      final legacyDir = Directory('${tempDir.path}/indexer')
        ..createSync(recursive: true);
      final legacy = sqlite3.open('${legacyDir.path}/indexer.db');
      legacy
        ..execute('''
          CREATE TABLE files (
            version   TEXT NOT NULL,
            path      TEXT NOT NULL,
            blob_hash TEXT NOT NULL,
            PRIMARY KEY (version, path)
          )
        ''')
        ..execute('CREATE INDEX idx_files_blob ON files (blob_hash)')
        ..execute(
          'INSERT INTO files (version, path, blob_hash) '
          "VALUES ('v1', 'mods/a.jar', 'h1')",
        )
        ..close();

      final db = IndexerDatabase(tempDir.path)..init();
      expect(db.getBlobHash('v1', 'mods/a.jar'), 'h1');
      expect(db.syncModeOf('v1', 'mods/a.jar'), SyncMode.must);
      expect(
        db.query('SELECT COUNT(*) AS n FROM files WHERE sync_mode IS NULL'),
        [
          {'n': 0},
        ],
      );
      expect(db.setSyncMode('v1', 'mods/a.jar', SyncMode.optional), isTrue);
      expect(db.syncModeOf('v1', 'mods/a.jar'), SyncMode.optional);
      db.close();
    });
  });

  group('IndexerDatabase 版本树记录（versions.json）', () {
    /// versions.json 必须落在索引自己的目录里，不能写死 `base/`。
    File versionFile() => File('${tempDir.path}/indexer/versions.json');

    test('saveVersionData 写 {versions, current}，重新打开后原样读回', () {
      final db = IndexerDatabase(tempDir.path)..init();
      db
        ..versionData = [
          VersionData(
            version: 'v1',
            description: 'first',
            childVersions: ['v2'],
            timestamp: DateTime(2026, 1),
          ),
          VersionData(
            version: 'v2',
            description: 'second',
            childVersions: [],
            timestamp: DateTime(2026, 2),
          ),
        ]
        ..currentVersion = 'v2'
        ..saveVersionData()
        ..close();

      expect(versionFile().existsSync(), isTrue);

      final reopened = IndexerDatabase(tempDir.path)..open();
      expect(reopened.currentVersion, 'v2');
      expect(reopened.versionData.map((v) => v.version), ['v1', 'v2']);
      expect(reopened.versionData.first.childVersions, ['v2']);
      reopened.close();
    });

    test('老版本写下的裸数组也能读，current 退回时间最新的版本', () {
      // 以前的关闭钩子直接把 versionData 当数组写盘，没有 current 字段。
      versionFile()
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          '[{"version":"old","description":"","childVersions":[],'
          '"timestamp":"2026-01-01T00:00:00.000"},'
          '{"version":"newer","description":"","childVersions":[],'
          '"timestamp":"2026-03-01T00:00:00.000"}]',
        );

      final db = IndexerDatabase(tempDir.path)..open();
      expect(db.versionData.map((v) => v.version), ['old', 'newer']);
      expect(db.currentVersion, 'newer');
      db.close();
    });

    test('current 为空时退回时间最新的版本，不会让客户端拿到空版本号', () {
      versionFile()
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          '{"versions":[{"version":"a","description":"","childVersions":[],'
          '"timestamp":"2026-01-01T00:00:00.000"},'
          '{"version":"b","description":"","childVersions":[],'
          '"timestamp":"2026-05-01T00:00:00.000"}],"current":""}',
        );

      final db = IndexerDatabase(tempDir.path)..open();
      expect(db.currentVersion, 'b');
      db.close();
    });

    test('没有版本记录时 current 保持空串', () {
      versionFile()
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('{"versions":[],"current":""}');

      final db = IndexerDatabase(tempDir.path)..open();
      expect(db.versionData, isEmpty);
      expect(db.currentVersion, '');
      db.close();
    });

    test('版本元数据以 SQLite 为准，versions.json 只是原子导出', () {
      final db = IndexerDatabase(tempDir.path)..init();
      db
        ..versionData = [
          VersionData(
            version: 'id-1',
            name: '发布版',
            description: 'first',
            childVersions: ['id-2'],
            timestamp: DateTime(2026, 1),
          ),
          VersionData(
            version: 'id-2',
            name: '热修复',
            description: 'second',
            childVersions: [],
            timestamp: DateTime(2026, 2),
          ),
        ]
        ..currentVersion = 'id-2'
        ..saveVersionData();

      // 数据库里有权威快照。
      expect(
        db.query('SELECT COUNT(*) AS n FROM version_meta WHERE id = 1'),
        [
          {'n': 1},
        ],
      );

      // 即使导出的 JSON 损坏，重新打开仍从数据库恢复完整版本树。
      versionFile().writeAsStringSync('{broken');
      db.close();

      final reopened = IndexerDatabase(tempDir.path)..open();
      expect(reopened.currentVersion, 'id-2');
      expect(reopened.versionData.map((v) => v.version), ['id-1', 'id-2']);
      expect(reopened.versionData.map((v) => v.name), ['发布版', '热修复']);
      expect(reopened.versionData.first.childVersions, ['id-2']);
      reopened.close();
    });

    test('改名只改 name：ID 与父子关系不变，重开后仍是新名字', () {
      final db = IndexerDatabase(tempDir.path)..init();
      db
        ..versionData = [
          VersionData(
            version: 'v1',
            name: '旧名字',
            description: '',
            childVersions: ['v2'],
            timestamp: DateTime(2026, 1),
          ),
          VersionData(
            version: 'v2',
            name: 'v2',
            description: '',
            childVersions: [],
            timestamp: DateTime(2026, 2),
          ),
        ]
        ..currentVersion = 'v2'
        ..saveVersionData();

      expect(db.renameVersion('v1', '新名字'), isTrue);
      expect(db.findVersion('v1')!.name, '新名字');
      expect(db.findVersionByName('新名字')!.version, 'v1');
      expect(db.findVersionByName('旧名字'), isNull);
      expect(db.versionData.first.childVersions, ['v2']);
      expect(db.currentVersion, 'v2');
      db.close();

      final reopened = IndexerDatabase(tempDir.path)..open();
      expect(reopened.findVersion('v1')!.name, '新名字');
      reopened.close();
    });

    test('旧 versions.json 迁移后写入 version_meta，并给老版本补 name=旧名字', () {
      versionFile()
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          '{"versions":[{"version":"old","description":"","childVersions":[],'
          '"timestamp":"2026-01-01T00:00:00.000"}],"current":"old"}',
        );

      final db = IndexerDatabase(tempDir.path)..open();
      expect(db.versionData.single.version, 'old');
      expect(db.versionData.single.name, 'old');
      expect(
        db.query('SELECT COUNT(*) AS n FROM version_meta WHERE id = 1'),
        [
          {'n': 1},
        ],
      );
      db.close();
    });
  });
}
