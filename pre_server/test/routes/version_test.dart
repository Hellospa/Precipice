import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dart_frog/dart_frog.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pre_server/buffer_store.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';
import 'package:test/test.dart';

import '../../routes/api/version.dart' as route;

class _MockRequestContext extends Mock implements RequestContext {}

class _MockRequest extends Mock implements Request {}

void main() {
  late Directory tempDir;
  late ServerContext serverContext;
  late IndexerDatabase indexer;
  late BufferStore buffer;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('version_route_test');
    indexer = IndexerDatabase(tempDir.path)
      ..init()
      ..currentVersion = 'v3'
      ..versionData = [
        VersionData(
          version: 'v1',
          description: 'base',
          timestamp: DateTime(2026, 2),
          childVersions: ['v2', 'v4'],
        ),
        VersionData(
          version: 'v2',
          description: 'main',
          timestamp: DateTime(2026, 2, 2),
          childVersions: ['v3'],
        ),
        VersionData(
          version: 'v3',
          description: 'top',
          timestamp: DateTime(2026, 2, 3),
          childVersions: [],
        ),
        VersionData(
          version: 'v4',
          description: 'side',
          timestamp: DateTime(2026, 2, 4),
          childVersions: ['v5'],
        ),
        VersionData(
          version: 'v5',
          description: 'side-top',
          timestamp: DateTime(2026, 2, 5),
          childVersions: [],
        ),
      ]
      ..addFile('v2', 'mods/a.jar', 'hash-a')
      ..addFile('v3', 'mods/b.jar', 'hash-b')
      ..addFile('v4', 'mods/c.jar', 'hash-c');
    buffer = BufferStore(tempDir.path)..open();
    serverContext = ServerContext()
      ..config = {}
      ..addData('indexer', indexer)
      ..addData('buffer', buffer);
  });

  tearDown(() {
    buffer.close();
    indexer.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  RequestContext contextFor(Map<String, dynamic> body) {
    final request = _MockRequest();
    when(() => request.method).thenReturn(HttpMethod.post);
    when(request.body).thenAnswer((_) async => jsonEncode(body));

    final context = _MockRequestContext();
    when(() => context.read<ServerContext>()).thenReturn(serverContext);
    when(() => context.request).thenReturn(request);
    return context;
  }

  Future<Map<String, dynamic>> envelopeOf(Response response) async =>
      jsonDecode(await response.body()) as Map<String, dynamic>;

  Future<Map<String, dynamic>> dataOf(Response response) async {
    final body = await envelopeOf(response);
    expect(body[WireKey.ok], isTrue, reason: '$body');
    return body[WireKey.data] as Map<String, dynamic>;
  }

  test('list 返回版本树和服务端当前运行版本', () async {
    final data = await dataOf(
      await route.onRequest(
        contextFor({WireKey.command: WireCommand.versionList}),
      ),
    );

    expect(data[WireKey.currentVersion], 'v3');
    expect((data[WireKey.versions] as List<dynamic>).length, 5);
  });

  test('set_running 把指定版本设为运行版本', () async {
    final data = await dataOf(
      await route.onRequest(
        contextFor({
          WireKey.command: WireCommand.versionSetRunning,
          WireKey.version: 'v4',
        }),
      ),
    );

    expect(data[WireKey.currentVersion], 'v4');
    expect(indexer.currentVersion, 'v4');
  });

  test('set_running 对不存在的版本返回 404', () async {
    final response = await route.onRequest(
      contextFor({
        WireKey.command: WireCommand.versionSetRunning,
        WireKey.version: 'nope',
      }),
    );

    expect(response.statusCode, 404);
    final body = await envelopeOf(response);
    expect(body[WireKey.ok], isFalse);
    expect((body[WireKey.error] as Map)[WireKey.code], WireError.notFound);
  });

  test('delete 删掉该版本和它派生出来的所有版本', () async {
    // 给 v2 留一条未发布缓冲区，删除时应一并清掉。
    buffer.addTasks('v2', [
      FileTask('mods/x.jar', FileTaskType.add, Uint8List.fromList([1])),
    ]);
    expect(buffer.pendingTasks('v2'), isNotEmpty);

    final data = await dataOf(
      await route.onRequest(
        contextFor({
          WireKey.command: WireCommand.versionDelete,
          WireKey.version: 'v2',
        }),
      ),
    );

    expect((data[WireKey.deleted] as List<dynamic>).cast<String>(), [
      'v2',
      'v3',
    ]);
    // 运行版本 v3 被删，退回最近的存活祖先 v1。
    expect(data[WireKey.currentVersion], 'v1');
    expect(indexer.versionData.map((node) => node.version).toList(), [
      'v1',
      'v4',
      'v5',
    ]);
    // 父版本里的引用也要断干净。
    expect(indexer.versionData.first.childVersions, ['v4']);
    expect(indexer.listFiles('v2'), isEmpty);
    expect(indexer.listFiles('v3'), isEmpty);
    expect(indexer.listFiles('v4'), isNotEmpty);
    expect(buffer.pendingTasks('v2'), isEmpty);
  });

  test('delete 拒绝把版本树删空', () async {
    indexer
      ..versionData = [
        VersionData(
          version: 'v1',
          description: 'base',
          timestamp: DateTime(2026, 2),
          childVersions: ['v2'],
        ),
        VersionData(
          version: 'v2',
          description: 'top',
          timestamp: DateTime(2026, 2, 2),
          childVersions: [],
        ),
      ]
      ..currentVersion = 'v2';

    final response = await route.onRequest(
      contextFor({
        WireKey.command: WireCommand.versionDelete,
        WireKey.version: 'v1',
      }),
    );

    final body = await envelopeOf(response);
    expect(body[WireKey.ok], isFalse);
    expect(
      (body[WireKey.error] as Map)[WireKey.code],
      WireError.invalidArgument,
    );
    expect(indexer.versionData.length, 2);
  });

  test('delete 对不存在的版本返回 404', () async {
    final response = await route.onRequest(
      contextFor({
        WireKey.command: WireCommand.versionDelete,
        WireKey.version: 'nope',
      }),
    );

    expect(response.statusCode, 404);
  });

  test('rename 只改显示名：ID、索引、当前版本和缓冲区都不受影响', () async {
    buffer.addTasks('v2', [
      FileTask('mods/x.jar', FileTaskType.add, Uint8List.fromList([1])),
    ]);
    final filesBefore = indexer.listFiles('v2');
    final pendingBefore = buffer.pendingTasks('v2').length;

    final data = await dataOf(
      await route.onRequest(
        contextFor({
          WireKey.command: WireCommand.versionRename,
          WireKey.version: 'v2',
          WireKey.name: 'main-release',
        }),
      ),
    );

    expect(data[WireKey.version], 'v2');
    expect(data[WireKey.name], 'main-release');
    expect(indexer.findVersion('v2')!.name, 'main-release');
    expect(indexer.currentVersion, 'v3');
    expect(indexer.listFiles('v2'), filesBefore);
    expect(buffer.pendingTasks('v2').length, pendingBefore);

    // 列表接口同时返回稳定 ID 与新的显示名。
    final list = await dataOf(
      await route.onRequest(
        contextFor({WireKey.command: WireCommand.versionList}),
      ),
    );
    final renamed = (list[WireKey.versions] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .firstWhere((node) => node[WireKey.version] == 'v2');
    expect(renamed[WireKey.name], 'main-release');
  });

  test('rename 当前运行版本不改 currentVersion，只改 currentVersionName', () async {
    final data = await dataOf(
      await route.onRequest(
        contextFor({
          WireKey.command: WireCommand.versionRename,
          WireKey.version: 'v3',
          WireKey.name: 'release',
        }),
      ),
    );

    expect(data[WireKey.currentVersion], 'v3');
    expect(data[WireKey.currentVersionName], 'release');
    expect(indexer.currentVersion, 'v3');
    expect(indexer.findVersion('v3')!.name, 'release');
  });

  test('rename 重名或名字非法返回 400，不存在的版本返回 404', () async {
    final duplicate = await route.onRequest(
      contextFor({
        WireKey.command: WireCommand.versionRename,
        WireKey.version: 'v2',
        WireKey.name: 'v4',
      }),
    );
    expect(duplicate.statusCode, 400);
    expect(indexer.findVersion('v2')!.name, 'v2');

    final empty = await route.onRequest(
      contextFor({
        WireKey.command: WireCommand.versionRename,
        WireKey.version: 'v2',
        WireKey.name: '   ',
      }),
    );
    expect(empty.statusCode, 400);

    final missing = await route.onRequest(
      contextFor({
        WireKey.command: WireCommand.versionRename,
        WireKey.version: 'nope',
        WireKey.name: 'whatever',
      }),
    );
    expect(missing.statusCode, 404);
  });
}
