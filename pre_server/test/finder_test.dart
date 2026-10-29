import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dart_frog/dart_frog.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';
import 'package:test/test.dart';

import '../routes/api/finder.dart' as route;

class _MockRequestContext extends Mock implements RequestContext {}

class _MockRequest extends Mock implements Request {}

void main() {
  late Directory tempDir;
  late ServerContext serverContext;
  late IndexerDatabase indexer;
  late BlobStore blob;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('finder_test');
    // 规则先写：addFile 落库时就会按规则物化 a.jar 的模式。
    indexer = IndexerDatabase(tempDir.path)
      ..init()
      ..setSyncRule('a.jar', SyncMode.optional);
    indexer.currentVersion = 'v1';
    indexer
      ..addFile('v1', 'mods/a.jar', 'hash-a')
      ..addFile('v1', 'mods/sub/b.jar', 'hash-b')
      ..addFile('v1', 'config/c.toml', 'hash-c');
    blob = BlobStore(tempDir.path);
    serverContext = ServerContext()
      ..config = {}
      ..addData('indexer', indexer)
      ..addData('blob', blob);
  });

  tearDown(() {
    indexer.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  /// 造一个走 `/api/finder` 的 POST 请求上下文。
  RequestContext context(Map<String, dynamic> body, {String? raw}) {
    final request = _MockRequest();
    when(() => request.method).thenReturn(HttpMethod.post);
    when(() => request.body()).thenAnswer((_) async => raw ?? jsonEncode(body));
    when(() => request.uri).thenReturn(Uri.parse('http://localhost/api/finder'));

    final ctx = _MockRequestContext();
    when(() => ctx.read<ServerContext>()).thenReturn(serverContext);
    when(() => ctx.request).thenReturn(request);
    return ctx;
  }

  /// 解析统一信封，返回 data 部分；失败时把 error 打印出来便于定位。
  Future<Map<String, dynamic>> dataOf(Response response) async {
    final body = jsonDecode(await response.body()) as Map<String, dynamic>;
    if (body[WireKey.ok] != true) {
      fail('响应不是成功信封：$body');
    }
    return body[WireKey.data] as Map<String, dynamic>;
  }

  Future<Response> listCommand(String path) => route.onRequest(
    context({WireKey.command: WireCommand.fileList, WireKey.path: path}),
  );

  Future<Response> updateCommand(List<FileTask> tasks) => route.onRequest(
    context({
      WireKey.command: WireCommand.fileUpdate,
      WireKey.tasks: tasksToBytes(tasks),
    }),
  );

  test('list 根目录返回直接子项', () async {
    final response = await listCommand('');
    expect(response.statusCode, HttpStatus.ok);

    final data = await dataOf(response);
    expect(data[WireKey.version], 'v1');
    expect(data[WireKey.path], '');
    final elements = (data[WireKey.elements] as List).cast<Map<String, dynamic>>();
    expect(elements.map((e) => e[WireKey.name]), ['config', 'mods']);
    expect(elements.every((e) => e[WireKey.isDirectory] == true), isTrue);
  });

  test('list 子目录返回文件与文件夹，syncMode 按文件计算', () async {
    final response = await listCommand('mods/');
    expect(response.statusCode, HttpStatus.ok);

    final data = await dataOf(response);
    final elements = (data[WireKey.elements] as List).cast<Map<String, dynamic>>();
    expect(elements.map((e) => e[WireKey.name]), ['sub', 'a.jar']);
    expect(elements[0][WireKey.isDirectory], isTrue);
    expect(elements[1][WireKey.isDirectory], isFalse);
    expect(elements[1][WireKey.syncMode], 'optional');
  });

  test('list 不存在的目录返回 404 与统一错误码', () async {
    final response = await listCommand('nope');
    expect(response.statusCode, HttpStatus.notFound);

    final body = jsonDecode(await response.body()) as Map<String, dynamic>;
    expect(body[WireKey.ok], isFalse);
    final error = body[WireKey.error] as Map<String, dynamic>;
    expect(error[WireKey.code], WireError.notFound);
    expect(error[WireKey.message], isNotEmpty);
  });

  test('未知 command 返回 400 invalid_command', () async {
    final response = await route.onRequest(
      context({WireKey.command: 'nope'}),
    );
    expect(response.statusCode, HttpStatus.badRequest);

    final body = jsonDecode(await response.body()) as Map<String, dynamic>;
    final error = body[WireKey.error] as Map<String, dynamic>;
    expect(error[WireKey.code], WireError.invalidCommand);
  });

  test('请求体不是 JSON 时返回 400 invalid_argument', () async {
    final request = _MockRequest();
    when(() => request.method).thenReturn(HttpMethod.post);
    when(() => request.body()).thenAnswer((_) async => 'not json');
    when(() => request.uri).thenReturn(Uri.parse('http://localhost/api/finder'));

    final ctx = _MockRequestContext();
    when(() => ctx.read<ServerContext>()).thenReturn(serverContext);
    when(() => ctx.request).thenReturn(request);

    final response = await route.onRequest(ctx);
    expect(response.statusCode, HttpStatus.badRequest);

    final body = jsonDecode(await response.body()) as Map<String, dynamic>;
    final error = body[WireKey.error] as Map<String, dynamic>;
    expect(error[WireKey.code], WireError.invalidArgument);
  });

  test('tasks 字节损坏时返回 400 而不是 500', () async {
    final response = await route.onRequest(
      context({
        WireKey.command: WireCommand.fileUpdate,
        // 长度字段说 10 字节，后面其实只有 1 字节：解码必然越界。
        WireKey.tasks: [10, 2],
      }),
    );

    expect(response.statusCode, HttpStatus.badRequest);
    final body = jsonDecode(await response.body()) as Map<String, dynamic>;
    final error = body[WireKey.error] as Map<String, dynamic>;
    expect(error[WireKey.code], WireError.invalidArgument);
  });

  test('update add 写入 blob 和索引', () async {
    final response = await updateCommand([
      FileTask(
        'mods/new.jar',
        FileTaskType.add,
        Uint8List.fromList([1, 2]),
      ),
    ]);

    expect(response.statusCode, HttpStatus.ok);
    final hash = indexer.getBlobHash('v1', 'mods/new.jar');
    expect(hash, isNotNull);
    expect(blob.contains(hash!), isTrue);
  });

  test('update rename 保留内容', () async {
    final hash = blob.storeFile(Uint8List.fromList([7, 8, 9]));
    indexer.addFile('v1', 'mods/old.jar', hash);

    final response = await updateCommand([
      FileTask(
        'mods/old.jar',
        FileTaskType.rename,
        Uint8List.fromList(utf8.encode('mods/new.jar')),
      ),
    ]);

    expect(response.statusCode, HttpStatus.ok);
    expect(indexer.getBlobHash('v1', 'mods/old.jar'), isNull);
    expect(indexer.getBlobHash('v1', 'mods/new.jar'), hash);
  });

  test('update changeSyncMode 的路径不在索引里时落成规则', () async {
    final response = await updateCommand([
      FileTask(
        'later/b.jar',
        FileTaskType.changeSyncMode,
        Uint8List.fromList(utf8.encode('ignore')),
      ),
    ]);

    expect(response.statusCode, HttpStatus.ok);
    expect(indexer.syncRules()['b.jar'], SyncMode.ignore);
    expect(indexer.resolveSyncMode('mods/b.jar'), SyncMode.ignore);
  });

  test('update changeSyncMode 取值非法时返回 400', () async {
    final response = await updateCommand([
      FileTask(
        'b.jar',
        FileTaskType.changeSyncMode,
        Uint8List.fromList(utf8.encode('bogus')),
      ),
    ]);

    expect(response.statusCode, HttpStatus.badRequest);
    final body = jsonDecode(await response.body()) as Map<String, dynamic>;
    final error = body[WireKey.error] as Map<String, dynamic>;
    expect(error[WireKey.code], WireError.invalidArgument);
  });

  test('update delete 只删指定文件', () async {
    final response = await updateCommand([
      FileTask('mods/a.jar', FileTaskType.delete, Uint8List(0)),
    ]);

    expect(response.statusCode, HttpStatus.ok);
    expect(indexer.getBlobHash('v1', 'mods/a.jar'), isNull);
    expect(indexer.getBlobHash('v1', 'mods/sub/b.jar'), 'hash-b');
    expect(indexer.getBlobHash('v1', 'config/c.toml'), 'hash-c');
  });

  test('update delete 目录时连整棵子树一起删', () async {
    final response = await updateCommand([
      FileTask('mods', FileTaskType.delete, Uint8List(0)),
    ]);

    expect(response.statusCode, HttpStatus.ok);
    expect(indexer.getBlobHash('v1', 'mods/a.jar'), isNull);
    expect(indexer.getBlobHash('v1', 'mods/sub/b.jar'), isNull);
    expect(indexer.getBlobHash('v1', 'config/c.toml'), 'hash-c');
  });

  test('update delete 目录不会误删同前缀的兄弟目录', () async {
    indexer.addFile('v1', 'modsx/d.jar', 'hash-d');

    await updateCommand([FileTask('mods', FileTaskType.delete, Uint8List(0))]);

    expect(indexer.getBlobHash('v1', 'mods/a.jar'), isNull);
    expect(indexer.getBlobHash('v1', 'modsx/d.jar'), 'hash-d');
  });

  test('update delete 目录时下划线按字面量匹配', () async {
    indexer
      ..addFile('v1', 'mo_s/x.jar', 'hash-x')
      ..addFile('v1', 'moXs/y.jar', 'hash-y');

    await updateCommand([FileTask('mo_s', FileTaskType.delete, Uint8List(0))]);

    expect(indexer.getBlobHash('v1', 'mo_s/x.jar'), isNull);
    expect(indexer.getBlobHash('v1', 'moXs/y.jar'), 'hash-y');
  });

  test('list 优先用索引里的显式 syncMode', () async {
    indexer.setSyncMode('v1', 'mods/a.jar', SyncMode.ignore);

    final data = await dataOf(await listCommand('mods/'));
    final elements = (data[WireKey.elements] as List)
        .cast<Map<String, dynamic>>();
    expect(elements[1][WireKey.name], 'a.jar');
    expect(elements[1][WireKey.syncMode], 'ignore');
  });

  test('update add 覆盖已有文件时不清掉显式 syncMode', () async {
    indexer.setSyncMode('v1', 'mods/a.jar', SyncMode.ignore);

    final response = await updateCommand([
      FileTask('mods/a.jar', FileTaskType.add, Uint8List.fromList([3, 4])),
    ]);

    expect(response.statusCode, HttpStatus.ok);
    expect(indexer.getBlobHash('v1', 'mods/a.jar'), isNot('hash-a'));
    expect(indexer.syncModeOf('v1', 'mods/a.jar'), SyncMode.ignore);
  });

  test('update rename 把显式 syncMode 带到新路径', () async {
    final hash = blob.storeFile(Uint8List.fromList([7, 8, 9]));
    indexer.addFile('v1', 'mods/renamed.jar', hash, syncMode: SyncMode.ignore);

    final response = await updateCommand([
      FileTask(
        'mods/renamed.jar',
        FileTaskType.rename,
        Uint8List.fromList(utf8.encode('mods/moved.jar')),
      ),
    ]);

    expect(response.statusCode, HttpStatus.ok);
    expect(indexer.getBlobHash('v1', 'mods/moved.jar'), hash);
    expect(indexer.syncModeOf('v1', 'mods/moved.jar'), SyncMode.ignore);
    expect(indexer.syncModeOf('v1', 'mods/renamed.jar'), isNull);
  });

  test('update changeSyncMode 命中索引行时改那一行', () async {
    final response = await updateCommand([
      FileTask(
        'mods/a.jar',
        FileTaskType.changeSyncMode,
        Uint8List.fromList(utf8.encode('ignore')),
      ),
    ]);

    expect(response.statusCode, HttpStatus.ok);
    expect(indexer.syncModeOf('v1', 'mods/a.jar'), SyncMode.ignore);
    // 命中了行就不该再落规则（规则里只有 setUp 预置的 a.jar）。
    expect(indexer.syncRules().keys, ['a.jar']);
  });
}
