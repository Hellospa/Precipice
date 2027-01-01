import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dart_frog/dart_frog.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pre_server/buffer_store.dart';
import 'package:pre_server/job_handlers.dart';
import 'package:pre_server/job_manager.dart';
import 'package:pre_server/job_store.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';
import 'package:test/test.dart';

import '../../routes/api/buffer.dart' as route;

class _MockRequestContext extends Mock implements RequestContext {}

class _MockRequest extends Mock implements Request {}

Uint8List _text(String text) => Uint8List.fromList(utf8.encode(text));

void main() {
  late Directory tempDir;
  late ServerContext serverContext;
  late IndexerDatabase indexer;
  late BlobStore blob;
  late BufferStore buffer;
  late JobManager jobs;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('buffer_route_test');
    indexer = IndexerDatabase(tempDir.path)
      ..init()
      ..currentVersion = 'v1'
      ..versionData = [
        VersionData(
          version: 'v1',
          description: 'base',
          timestamp: DateTime(2026),
          childVersions: [],
        ),
      ]
      ..addFile('v1', 'mods/a.jar', 'hash-a')
      ..addFile('v1', 'mods/sub/b.jar', 'hash-b');
    blob = BlobStore(tempDir.path);
    // 基准版本预置行引用的 blob 必须存在（发布会校验完整索引引用）。
    Directory('${tempDir.path}/blob').createSync(recursive: true);
    for (final hash in ['hash-a', 'hash-b']) {
      File('${tempDir.path}/blob/$hash.blob').writeAsBytesSync([1]);
    }
    buffer = BufferStore(tempDir.path);
    serverContext = ServerContext()
      ..config = {}
      ..addData('indexer', indexer)
      ..addData('blob', blob)
      ..addData('buffer', buffer);
    jobs = JobManager(JobStore(tempDir.path)..open());
    registerDefaultJobHandlers(jobs, serverContext);
    serverContext.addData('jobs', jobs);
  });

  tearDown(() {
    jobs.shutdown();
    buffer.close();
    indexer.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  /// 造一个走 `/api/buffer` 的 POST 请求上下文。
  RequestContext context(Map<String, dynamic> body, {String? raw}) {
    final request = _MockRequest();
    when(() => request.method).thenReturn(HttpMethod.post);
    when(request.body).thenAnswer((_) async => raw ?? jsonEncode(body));
    when(
      () => request.uri,
    ).thenReturn(Uri.parse('http://localhost/api/buffer'));

    final ctx = _MockRequestContext();
    when(() => ctx.read<ServerContext>()).thenReturn(serverContext);
    when(() => ctx.request).thenReturn(request);
    return ctx;
  }

  /// 解析统一信封，返回 data 部分；失败时把 error 打印出来便于定位。
  Future<Map<String, dynamic>> dataOf(Response response) async {
    final body = jsonDecode(await response.body()) as Map<String, dynamic>;
    if (body[WireKey.ok] != true) {
      fail('响应的不是成功信封：$body');
    }
    return body[WireKey.data] as Map<String, dynamic>;
  }

  Future<Response> send(
    String command, {
    Map<String, dynamic> extra = const {},
  }) {
    return route.onRequest(
      context({WireKey.command: command, ...extra}),
    );
  }

  Future<Response> update(List<FileTask> tasks, {String? version}) {
    return send(
      WireCommand.bufferUpdate,
      extra: {
        WireKey.tasks: tasksToBytes(tasks),
        if (version != null) WireKey.version: version,
      },
    );
  }

  Future<Response> list({String? version}) {
    return send(
      WireCommand.bufferList,
      extra: {if (version != null) WireKey.version: version},
    );
  }

  Future<Response> publish({String? version}) {
    return send(
      WireCommand.bufferPublish,
      extra: {if (version != null) WireKey.version: version},
    );
  }

  /// 发布接口返回 202 + job；等任务终态后取 result（形状与旧同步接口一致）。
  Future<Map<String, dynamic>> publishResult({String? version}) async {
    final response = await publish(version: version);
    expect(response.statusCode, HttpStatus.accepted);
    final data = await dataOf(response);
    final job = Map<String, dynamic>.from(data[WireKey.job] as Map);
    final done = await jobs.waitForJob(job[WireKey.id] as int);
    expect(done.status, WireJobStatus.succeeded, reason: done.errorMessage);
    return done.result!;
  }

  Future<Response> discard({String? version}) {
    return send(
      WireCommand.bufferDiscard,
      extra: {if (version != null) WireKey.version: version},
    );
  }

  test('update 只写缓冲区，版本快照保持不变', () async {
    final response = await update([
      FileTask('mods/new.jar', FileTaskType.add, _text('new')),
    ]);

    expect(response.statusCode, HttpStatus.ok);
    final data = await dataOf(response);
    expect(data[WireKey.version], 'v1');
    expect(data[WireKey.pending], 1);

    // 版本里没有新文件，缓冲区里有。
    expect(indexer.getBlobHash('v1', 'mods/new.jar'), isNull);
    expect(buffer.pendingTasks('v1').single.path, 'mods/new.jar');
  });

  test('update 对同一路径的重复上传做归并', () async {
    await update([
      FileTask('mods/new.jar', FileTaskType.add, _text('new')),
    ]);
    final response = await update([
      FileTask('mods/new.jar', FileTaskType.delete, Uint8List(0)),
    ]);

    final data = await dataOf(response);
    expect(data[WireKey.pending], 1);
    expect(buffer.pendingTasks('v1').single.type, FileTaskType.delete);
  });

  test('list 返回缓冲区里的任务细节', () async {
    await update([
      FileTask('mods/a.jar', FileTaskType.changeSyncMode, _text('ignore')),
    ]);

    final data = await dataOf(await list(version: 'v1'));
    final entry =
        (data[WireKey.buffers] as List).single as Map<String, dynamic>;
    expect(entry[WireKey.version], 'v1');
    expect(entry[WireKey.pending], 1);
    expect(entry[WireKey.updatedAt], isA<String>());
    final task = (entry[WireKey.tasks] as List).single as Map<String, dynamic>;
    expect(task[WireKey.path], 'mods/a.jar');
    expect(task[WireKey.operation], 'changeSyncMode');
    expect(task[WireKey.syncMode], 'ignore');
  });

  test('list 不带 version 时列出所有版本', () async {
    await update([
      FileTask('mods/a.jar', FileTaskType.add, _text('a')),
    ], version: 'v1');
    await update([
      FileTask('mods/b.jar', FileTaskType.add, _text('b')),
    ], version: 'v2');

    final data = await dataOf(await list());
    final versions = [
      for (final entry in (data[WireKey.buffers] as List))
        (entry as Map<String, dynamic>)[WireKey.version],
    ];
    expect(versions, containsAll(['v1', 'v2']));
  });

  test('publish 生成新版本并清空缓冲区，原版本保持不变', () async {
    await update([
      FileTask('mods/new.jar', FileTaskType.add, Uint8List.fromList([1, 2])),
    ]);

    final data = await publishResult(version: 'v1');
    final version = data[WireKey.version] as String;
    expect(data[WireKey.name], startsWith('update-'));
    expect(data[WireKey.applied], 1);

    // 新版本里有改动，原版本没有。
    final hash = indexer.getBlobHash(version, 'mods/new.jar');
    expect(hash, isNotNull);
    expect(blob.getFile(hash!)!.readAsBytesSync(), [1, 2]);
    expect(indexer.getBlobHash('v1', 'mods/new.jar'), isNull);
    // 版本树多了节点，当前版本指向它。
    expect(indexer.versionData.map((v) => v.version), ['v1', version]);
    expect(indexer.currentVersion, version);
    expect(buffer.pendingTasks('v1'), isEmpty);
  });

  test('publish 的删除任务会连整棵子树一起删', () async {
    await update([
      FileTask('mods', FileTaskType.delete, Uint8List(0)),
    ]);

    final data = await publishResult(version: 'v1');
    final version = data[WireKey.version] as String;

    expect(indexer.getBlobHash(version, 'mods/a.jar'), isNull);
    expect(indexer.getBlobHash(version, 'mods/sub/b.jar'), isNull);
    // 原版本仍然完整。
    expect(indexer.getBlobHash('v1', 'mods/a.jar'), 'hash-a');
  });

  test('publish 的同步模式任务写进新版本', () async {
    await update([
      FileTask('mods/a.jar', FileTaskType.changeSyncMode, _text('ignore')),
    ]);

    final data = await publishResult(version: 'v1');
    final version = data[WireKey.version] as String;

    expect(indexer.syncModeOf(version, 'mods/a.jar'), SyncMode.ignore);
    expect(indexer.syncModeOf('v1', 'mods/a.jar'), isNot(SyncMode.ignore));
  });

  test('缓冲区按版本隔离，发布会清空对应版本', () async {
    await update([
      FileTask('mods/a.jar', FileTaskType.add, _text('a')),
    ], version: 'v1');
    await update([
      FileTask('mods/b.jar', FileTaskType.add, _text('b')),
    ], version: 'v2');

    final data = await publishResult(version: 'v1');
    final version = data[WireKey.version] as String;

    expect(buffer.pendingTasks('v1'), isEmpty);
    expect(buffer.pendingTasks('v2'), hasLength(1));
    expect(indexer.getBlobHash(version, 'mods/a.jar'), isNotNull);
    expect(indexer.getBlobHash('v2', 'mods/b.jar'), isNull);
  });

  test('publish 空缓冲区返回 applied 0，不生成新版本', () async {
    final data = await publishResult(version: 'v1');
    expect(data[WireKey.applied], 0);
    expect(data[WireKey.version], 'v1');
    expect(indexer.versionData.length, 1);
  });

  test('discard 返回丢弃数量并清空缓冲区', () async {
    await update([
      FileTask('mods/a.jar', FileTaskType.add, _text('a')),
      FileTask('mods/b.jar', FileTaskType.add, _text('b')),
    ]);

    final data = await dataOf(await discard(version: 'v1'));
    expect(data[WireKey.discarded], 2);
    expect(buffer.pendingTasks('v1'), isEmpty);
  });

  test('未知 command 返回 400 invalid_command', () async {
    final response = await send('nope');
    expect(response.statusCode, HttpStatus.badRequest);

    final body = jsonDecode(await response.body()) as Map<String, dynamic>;
    final error = body[WireKey.error] as Map<String, dynamic>;
    expect(error[WireKey.code], WireError.invalidCommand);
  });

  test('tasks 字节损坏时返回 400 而不是 500', () async {
    final response = await send(
      WireCommand.bufferUpdate,
      extra: {
        WireKey.tasks: [10, 2],
      },
    );

    expect(response.statusCode, HttpStatus.badRequest);
    final body = jsonDecode(await response.body()) as Map<String, dynamic>;
    final error = body[WireKey.error] as Map<String, dynamic>;
    expect(error[WireKey.code], WireError.invalidArgument);
  });

  test('addByHash 任务只引用已上传 blob，buffer list 仍显示为 add', () async {
    final bytes = Uint8List.fromList([9, 8, 7]);
    final hash = blob.storeFile(bytes);
    await update([
      FileTask(
        'mods/hashed.jar',
        FileTaskType.addByHash,
        Uint8List.fromList(utf8.encode(hash)),
      ),
    ]);

    final listed = await dataOf(await list(version: 'v1'));
    final entry =
        (listed[WireKey.buffers] as List).single as Map<String, dynamic>;
    final task = (entry[WireKey.tasks] as List).single as Map<String, dynamic>;
    expect(task[WireKey.operation], 'add');
    expect(buffer.pendingTasks('v1').single.type, FileTaskType.addByHash);

    final result = await publishResult(version: 'v1');
    final version = result[WireKey.version] as String;
    expect(indexer.getBlobHash(version, 'mods/hashed.jar'), hash);
    expect(blob.getFile(hash)!.readAsBytesSync(), bytes);
  });

  test('后台任务进行中时拒绝写请求（409 job_in_progress），读请求仍可用', () async {
    final gate = Completer<void>();
    jobs.register('test_block', (job, progress) async {
      await gate.future;
      return {};
    });
    jobs.enqueue('test_block', {});

    final rejected = await update([
      FileTask('mods/new.jar', FileTaskType.add, _text('new')),
    ]);
    expect(rejected.statusCode, HttpStatus.conflict);
    final body = jsonDecode(await rejected.body()) as Map<String, dynamic>;
    final error = body[WireKey.error] as Map<String, dynamic>;
    expect(error[WireKey.code], WireError.jobInProgress);
    expect(buffer.pendingTasks('v1'), isEmpty);

    final readable = await list(version: 'v1');
    expect(readable.statusCode, HttpStatus.ok);

    gate.complete();
    await jobs.waitForIdle();
  });
}
