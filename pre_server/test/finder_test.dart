import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dart_frog/dart_frog.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/text_file.dart';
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
    indexer.versionData = [
      VersionData(
        version: 'v1',
        description: 'base',
        timestamp: DateTime(2026),
        childVersions: [],
      ),
    ];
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
    when(
      () => request.uri,
    ).thenReturn(Uri.parse('http://localhost/api/finder'));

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

  Future<Response> readCommand(String path, {String? version}) =>
      route.onRequest(
        context({
          WireKey.command: WireCommand.fileRead,
          WireKey.path: path,
          if (version != null && version.isNotEmpty) WireKey.version: version,
        }),
      );

  Future<Response> updateResponse(List<FileTask> tasks) => route.onRequest(
    context({
      WireKey.command: WireCommand.fileUpdate,
      WireKey.tasks: tasksToBytes(tasks),
    }),
  );

  /// 上传一条 update，返回服务端新建的版本名。
  Future<String> updateCommand(List<FileTask> tasks) async {
    final data = await dataOf(await updateResponse(tasks));
    final version = data[WireKey.version] as String;
    expect(version, startsWith('update-'));
    return version;
  }

  test('list 根目录返回直接子项', () async {
    final response = await listCommand('');
    expect(response.statusCode, HttpStatus.ok);

    final data = await dataOf(response);
    expect(data[WireKey.version], 'v1');
    expect(data[WireKey.path], '');
    final elements = (data[WireKey.elements] as List)
        .cast<Map<String, dynamic>>();
    expect(elements.map((e) => e[WireKey.name]), ['config', 'mods']);
    expect(elements.every((e) => e[WireKey.isDirectory] == true), isTrue);
  });

  test('list 子目录返回文件与文件夹，syncMode 按文件计算', () async {
    final response = await listCommand('mods/');
    expect(response.statusCode, HttpStatus.ok);

    final data = await dataOf(response);
    final elements = (data[WireKey.elements] as List)
        .cast<Map<String, dynamic>>();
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
    when(
      () => request.uri,
    ).thenReturn(Uri.parse('http://localhost/api/finder'));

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

  test('update add 写入新版本，原版本保持不变', () async {
    final version = await updateCommand([
      FileTask(
        'mods/new.jar',
        FileTaskType.add,
        Uint8List.fromList([1, 2]),
      ),
    ]);

    // 新版本的 blob 与索引行都在。
    final hash = indexer.getBlobHash(version, 'mods/new.jar');
    expect(hash, isNotNull);
    expect(blob.contains(hash!), isTrue);
    // 原版本没有被改动。
    expect(indexer.getBlobHash('v1', 'mods/new.jar'), isNull);
    // 版本树多了一个节点，当前版本指向它。
    expect(indexer.versionData.map((v) => v.version), ['v1', version]);
    expect(indexer.versionData.first.childVersions, [version]);
    expect(indexer.currentVersion, version);
    // 版本树已落盘：versions.json 里同样是这两个版本、current 指向新版本。
    final saved =
        jsonDecode(
              File('${tempDir.path}/indexer/versions.json').readAsStringSync(),
            )
            as Map<String, dynamic>;
    expect(saved['current'], version);
    expect(saved['versions'] as List, hasLength(2));
  });

  test('连续上传以上一次的新版本为基础继续分叉', () async {
    final v2 = await updateCommand([
      FileTask('mods/x.jar', FileTaskType.add, Uint8List.fromList([1])),
    ]);
    final v3 = await updateCommand([
      FileTask('mods/y.jar', FileTaskType.add, Uint8List.fromList([2])),
    ]);

    expect(v3, isNot(v2));
    // v3 基于 v2 复制：两轮上传的文件都在。
    expect(indexer.getBlobHash(v3, 'mods/x.jar'), isNotNull);
    expect(indexer.getBlobHash(v3, 'mods/y.jar'), isNotNull);
    // 版本树：v1 -> v2 -> v3。
    expect(indexer.versionData.map((v) => v.version), ['v1', v2, v3]);
    expect(indexer.versionData[1].childVersions, [v3]);
    expect(indexer.currentVersion, v3);
  });

  test('update rename 保留内容', () async {
    final hash = blob.storeFile(Uint8List.fromList([7, 8, 9]));
    indexer.addFile('v1', 'mods/old.jar', hash);

    final version = await updateCommand([
      FileTask(
        'mods/old.jar',
        FileTaskType.rename,
        Uint8List.fromList(utf8.encode('mods/new.jar')),
      ),
    ]);

    expect(indexer.getBlobHash(version, 'mods/old.jar'), isNull);
    expect(indexer.getBlobHash(version, 'mods/new.jar'), hash);
    // 原版本还是旧路径。
    expect(indexer.getBlobHash('v1', 'mods/old.jar'), hash);
  });

  test('update changeSyncMode 的路径不在索引里时落成规则', () async {
    final version = await updateCommand([
      FileTask(
        'later/b.jar',
        FileTaskType.changeSyncMode,
        Uint8List.fromList(utf8.encode('ignore')),
      ),
    ]);

    expect(version, startsWith('update-'));
    expect(indexer.syncRules()['b.jar'], SyncMode.ignore);
    expect(indexer.resolveSyncMode('mods/b.jar'), SyncMode.ignore);
  });

  test('update changeSyncMode 取值非法时返回 400，且不留半个版本', () async {
    final response = await updateResponse([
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
    // 复制出来的索引行被清掉，版本树也没有多节点。
    expect(indexer.versions(), ['v1']);
    expect(indexer.versionData.length, 1);
    expect(indexer.currentVersion, 'v1');
  });

  test('update delete 只删指定文件', () async {
    final version = await updateCommand([
      FileTask('mods/a.jar', FileTaskType.delete, Uint8List(0)),
    ]);

    expect(indexer.getBlobHash(version, 'mods/a.jar'), isNull);
    expect(indexer.getBlobHash(version, 'mods/sub/b.jar'), 'hash-b');
    expect(indexer.getBlobHash(version, 'config/c.toml'), 'hash-c');
    // 原版本不受影响。
    expect(indexer.getBlobHash('v1', 'mods/a.jar'), 'hash-a');
  });

  test('update delete 目录时连整棵子树一起删', () async {
    final version = await updateCommand([
      FileTask('mods', FileTaskType.delete, Uint8List(0)),
    ]);

    expect(indexer.getBlobHash(version, 'mods/a.jar'), isNull);
    expect(indexer.getBlobHash(version, 'mods/sub/b.jar'), isNull);
    expect(indexer.getBlobHash(version, 'config/c.toml'), 'hash-c');
    expect(indexer.getBlobHash('v1', 'mods/sub/b.jar'), 'hash-b');
  });

  test('update delete 目录不会误删同前缀的兄弟目录', () async {
    indexer.addFile('v1', 'modsx/d.jar', 'hash-d');

    final version = await updateCommand([
      FileTask('mods', FileTaskType.delete, Uint8List(0)),
    ]);

    expect(indexer.getBlobHash(version, 'mods/a.jar'), isNull);
    expect(indexer.getBlobHash(version, 'modsx/d.jar'), 'hash-d');
  });

  test('update delete 目录时下划线按字面量匹配', () async {
    indexer
      ..addFile('v1', 'mo_s/x.jar', 'hash-x')
      ..addFile('v1', 'moXs/y.jar', 'hash-y');

    final version = await updateCommand([
      FileTask('mo_s', FileTaskType.delete, Uint8List(0)),
    ]);

    expect(indexer.getBlobHash(version, 'mo_s/x.jar'), isNull);
    expect(indexer.getBlobHash(version, 'moXs/y.jar'), 'hash-y');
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

    final version = await updateCommand([
      FileTask('mods/a.jar', FileTaskType.add, Uint8List.fromList([3, 4])),
    ]);

    expect(indexer.getBlobHash(version, 'mods/a.jar'), isNot('hash-a'));
    expect(indexer.syncModeOf(version, 'mods/a.jar'), SyncMode.ignore);
  });

  test('update rename 把显式 syncMode 带到新路径', () async {
    final hash = blob.storeFile(Uint8List.fromList([7, 8, 9]));
    indexer.addFile('v1', 'mods/renamed.jar', hash, syncMode: SyncMode.ignore);

    final version = await updateCommand([
      FileTask(
        'mods/renamed.jar',
        FileTaskType.rename,
        Uint8List.fromList(utf8.encode('mods/moved.jar')),
      ),
    ]);

    expect(indexer.getBlobHash(version, 'mods/moved.jar'), hash);
    expect(indexer.syncModeOf(version, 'mods/moved.jar'), SyncMode.ignore);
    expect(indexer.syncModeOf(version, 'mods/renamed.jar'), isNull);
  });

  test('update changeSyncMode 命中索引行时改那一行', () async {
    final version = await updateCommand([
      FileTask(
        'mods/a.jar',
        FileTaskType.changeSyncMode,
        Uint8List.fromList(utf8.encode('ignore')),
      ),
    ]);

    expect(indexer.syncModeOf(version, 'mods/a.jar'), SyncMode.ignore);
    // 命中了行就不该再落规则（规则里只有 setUp 预置的 a.jar）。
    expect(indexer.syncRules().keys, ['a.jar']);
  });

  test('read 返回文本内容、字节数与可编辑标志', () async {
    const text = '你好，config！\nline 2';
    final bytes = Uint8List.fromList(utf8.encode(text));
    indexer.addFile('v1', 'config/readme.txt', blob.storeFile(bytes));

    final data = await dataOf(await readCommand('config/readme.txt'));

    expect(data[WireKey.version], 'v1');
    expect(data[WireKey.path], 'config/readme.txt');
    expect(data[WireKey.content], text);
    expect(data[WireKey.binary], isFalse);
    expect(data[WireKey.tooLarge], isFalse);
    expect(data[WireKey.size], bytes.length);
  });

  test('read 对二进制文件只返回标志位，不返回内容', () async {
    final bytes = Uint8List.fromList([0x50, 0x4B, 0x03, 0x04, 0x00, 0xFF]);
    indexer.addFile('v1', 'mods/a.jar', blob.storeFile(bytes));

    final data = await dataOf(await readCommand('mods/a.jar'));

    expect(data[WireKey.binary], isTrue);
    expect(data[WireKey.tooLarge], isFalse);
    expect(data[WireKey.size], bytes.length);
    expect(data.containsKey(WireKey.content), isFalse);
  });

  test('read 对不是合法 UTF-8 的内容也判定为二进制', () async {
    final bytes = Uint8List.fromList([0xC3, 0x28]);
    indexer.addFile('v1', 'mods/raw.dat', blob.storeFile(bytes));

    final data = await dataOf(await readCommand('mods/raw.dat'));

    expect(data[WireKey.binary], isTrue);
    expect(data.containsKey(WireKey.content), isFalse);
  });

  test('read 超过大小上限的文件只返回 tooLarge', () async {
    final bytes = Uint8List(maxEditableFileBytes + 1)
      ..fillRange(0, maxEditableFileBytes + 1, 0x61);
    indexer.addFile('v1', 'config/huge.txt', blob.storeFile(bytes));

    final data = await dataOf(await readCommand('config/huge.txt'));

    expect(data[WireKey.tooLarge], isTrue);
    expect(data[WireKey.binary], isFalse);
    expect(data[WireKey.size], bytes.length);
    expect(data.containsKey(WireKey.content), isFalse);
  });

  test('read 不存在的文件返回 404', () async {
    final response = await readCommand('config/missing.txt');

    expect(response.statusCode, HttpStatus.notFound);
    final body = jsonDecode(await response.body()) as Map<String, dynamic>;
    final error = body[WireKey.error] as Map<String, dynamic>;
    expect(error[WireKey.code], WireError.notFound);
  });

  test('read 缺少 path 时返回 400', () async {
    final response = await route.onRequest(
      context({WireKey.command: WireCommand.fileRead}),
    );

    expect(response.statusCode, HttpStatus.badRequest);
    final body = jsonDecode(await response.body()) as Map<String, dynamic>;
    final error = body[WireKey.error] as Map<String, dynamic>;
    expect(error[WireKey.code], WireError.invalidArgument);
  });

  test('update addByHash 引用已上传的 blob，不携带文件内容', () async {
    final bytes = Uint8List.fromList([5, 6, 7, 8]);
    final hash = blob.storeFile(bytes);

    final version = await updateCommand([
      FileTask(
        'mods/ref.jar',
        FileTaskType.addByHash,
        Uint8List.fromList(utf8.encode(hash)),
      ),
    ]);

    expect(indexer.getBlobHash(version, 'mods/ref.jar'), hash);
    expect(blob.getFile(hash)!.readAsBytesSync(), bytes);
  });

  test('update modifyByHash 引用缺失 blob 返回 400 且不留下半个版本', () async {
    final missingHash = List.filled(64, 'a').join();
    final beforeVersions = indexer.versionData.map((v) => v.version).toList();
    final beforeCurrent = indexer.currentVersion;

    final response = await updateResponse([
      FileTask(
        'mods/a.jar',
        FileTaskType.modifyByHash,
        Uint8List.fromList(utf8.encode(missingHash)),
      ),
    ]);

    expect(response.statusCode, HttpStatus.badRequest);
    final body = jsonDecode(await response.body()) as Map<String, dynamic>;
    final error = body[WireKey.error] as Map<String, dynamic>;
    expect(error[WireKey.code], WireError.invalidArgument);
    expect(indexer.versionData.map((v) => v.version), beforeVersions);
    expect(indexer.currentVersion, beforeCurrent);
    expect(indexer.listFiles('v1').containsKey('mods/a.jar'), isTrue);
  });

  test('update 携带哈希引用但格式非法时返回 400', () async {
    final response = await updateResponse([
      FileTask(
        'mods/bad.jar',
        FileTaskType.addByHash,
        Uint8List.fromList(utf8.encode('not-a-sha256')),
      ),
    ]);

    expect(response.statusCode, HttpStatus.badRequest);
    final body = jsonDecode(await response.body()) as Map<String, dynamic>;
    final error = body[WireKey.error] as Map<String, dynamic>;
    expect(error[WireKey.code], WireError.invalidArgument);
  });
}
