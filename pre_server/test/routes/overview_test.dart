import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dart_frog/dart_frog.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pre_server/download_monitor.dart';
import 'package:pre_server/download_store.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';
import 'package:test/test.dart';

import '../../routes/api/overview.dart' as route;

class _MockRequestContext extends Mock implements RequestContext {}

class _MockRequest extends Mock implements Request {}

void main() {
  late Directory tempDir;
  late ServerContext serverContext;
  late IndexerDatabase indexer;
  late BlobStore blob;
  late DownloadMonitor monitor;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('overview_route_test');
    indexer = IndexerDatabase(tempDir.path)
      ..init()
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
    blob = BlobStore(tempDir.path);
    final small = blob.storeFile(Uint8List.fromList([1, 2, 3]));
    final large = blob.storeFile(Uint8List.fromList([1, 2, 3, 4, 5]));
    indexer
      ..addFile('v1', 'config/a.toml', small)
      ..addFile('v1', 'mods/b.jar', large)
      ..addFile('v2', 'config/a.toml', small);
    monitor = DownloadMonitor(store: DownloadStore(tempDir.path)..open());
    serverContext = ServerContext()
      ..config = {
        WireConfig.https: {WireConfig.enabled: true},
        WireConfig.password: 'pw',
        WireConfig.passwordChanged: true,
      }
      ..startedAt = DateTime.now().subtract(const Duration(hours: 2))
      ..addData('indexer', indexer)
      ..addData('blob', blob)
      ..addData('downloads', monitor);
  });

  tearDown(() {
    monitor.close();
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

  test('stats 返回版本、存储、同步模式和运行时长', () async {
    final data = await dataOf(
      await route.onRequest(
        contextFor({WireKey.command: WireCommand.overviewStats}),
      ),
    );

    expect(data[WireKey.currentVersion], 'v2');
    expect(data[WireKey.httpsEnabled], isTrue);
    expect(data[WireKey.initialized], isTrue);
    expect(data[WireKey.passwordIsDefault], isFalse);
    expect(data[WireKey.protocolVersion], Wire.protocolVersion);
    expect(data[WireKey.uptimeSeconds] as int, greaterThanOrEqualTo(7200));

    final versions = (data[WireKey.versions] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    expect(versions.map((v) => v[WireKey.version]), ['v1', 'v2']);

    final v1 = versions.first;
    expect(v1[WireKey.files], 2);
    expect(v1[WireKey.bytes], 8);
    expect((v1[WireKey.sync] as Map)[SyncMode.must.name], 2);
    expect((v1[WireKey.topDirs] as Map)['config'], 1);
    expect((v1[WireKey.topDirs] as Map)['mods'], 1);
    expect((v1[WireKey.largestFile] as Map)[WireKey.path], 'mods/b.jar');
    expect((v1[WireKey.largestFile] as Map)[WireKey.bytes], 5);

    final v2 = versions.last;
    expect(v2[WireKey.files], 1);
    expect(v2[WireKey.bytes], 3);

    final storage = data[WireKey.storage] as Map;
    expect(storage[WireKey.blobs], 2);
    expect(storage[WireKey.bytes], 8);
    expect(storage[WireKey.referencedBytes], 11);
    expect(storage[WireKey.dedupRatio] as num, closeTo(1 - 8 / 11, 1e-9));

    final rules = data[WireKey.rules] as Map;
    expect(rules[WireKey.defaultMode], SyncMode.must.name);
    expect(rules[WireKey.count], 0);

    final downloads = data[WireKey.downloads] as Map;
    expect(downloads[WireKey.active], 0);
    expect(downloads[WireKey.totalDownloads], 0);
  });

  test('首次启动自动生成配置时，stats 里 initialized 为 false', () async {
    serverContext.initialized = false;

    final data = await dataOf(
      await route.onRequest(
        contextFor({WireKey.command: WireCommand.overviewStats}),
      ),
    );

    expect(data[WireKey.initialized], isFalse);
  });

  test('密码还是默认配置时，stats 里 passwordIsDefault 为 true', () async {
    serverContext.config[WireConfig.passwordChanged] = false;

    final data = await dataOf(
      await route.onRequest(
        contextFor({WireKey.command: WireCommand.overviewStats}),
      ),
    );

    expect(data[WireKey.passwordIsDefault], isTrue);
  });

  test('overview 带上正在进行和历史下载', () async {
    final active = monitor.start(
      version: 'v2',
      paths: 1,
      totalBytes: 100,
    );
    monitor.addBytes(active.id, 40);

    final live = await dataOf(
      await route.onRequest(
        contextFor({WireKey.command: WireCommand.overviewStats}),
      ),
    );
    final liveDownloads = live[WireKey.downloads] as Map;
    expect(liveDownloads[WireKey.active], 1);
    final items = (liveDownloads[WireKey.items] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    expect(items.single[WireKey.version], 'v2');
    expect(items.single[WireKey.bytes], 40);

    monitor.finish(active.id, completed: true);
    final done = await dataOf(
      await route.onRequest(
        contextFor({WireKey.command: WireCommand.overviewStats}),
      ),
    );
    final doneDownloads = done[WireKey.downloads] as Map;
    expect(doneDownloads[WireKey.active], 0);
    expect(doneDownloads[WireKey.totalDownloads], 1);
    expect(doneDownloads[WireKey.totalDownloadBytes], 40);
  });

  test('未知命令返回 400', () async {
    final response = await route.onRequest(
      contextFor({WireKey.command: 'nope'}),
    );

    expect(response.statusCode, 400);
    final body = await envelopeOf(response);
    expect(body[WireKey.ok], isFalse);
    expect(
      (body[WireKey.error] as Map)[WireKey.code],
      WireError.invalidCommand,
    );
  });
}
