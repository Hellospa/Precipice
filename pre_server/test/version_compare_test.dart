import 'dart:io';

import 'package:pre_server/version_compare.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('version_compare_test');
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  /// 把对比结果压成 `路径:操作` 列表，断言时比整份 JSON 好读。
  List<String> ops(CompareReport report) => [
    for (final change in report.operations)
      '${change.path}:${change.operation.name}',
  ];

  group('compareHashes', () {
    test('两边都空 → 完全一致', () {
      final report = compareHashes(
        baseHashs: {},
        targetHashs: {},
        version: 'v1',
      );

      expect(report.isIdentical, isTrue);
      expect(report.operations, isEmpty);
      expect(report.unchanged, 0);
    });

    test('目标有基线没有 → add；基线有目标没有 → delete；不同 → modify', () {
      final report = compareHashes(
        baseHashs: {'mods/a.jar': 'old', 'mods/gone.jar': 'x'},
        targetHashs: {'mods/a.jar': 'new', 'mods/b.jar': 'y'},
        version: 'v2',
        baseVersion: 'v1',
      );

      expect(ops(report), [
        'mods/a.jar:modify',
        'mods/b.jar:add',
        'mods/gone.jar:delete',
      ]);
      expect(report.addCount, 1);
      expect(report.modifyCount, 1);
      expect(report.deleteCount, 1);
      expect(report.isIdentical, isFalse);
    });

    test('哈希相同就算没变化（不比较时间戳/大小）', () {
      final report = compareHashes(
        baseHashs: {'mods/a.jar': 'same', 'mods/b.jar': 'same'},
        targetHashs: {'mods/a.jar': 'same', 'mods/b.jar': 'same'},
        version: 'v2',
      );

      expect(report.operations, isEmpty);
      expect(report.unchanged, 2);
    });

    test('add / modify 带上目标版本的 blob 哈希，delete 不带', () {
      final report = compareHashes(
        baseHashs: {'mods/a.jar': 'old', 'mods/gone.jar': 'x'},
        targetHashs: {'mods/a.jar': 'new', 'mods/b.jar': 'y'},
        version: 'v2',
      );

      final byPath = {
        for (final change in report.operations) 
          change.path: change
      };
      expect(byPath['mods/a.jar']!.blobHash, 'new');
      expect(byPath['mods/b.jar']!.blobHash, 'y');
      expect(byPath['mods/gone.jar']!.blobHash, isNull);
      expect(byPath['mods/gone.jar']!.toJson().containsKey(WireKey.blobHash), isFalse);
    });

    test('操作按路径排序，结果稳定', () {
      final report = compareHashes(
        baseHashs: {},
        targetHashs: {'mods/z.jar': '1', 'mods/a.jar': '2', 'mods/m.jar': '3'},
        version: 'v1',
      );

      expect(ops(report), [
        'mods/a.jar:add',
        'mods/m.jar:add',
        'mods/z.jar:add',
      ]);
    });

    test('ignore：两边都不动', () {
      final report = compareHashes(
        baseHashs: {'mods/a.jar': 'old'},
        targetHashs: {'mods/a.jar': 'new', 'mods/only-server.jar': 'y'},
        version: 'v2',
        targetSyncModes: {
          'mods/a.jar': SyncMode.ignore,
          'mods/only-server.jar': SyncMode.ignore,
        },
      );

      expect(report.operations, isEmpty);
      expect(report.ignored, 2);
      expect(report.unchanged, 0);
      expect(report.kept, 0);
    });

    test('optional：只补缺失，不覆盖、不删除', () {
      final report = compareHashes(
        baseHashs: {'mods/a.jar': 'old'},
        targetHashs: {'mods/a.jar': 'new', 'mods/only-server.jar': 'y'},
        version: 'v2',
        targetSyncModes: {
          'mods/a.jar': SyncMode.optional,
          'mods/only-server.jar': SyncMode.optional,
        },
      );

      expect(ops(report), ['mods/only-server.jar:add']);
      expect(report.kept, 1);
      expect(report.ignored, 0);
    });

    test('must：三种操作都出', () {
      final report = compareHashes(
        baseHashs: {'mods/a.jar': 'old', 'mods/only-client.jar': 'x'},
        targetHashs: {'mods/a.jar': 'new', 'mods/only-server.jar': 'y'},
        version: 'v2',
        targetSyncModes: {
          'mods/a.jar': SyncMode.must,
          'mods/only-server.jar': SyncMode.must,
        },
      );

      expect(ops(report), [
        'mods/a.jar:modify',
        'mods/only-client.jar:delete',
        'mods/only-server.jar:add',
      ]);
    });

    test('目标里没有行的路径用 fallbackMode 判断（默认 must → 删除）', () {
      final report = compareHashes(
        baseHashs: {'mods/only-client.jar': 'x'},
        targetHashs: {},
        version: 'v2',
      );
      expect(ops(report), ['mods/only-client.jar:delete']);

      final ignored = compareHashes(
        baseHashs: {'mods/only-client.jar': 'x'},
        targetHashs: {},
        version: 'v2',
        fallbackMode: SyncMode.ignore,
      );
      expect(ignored.operations, isEmpty);
      expect(ignored.ignored, 1);

      final kept = compareHashes(
        baseHashs: {'mods/only-client.jar': 'x'},
        targetHashs: {},
        version: 'v2',
        fallbackMode: SyncMode.optional,
      );
      expect(kept.operations, isEmpty);
      expect(kept.kept, 1);
    });

    test('toJson 形状：version / baseVersion / counts / operations', () {
      final report = compareHashes(
        baseHashs: {'mods/gone.jar': 'x'},
        targetHashs: {'mods/new.jar': 'y'},
        version: 'v2',
        baseVersion: 'v1',
        targetSyncModes: {'mods/new.jar': SyncMode.must},
      );

      final json = report.toJson();
      expect(json[WireKey.version], 'v2');
      expect(json[WireKey.baseVersion], 'v1');
      expect(json[WireKey.counts], {
        WireKey.countAdd: 1,
        WireKey.countModify: 0,
        WireKey.countDelete: 1,
        WireKey.unchanged: 0,
        WireKey.ignored: 0,
        WireKey.kept: 0,
      });
      expect(json[WireKey.operations], [
        {
          WireKey.path: 'mods/gone.jar',
          WireKey.operation: 'delete',
          WireKey.syncMode: 'must',
        },
        {
          WireKey.path: 'mods/new.jar',
          WireKey.operation: 'add',
          WireKey.syncMode: 'must',
          WireKey.blobHash: 'y',
        },
      ]);
    });

    test('没有 baseVersion 时 JSON 里不出现这个键（客户端哈希对比）', () {
      final report = compareHashes(
        baseHashs: {},
        targetHashs: {'mods/a.jar': 'h'},
        version: 'v1',
      );

      expect(report.toJson().containsKey(WireKey.baseVersion), isFalse);
    });
  });

  group('走索引库的两个入口', () {
    late IndexerDatabase indexer;

    setUp(() {
      indexer = IndexerDatabase(tempDir.path)
        ..init()
        ..addFile('v1', 'mods/keep.jar', 'h-keep')
        ..addFile('v1', 'mods/change.jar', 'h-old')
        ..addFile('v1', 'mods/gone.jar', 'h-gone')
        ..addFile('v2', 'mods/keep.jar', 'h-keep')
        ..addFile('v2', 'mods/change.jar', 'h-new')
        ..addFile('v2', 'mods/added.jar', 'h-added');
    });

    tearDown(() => indexer.close());

    test('compareVersions：v1 → v2 的操作清单', () {
      final report = compareVersions(
        indexer: indexer,
        version: 'v2',
        baseVersion: 'v1',
      );

      expect(report.baseVersion, 'v1');
      expect(ops(report), [
        'mods/added.jar:add',
        'mods/change.jar:modify',
        'mods/gone.jar:delete',
      ]);
      expect(report.unchanged, 1);
    });

    test('compareVersions 会带上索引里的 syncMode', () {
      indexer
        ..setSyncMode('v2', 'mods/change.jar', SyncMode.ignore)
        ..setSyncMode('v2', 'mods/added.jar', SyncMode.optional);

      final report = compareVersions(
        indexer: indexer,
        version: 'v2',
        baseVersion: 'v1',
      );

      expect(ops(report), [
        'mods/added.jar:add',
        'mods/gone.jar:delete',
      ]);
      expect(report.ignored, 1);
    });

    test('compareClientHashes：客户端哈希清单 vs 版本', () {
      final report = compareClientHashes(
        indexer: indexer,
        version: 'v2',
        clientHashs: {
          'mods/keep.jar': 'h-keep', // 一致
          'mods/change.jar': 'h-old', // 内容不同
          'mods/local-only.jar': 'h-local', // 服务端没有
        },
      );

      expect(report.baseVersion, isNull);
      expect(ops(report), [
        'mods/added.jar:add',
        'mods/change.jar:modify',
        'mods/local-only.jar:delete',
      ]);
      expect(report.unchanged, 1);
    });

    test('compareClientHashes：客户端独有的文件按默认模式删除', () {
      final report = compareClientHashes(
        indexer: indexer,
        version: 'v2',
        clientHashs: {'mods/local-only.jar': 'h-local'},
      );

      expect(ops(report).contains('mods/local-only.jar:delete'), isTrue);
      expect(indexer.defaultSyncMode, SyncMode.must);
    });

    test('compareClientHashes：客户端空清单 → 全部 add', () {
      final report = compareClientHashes(
        indexer: indexer,
        version: 'v2',
        clientHashs: {},
      );

      expect(ops(report), [
        'mods/added.jar:add',
        'mods/change.jar:add',
        'mods/keep.jar:add',
      ]);
      expect(report.addCount, 3);
    });

    test('默认模式是 ignore 时，客户端独有的文件不会被删', () {
      indexer.setDefaultSyncMode(SyncMode.ignore);

      final report = compareClientHashes(
        indexer: indexer,
        version: 'v2',
        clientHashs: {'mods/local-only.jar': 'h-local'},
      );

      expect(report.operations.where((c) => c.path == 'mods/local-only.jar'), isEmpty);
      expect(report.ignored, greaterThan(0));
    });
  });
}
