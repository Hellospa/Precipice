import 'dart:convert';
import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';
import 'package:test/test.dart';

import '../routes/api/version.dart' as version_route;
import '../routes/download/compare.dart' as compare_route;

class _MockRequestContext extends Mock implements RequestContext {}

class _MockRequest extends Mock implements Request {}

void main() {
  late Directory tempDir;
  late ServerContext serverContext;
  late IndexerDatabase indexer;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('compare_route_test');
    indexer = IndexerDatabase(tempDir.path)..init();
    serverContext = ServerContext()
      ..config = {}
      ..addData('indexer', indexer);
  });

  tearDown(() {
    indexer.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  RequestContext context(Map<String, dynamic> body, {String raw = ''}) {
    final request = _MockRequest();
    when(() => request.method).thenReturn(HttpMethod.post);
    when(
      () => request.body(),
    ).thenAnswer((_) async => raw.isEmpty ? jsonEncode(body) : raw);
    when(
      () => request.uri,
    ).thenReturn(Uri.parse('http://localhost/download/compare'));

    final ctx = _MockRequestContext();
    when(() => ctx.read<ServerContext>()).thenReturn(serverContext);
    when(() => ctx.request).thenReturn(request);
    return ctx;
  }

  Future<Map<String, dynamic>> dataOf(Response response) async {
    final body = jsonDecode(await response.body()) as Map<String, dynamic>;
    expect(body[WireKey.ok], isTrue, reason: '$body');
    return body[WireKey.data] as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> errorOf(Response response) async {
    final body = jsonDecode(await response.body()) as Map<String, dynamic>;
    expect(body[WireKey.ok], isFalse, reason: '$body');
    return body[WireKey.error] as Map<String, dynamic>;
  }

  List<String> opsOf(Map<String, dynamic> data) => [
    for (final item in data[WireKey.operations] as List<dynamic>)
      '${(item as Map)[WireKey.path]}:${item[WireKey.operation]}',
  ];

  void seed() {
    indexer
      ..currentVersion = 'v2'
      ..addFile('v1', 'mods/keep.jar', 'h-keep')
      ..addFile('v1', 'mods/change.jar', 'h-old')
      ..addFile('v1', 'mods/gone.jar', 'h-gone')
      ..addFile('v2', 'mods/keep.jar', 'h-keep')
      ..addFile('v2', 'mods/change.jar', 'h-new')
      ..addFile('v2', 'mods/added.jar', 'h-added');
  }

  group('/download/compare', () {
    test('列出 add / modify / delete 三种操作与计数', () async {
      seed();

      final response = await compare_route.onRequest(
        context({
          WireKey.command: WireCommand.downloadCompare,
          WireKey.version: 'v2',
          WireKey.clientHashs: {
            'mods/keep.jar': 'h-keep',
            'mods/change.jar': 'h-old',
            'mods/gone.jar': 'h-gone',
          },
        }),
      );

      expect(response.statusCode, HttpStatus.ok);
      final data = await dataOf(response);
      expect(data[WireKey.version], 'v2');
      expect(opsOf(data), [
        'mods/added.jar:add',
        'mods/change.jar:modify',
        'mods/gone.jar:delete',
      ]);
      expect(data[WireKey.counts], {
        WireKey.countAdd: 1,
        WireKey.countModify: 1,
        WireKey.countDelete: 1,
        WireKey.unchanged: 1,
        WireKey.ignored: 0,
        WireKey.kept: 0,
      });
      expect(data.containsKey(WireKey.baseVersion), isFalse);
    });

    test('没给版本时用 currentVersion', () async {
      seed();

      final response = await compare_route.onRequest(
        context({
          WireKey.command: WireCommand.downloadCompare,
          WireKey.clientHashs: {'mods/keep.jar': 'h-keep'},
        }),
      );

      final data = await dataOf(response);
      expect(data[WireKey.version], 'v2');
    });

    test('空 clientHashs → 全部 add', () async {
      seed();

      final response = await compare_route.onRequest(
        context({
          WireKey.command: WireCommand.downloadCompare,
          WireKey.version: 'v2',
          WireKey.clientHashs: <String, String>{},
        }),
      );

      expect((await dataOf(response))[WireKey.counts], {
        WireKey.countAdd: 3,
        WireKey.countModify: 0,
        WireKey.countDelete: 0,
        WireKey.unchanged: 0,
        WireKey.ignored: 0,
        WireKey.kept: 0,
      });
    });

    test('哈希大小写/空白不影响判断', () async {
      seed();

      final response = await compare_route.onRequest(
        context({
          WireKey.command: WireCommand.downloadCompare,
          WireKey.version: 'v2',
          WireKey.clientHashs: {
            'mods/keep.jar': ' H-KEEP ',
            'mods/change.jar': 'H-NEW',
          },
        }),
      );

      // change.jar 转小写后与索引里的 h-new 相同 → 只有 added.jar 要新增
      final data = await dataOf(response);
      expect(opsOf(data), ['mods/added.jar:add']);
      expect((data[WireKey.counts] as Map)[WireKey.unchanged], 2);
    });

    test('索引里的 syncMode 生效（ignore / optional 都不动）', () async {
      seed();
      indexer
        ..setSyncMode('v2', 'mods/added.jar', SyncMode.ignore)
        ..setSyncMode('v2', 'mods/change.jar', SyncMode.optional);

      final response = await compare_route.onRequest(
        context({
          WireKey.command: WireCommand.downloadCompare,
          WireKey.version: 'v2',
          WireKey.clientHashs: {'mods/change.jar': 'h-old'},
        }),
      );

      // added.jar 被 ignore；change.jar 是 optional 且内容不同 → 保留客户端那份。
      // 只剩 keep.jar 是 must 且客户端没有 → 新增。
      final data = await dataOf(response);
      expect(opsOf(data), ['mods/keep.jar:add']);
      expect(data[WireKey.counts], {
        WireKey.countAdd: 1,
        WireKey.countModify: 0,
        WireKey.countDelete: 0,
        WireKey.unchanged: 0,
        WireKey.ignored: 1,
        WireKey.kept: 1,
      });
    });

    test('版本不存在返回 404', () async {
      seed();

      final response = await compare_route.onRequest(
        context({
          WireKey.command: WireCommand.downloadCompare,
          WireKey.version: 'v404',
          WireKey.clientHashs: <String, String>{},
        }),
      );

      expect(response.statusCode, HttpStatus.notFound);
      expect((await errorOf(response))[WireKey.code], WireError.notFound);
    });

    test('缺 clientHashs 返回 400', () async {
      seed();

      final response = await compare_route.onRequest(
        context({
          WireKey.command: WireCommand.downloadCompare,
          WireKey.version: 'v2',
        }),
      );

      expect(response.statusCode, HttpStatus.badRequest);
      expect((await errorOf(response))[WireKey.code], WireError.invalidArgument);
    });

    test('clientHashs 不是字符串映射时返回 400', () async {
      seed();

      final response = await compare_route.onRequest(
        context({
          WireKey.command: WireCommand.downloadCompare,
          WireKey.version: 'v2',
          WireKey.clientHashs: {
            'mods/a.jar': 123,
          },
        }),
      );

      expect(response.statusCode, HttpStatus.badRequest);
    });

    test('拒绝 .. 越界路径', () async {
      seed();

      final response = await compare_route.onRequest(
        context({
          WireKey.command: WireCommand.downloadCompare,
          WireKey.version: 'v2',
          WireKey.clientHashs: {'../mods/a.jar': 'h'},
        }),
      );

      expect(response.statusCode, HttpStatus.badRequest);
    });

    test('未知 command 返回 400', () async {
      final response = await compare_route.onRequest(
        context({WireKey.command: 'nope'}),
      );

      expect(response.statusCode, HttpStatus.badRequest);
      expect(
        (await errorOf(response))[WireKey.code],
        WireError.invalidCommand,
      );
    });
  });

  group('/api/version diff', () {
    test('对比两个版本，带 baseVersion', () async {
      seed();

      final response = await version_route.onRequest(
        context({
          WireKey.command: WireCommand.versionDiff,
          WireKey.version: 'v2',
          WireKey.baseVersion: 'v1',
        }),
      );

      expect(response.statusCode, HttpStatus.ok);
      final data = await dataOf(response);
      expect(data[WireKey.version], 'v2');
      expect(data[WireKey.baseVersion], 'v1');
      expect(opsOf(data), [
        'mods/added.jar:add',
        'mods/change.jar:modify',
        'mods/gone.jar:delete',
      ]);
    });

    test('省略 baseVersion 时用当前版本', () async {
      seed();

      final response = await version_route.onRequest(
        context({
          WireKey.command: WireCommand.versionDiff,
          WireKey.version: 'v1',
        }),
      );

      final data = await dataOf(response);
      expect(data[WireKey.baseVersion], 'v2');
      // v2 → v1：新增 gone、改回旧内容、删掉 added
      expect(opsOf(data), [
        'mods/added.jar:delete',
        'mods/change.jar:modify',
        'mods/gone.jar:add',
      ]);
    });

    test('目标或基线版本不存在返回 404', () async {
      seed();

      final missingBase = await version_route.onRequest(
        context({
          WireKey.command: WireCommand.versionDiff,
          WireKey.version: 'v2',
          WireKey.baseVersion: 'v404',
        }),
      );
      expect(missingBase.statusCode, HttpStatus.notFound);

      final missingTarget = await version_route.onRequest(
        context({
          WireKey.command: WireCommand.versionDiff,
          WireKey.version: 'v404',
          WireKey.baseVersion: 'v1',
        }),
      );
      expect(missingTarget.statusCode, HttpStatus.notFound);
    });
  });
}
