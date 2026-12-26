import 'dart:convert';
import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pre_server/download_monitor.dart';
import 'package:pre_server/download_store.dart';
import 'package:pre_server/server_context.dart';
import 'package:share/share.dart';
import 'package:test/test.dart';

import '../../routes/api/downloads.dart' as route;

class _MockRequestContext extends Mock implements RequestContext {}

class _MockRequest extends Mock implements Request {}

void main() {
  late Directory tempDir;
  late ServerContext serverContext;
  late DownloadMonitor monitor;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('downloads_route_test');
    monitor = DownloadMonitor(store: DownloadStore(tempDir.path)..open());
    serverContext = ServerContext()..addData('downloads', monitor);
  });

  tearDown(() {
    monitor.close();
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

  Future<Map<String, dynamic>> dataOf(Response response) async {
    final body = jsonDecode(await response.body()) as Map<String, dynamic>;
    expect(body[WireKey.ok], isTrue, reason: '$body');
    return body[WireKey.data] as Map<String, dynamic>;
  }

  test('active 返回正在进行的下载', () async {
    monitor.start(version: 'v1', paths: 2, totalBytes: 1000);

    final data = await dataOf(
      await route.onRequest(
        contextFor({WireKey.command: WireCommand.downloadsActive}),
      ),
    );

    expect(data[WireKey.active], 1);
    final items = (data[WireKey.items] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    expect(items.single[WireKey.version], 'v1');
    expect(items.single[WireKey.totalBytes], 1000);
  });

  test('没有 monitor 时返回空列表', () async {
    serverContext.data.remove('downloads');
    final data = await dataOf(
      await route.onRequest(
        contextFor({WireKey.command: WireCommand.downloadsActive}),
      ),
    );
    expect(data[WireKey.active], 0);
    expect(data[WireKey.items], isEmpty);
  });

  test('未知命令返回 400', () async {
    final response = await route.onRequest(
      contextFor({WireKey.command: 'nope'}),
    );
    expect(response.statusCode, 400);
  });
}
