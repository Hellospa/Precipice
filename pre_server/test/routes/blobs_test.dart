import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';
import 'package:test/test.dart';

import '../../routes/api/blobs/[hash].dart' as route;

class _MockRequestContext extends Mock implements RequestContext {}

class _MockRequest extends Mock implements Request {}

void main() {
  late Directory tempDir;
  late BlobStore blob;
  late ServerContext serverContext;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('blobs_route_test');
    blob = BlobStore(tempDir.path);
    serverContext = ServerContext()..addData('blob', blob);
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  RequestContext contextFor(
    String hash, {
    required HttpMethod method,
    Stream<List<int>> Function()? body,
    Map<String, String> headers = const {},
    String query = '',
  }) {
    final request = _MockRequest();
    when(() => request.method).thenReturn(method);
    when(() => request.headers).thenReturn(headers);
    when(
      () => request.uri,
    ).thenReturn(Uri.parse('http://localhost/api/blobs/$hash$query'));
    when(
      () => request.bytes(),
    ).thenAnswer((_) => body?.call() ?? const Stream.empty());

    final context = _MockRequestContext();
    when(() => context.read<ServerContext>()).thenReturn(serverContext);
    when(() => context.request).thenReturn(request);
    return context;
  }

  Future<Map<String, dynamic>> envelopeOf(Response response) async =>
      jsonDecode(await response.body()) as Map<String, dynamic>;

  test('PUT 接收原始字节流，校验后落盘并返回哈希/大小', () async {
    final bytes = Uint8List.fromList(
      List.generate(128 * 1024, (i) => (i * 29 + 3) & 0xff),
    );
    final hash = sha256.convert(bytes).toString();
    final request = _MockRequest();
    when(() => request.method).thenReturn(HttpMethod.put);
    when(() => request.headers).thenReturn({
      'content-length': '${bytes.length}',
    });
    when(
      () => request.uri,
    ).thenReturn(Uri.parse('http://localhost/api/blobs/$hash'));
    when(() => request.bytes()).thenAnswer(
      (_) => Stream.fromIterable([
        for (var i = 0; i < bytes.length; i += 32768)
          Uint8List.sublistView(
            bytes,
            i,
            i + 32768 > bytes.length ? bytes.length : i + 32768,
          ),
      ]),
    );
    final context = _MockRequestContext();
    when(() => context.read<ServerContext>()).thenReturn(serverContext);
    when(() => context.request).thenReturn(request);

    final response = await route.onRequest(context, hash);

    expect(response.statusCode, HttpStatus.ok);
    final envelope = await envelopeOf(response);
    final data = envelope[WireKey.data] as Map<String, dynamic>;
    expect(data[WireKey.blobHash], hash);
    expect(data[WireKey.size], bytes.length);
    expect(data[WireKey.existed], isFalse);
    expect(blob.getFile(hash)!.readAsBytesSync(), bytes);
    // 路由只从 bytes() 流式读，没有把它当 UTF-8 文本 body() 读取。
    verifyNever(() => request.body());
  });

  test('PUT 哈希与内容不一致返回 400 hash_mismatch，且不留 blob', () async {
    final hash = sha256.convert([1, 2, 3]).toString();
    final response = await route.onRequest(
      contextFor(
        hash,
        method: HttpMethod.put,
        body: () => Stream.value([4, 5, 6]),
      ),
      hash,
    );

    expect(response.statusCode, HttpStatus.badRequest);
    final envelope = await envelopeOf(response);
    final error = envelope[WireKey.error] as Map<String, dynamic>;
    expect(error[WireKey.code], WireError.hashMismatch);
    expect(blob.getFile(hash), isNull);
  });

  test('PUT 实际字节数与声明 size 不一致返回 400 size_mismatch', () async {
    final bytes = Uint8List.fromList([1, 2, 3, 4]);
    final hash = sha256.convert(bytes).toString();
    final response = await route.onRequest(
      contextFor(
        hash,
        method: HttpMethod.put,
        body: () => Stream.value(bytes),
        query: '?${WireKey.size}=3',
      ),
      hash,
    );

    expect(response.statusCode, HttpStatus.badRequest);
    final envelope = await envelopeOf(response);
    final error = envelope[WireKey.error] as Map<String, dynamic>;
    expect(error[WireKey.code], WireError.sizeMismatch);
    expect(blob.getFile(hash), isNull);
  });

  test('HEAD 已存在返回 200，缺失或大小不符返回 404', () async {
    final bytes = [7, 8, 9];
    final hash = blob.storeFile(Uint8List.fromList(bytes));

    final existing = await route.onRequest(
      contextFor(
        hash,
        method: HttpMethod.head,
        query: '?${WireKey.size}=3',
      ),
      hash,
    );
    expect(existing.statusCode, HttpStatus.ok);

    final wrongSize = await route.onRequest(
      contextFor(
        hash,
        method: HttpMethod.head,
        query: '?${WireKey.size}=4',
      ),
      hash,
    );
    expect(wrongSize.statusCode, HttpStatus.notFound);

    final missing = await route.onRequest(
      contextFor(
        sha256.convert([0]).toString(),
        method: HttpMethod.head,
      ),
      sha256.convert([0]).toString(),
    );
    expect(missing.statusCode, HttpStatus.notFound);
  });

  test('非法哈希返回 400，非 PUT/HEAD 方法返回 405', () async {
    final invalid = await route.onRequest(
      contextFor('not-a-hash', method: HttpMethod.put),
      'not-a-hash',
    );
    expect(invalid.statusCode, HttpStatus.badRequest);

    final hash = sha256.convert([1]).toString();
    final wrongMethod = await route.onRequest(
      contextFor(hash, method: HttpMethod.get),
      hash,
    );
    expect(wrongMethod.statusCode, HttpStatus.methodNotAllowed);
  });
}
