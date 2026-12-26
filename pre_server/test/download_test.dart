import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pre_server/download_monitor.dart';
import 'package:pre_server/download_store.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';
import 'package:test/test.dart';

import '../routes/download/index.dart' as route;

class _MockRequestContext extends Mock implements RequestContext {}

class _MockRequest extends Mock implements Request {}

void main() {
  late Directory tempDir;
  late ServerContext serverContext;
  late IndexerDatabase indexer;
  late BlobStore blob;
  late DownloadMonitor monitor;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('download_test');
    indexer = IndexerDatabase(tempDir.path)..init();
    blob = BlobStore(tempDir.path);
    monitor = DownloadMonitor(store: DownloadStore(tempDir.path)..open());
    serverContext = ServerContext()
      ..config = {WireConfig.maxDownloadPackCount: 50}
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

  void put(String version, String path, List<int> bytes) {
    indexer.addFile(
      version,
      path,
      blob.storeFile(Uint8List.fromList(bytes)),
    );
  }

  RequestContext context(String body) {
    final request = _MockRequest();
    when(() => request.method).thenReturn(HttpMethod.post);
    when(() => request.body()).thenAnswer((_) async => body);
    when(
      () => request.uri,
    ).thenReturn(Uri.parse('http://localhost/download'));

    final ctx = _MockRequestContext();
    when(() => ctx.read<ServerContext>()).thenReturn(serverContext);
    when(() => ctx.request).thenReturn(request);
    return ctx;
  }

  /// 组装标准的下载请求体：command + 平铺的 version / paths。
  String body({String? version, Object? paths}) {
    return jsonEncode({
      WireKey.command: WireCommand.download,
      if (version != null) WireKey.version: version,
      if (paths != null) WireKey.paths: paths,
    });
  }

  /// 把 zip 响应解回 条目名 -> 内容。
  Future<Map<String, List<int>>> unzip(Response response) async {
    final chunks = await response.bytes().toList();
    final archive = ZipDecoder().decodeBytes(
      Uint8List.fromList([for (final chunk in chunks) ...chunk]),
    );
    return {
      for (final file in archive)
        if (file.isFile) file.name: file.content as List<int>,
    };
  }

  /// 解析失败信封里的 error.code。
  Future<String?> errorCodeOf(Response response) async {
    final decoded = jsonDecode(await response.body()) as Map<String, dynamic>;
    if (decoded[WireKey.ok] != false) {
      return null;
    }
    return (decoded[WireKey.error] as Map<String, dynamic>)[WireKey.code]
        as String?;
  }

  test('JSON 请求：文件和目录都按虚拟路径打包', () async {
    put('v1', 'mods/a.jar', [1, 2, 3]);
    put('v1', 'mods/sub/b.jar', [4, 5]);
    put('v1', 'config/c.toml', [6]);
    put('v2', 'mods/a.jar', [9]);

    final response = await route.onRequest(
      context(body(version: 'v1', paths: ['mods', 'config/c.toml'])),
    );

    expect(response.statusCode, HttpStatus.ok);
    expect(response.headers['content-type'], 'application/zip');
    expect(response.headers['content-disposition'], contains('.zip'));

    final files = await unzip(response);
    expect(
      files.keys,
      containsAll(['mods/a.jar', 'mods/sub/b.jar', 'config/c.toml']),
    );
    expect(files['mods/a.jar'], [1, 2, 3]);
    expect(files['mods/sub/b.jar'], [4, 5]);
    // 版本隔离：v2 的内容不能混进来。
    expect(files['mods/a.jar'], isNot([9]));

    // 统计：下载结束后在途记录清零，完成次数与流量各加 1。
    final stats = monitor.snapshot();
    expect(stats[WireKey.active], 0);
    expect(stats[WireKey.totalDownloads], 1);
    expect(stats[WireKey.totalDownloadBytes], greaterThan(0));
  });

  test('没给版本时用 currentVersion', () async {
    put('v1', 'mods/a.jar', [7]);
    indexer.currentVersion = 'v1';

    final response = await route.onRequest(
      context(body(paths: ['mods/a.jar'])),
    );

    expect(response.statusCode, HttpStatus.ok);
    expect((await unzip(response))['mods/a.jar'], [7]);
  });

  test('目录展开递归包含子目录', () async {
    put('v1', 'mods/x.jar', [1]);
    put('v1', 'mods/deep/y.jar', [2]);

    final response = await route.onRequest(
      context(body(version: 'v1', paths: ['mods'])),
    );

    // zip 条目顺序取决于索引查询顺序，这里只比较集合内容。
    expect(
      (await unzip(response)).keys,
      unorderedEquals(['mods/x.jar', 'mods/deep/y.jar']),
    );
  });

  test('路径不存在返回 404', () async {
    put('v1', 'mods/a.jar', [1]);

    final response = await route.onRequest(
      context(body(version: 'v1', paths: ['mods/nope.jar'])),
    );

    expect(response.statusCode, HttpStatus.notFound);
    expect(await errorCodeOf(response), WireError.notFound);
  });

  test('版本不存在返回 404', () async {
    put('v1', 'mods/a.jar', [1]);

    final response = await route.onRequest(
      context(body(version: 'v404', paths: ['mods/a.jar'])),
    );

    expect(response.statusCode, HttpStatus.notFound);
  });

  test('超过 maxDownloadPackCount 返回 400 too_many_files', () async {
    serverContext.config = {WireConfig.maxDownloadPackCount: 2};
    put('v1', 'mods/a.jar', [1]);
    put('v1', 'mods/b.jar', [2]);
    put('v1', 'mods/c.jar', [3]);

    final response = await route.onRequest(
      context(body(version: 'v1', paths: ['mods'])),
    );

    expect(response.statusCode, HttpStatus.badRequest);
    expect(await errorCodeOf(response), WireError.tooManyFiles);
  });

  test('blob 缺失返回 500，不产出半截压缩包', () async {
    indexer.addFile('v1', 'mods/a.jar', 'missing-hash');

    final response = await route.onRequest(
      context(body(version: 'v1', paths: ['mods/a.jar'])),
    );

    expect(response.statusCode, HttpStatus.internalServerError);
    expect(await errorCodeOf(response), WireError.blobMissing);
  });

  test('空请求体返回 400', () async {
    final response = await route.onRequest(context(''));

    expect(response.statusCode, HttpStatus.badRequest);
    expect(await errorCodeOf(response), WireError.invalidArgument);
  });

  test('缺 paths 返回 400（旧的 path/files 别名已废弃）', () async {
    put('v1', 'mods/a.jar', [1]);

    final legacy = jsonEncode({
      WireKey.command: WireCommand.download,
      'files': ['mods/a.jar'],
    });
    final response = await route.onRequest(context(legacy));

    expect(response.statusCode, HttpStatus.badRequest);
    expect(await errorCodeOf(response), WireError.invalidArgument);
  });

  test('拒绝 .. 越界路径', () async {
    put('v1', 'mods/a.jar', [1]);

    final response = await route.onRequest(
      context(body(version: 'v1', paths: ['../mods/a.jar'])),
    );

    expect(response.statusCode, HttpStatus.badRequest);
  });

  test('大文件下载流式产出：Content-Length 准确、首块只是 zip 头', () async {
    final data = Uint8List.fromList(
      List.generate(512 * 1024, (i) => (i * 13 + 5) & 0xff),
    );
    put('v1', 'mods/large.bin', data);

    final response = await route.onRequest(
      context(body(version: 'v1', paths: ['mods/large.bin'])),
    );
    expect(response.statusCode, HttpStatus.ok);
    final chunks = await response.bytes().toList();
    final total = chunks.fold<int>(0, (sum, chunk) => sum + chunk.length);

    expect(response.headers['content-length'], '$total');
    // 第一块是本地 zip 头 + 文件名，不是整个 512KB 文件/压缩包。
    expect(chunks.first.length, lessThan(data.length ~/ 10));

    final archive = ZipDecoder().decodeBytes(
      Uint8List.fromList([for (final chunk in chunks) ...chunk]),
    );
    final file = archive.files.single;
    expect(file.name, 'mods/large.bin');
    expect(file.size, data.length);
    expect(file.content as List<int>, data);
  });
}
