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
            timestamp: DateTime(2026, 1, 1),
          ),
          VersionData(
            version: 'v2',
            description: 'second',
            childVersions: [],
            timestamp: DateTime(2026, 2, 1),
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
  });
}
