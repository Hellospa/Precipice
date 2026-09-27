import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dart_frog/dart_frog.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/file_task.dart';
import 'package:share/share.dart';
import 'package:test/test.dart';

import '../routes/api/finder.dart' as route;

class _MockRequestContext extends Mock implements RequestContext {}

void main() {
  late Directory tempDir;
  late ServerContext serverContext;
  late IndexerDatabase indexer;
  late BlobStore blob;
  late SyncModeManager syncManager;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('finder_test');
    indexer = IndexerDatabase(tempDir.path)..init();
    indexer.currentVersion = 'v1';
    indexer
      ..addFile('v1', 'mods/a.jar', 'hash-a')
      ..addFile('v1', 'mods/sub/b.jar', 'hash-b')
      ..addFile('v1', 'config/c.toml', 'hash-c');
    blob = BlobStore(tempDir.path);
    syncManager = SyncModeManager()
      ..addSpecification('a.jar', SyncMode.optional);
    serverContext = ServerContext()
      ..config = {}
      ..addData('indexer', indexer)
      ..addData('blob', blob)
      ..addData('syncManager', syncManager);
  });

  tearDown(() {
    indexer.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  RequestContext context() {
    final ctx = _MockRequestContext();
    when(() => ctx.read<ServerContext>()).thenReturn(serverContext);
    return ctx;
  }

  test('list 根目录返回直接子项', () async {
    final response = route.list('', context());
    expect(response.statusCode, HttpStatus.ok);

    final body = jsonDecode(await response.body()) as Map<String, dynamic>;
    expect(body['version'], 'v1');
    expect(body['path'], '');
    final elements = (body['elements'] as List).cast<Map<String, dynamic>>();
    expect(elements.map((e) => e['name']), ['config', 'mods']);
    expect(elements.every((e) => e['isDirectory'] == true), isTrue);
  });

  test('list 子目录返回文件与文件夹，syncMode 按文件计算', () async {
    final response = route.list('mods/', context());
    expect(response.statusCode, HttpStatus.ok);

    final body = jsonDecode(await response.body()) as Map<String, dynamic>;
    final elements = (body['elements'] as List).cast<Map<String, dynamic>>();
    expect(elements.map((e) => e['name']), ['sub', 'a.jar']);
    expect(elements[0]['isDirectory'], isTrue);
    expect(elements[1]['isDirectory'], isFalse);
    expect(elements[1]['syncMode'], 'optional');
  });

  test('list 不存在的目录返回 404', () async {
    final response = route.list('nope', context());
    expect(response.statusCode, HttpStatus.notFound);
  });

  test('update add 写入 blob 和索引', () {
    final response = route.update(
      [
        FileTask(
          'mods/new.jar',
          FileTaskType.add,
          Uint8List.fromList([1, 2]),
        ),
      ],
      context(),
    );

    expect(response.statusCode, HttpStatus.ok);
    final hash = indexer.getBlobHash('v1', 'mods/new.jar');
    expect(hash, isNotNull);
    expect(blob.contains(hash!), isTrue);
  });

  test('update rename 保留内容', () {
    final hash = blob.storeFile(Uint8List.fromList([7, 8, 9]));
    indexer.addFile('v1', 'mods/old.jar', hash);

    final response = route.update(
      [
        FileTask(
          'mods/old.jar',
          FileTaskType.rename,
          Uint8List.fromList(utf8.encode('mods/new.jar')),
        ),
      ],
      context(),
    );

    expect(response.statusCode, HttpStatus.ok);
    expect(indexer.getBlobHash('v1', 'mods/old.jar'), isNull);
    expect(indexer.getBlobHash('v1', 'mods/new.jar'), hash);
  });

  test('update changeSyncMode 更新同步模式', () {
    final response = route.update(
      [
        FileTask(
          'b.jar',
          FileTaskType.changeSyncMode,
          Uint8List.fromList(utf8.encode('ignore')),
        ),
      ],
      context(),
    );

    expect(response.statusCode, HttpStatus.ok);
    expect(syncManager.getSyncMode('b.jar'), SyncMode.ignore);
  });

  test('update delete 只删指定文件', () {
    final response = route.update(
      [FileTask('mods/a.jar', FileTaskType.delete, Uint8List(0))],
      context(),
    );

    expect(response.statusCode, HttpStatus.ok);
    expect(indexer.getBlobHash('v1', 'mods/a.jar'), isNull);
    expect(indexer.getBlobHash('v1', 'mods/sub/b.jar'), 'hash-b');
    expect(indexer.getBlobHash('v1', 'config/c.toml'), 'hash-c');
  });

  test('update delete 目录时连整棵子树一起删', () {
    final response = route.update(
      [FileTask('mods', FileTaskType.delete, Uint8List(0))],
      context(),
    );

    expect(response.statusCode, HttpStatus.ok);
    expect(indexer.getBlobHash('v1', 'mods/a.jar'), isNull);
    expect(indexer.getBlobHash('v1', 'mods/sub/b.jar'), isNull);
    expect(indexer.getBlobHash('v1', 'config/c.toml'), 'hash-c');
  });

  test('update delete 目录不会误删同前缀的兄弟目录', () {
    indexer.addFile('v1', 'modsx/d.jar', 'hash-d');

    route.update(
      [FileTask('mods', FileTaskType.delete, Uint8List(0))],
      context(),
    );

    expect(indexer.getBlobHash('v1', 'mods/a.jar'), isNull);
    expect(indexer.getBlobHash('v1', 'modsx/d.jar'), 'hash-d');
  });

  test('update delete 目录时下划线按字面量匹配', () {
    indexer
      ..addFile('v1', 'mo_s/x.jar', 'hash-x')
      ..addFile('v1', 'moXs/y.jar', 'hash-y');

    route.update(
      [FileTask('mo_s', FileTaskType.delete, Uint8List(0))],
      context(),
    );

    expect(indexer.getBlobHash('v1', 'mo_s/x.jar'), isNull);
    expect(indexer.getBlobHash('v1', 'moXs/y.jar'), 'hash-y');
  });
}
