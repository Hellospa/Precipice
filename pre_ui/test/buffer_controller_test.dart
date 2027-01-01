import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/core/api/file_repository.dart';
import 'package:pre_ui/core/controllers/buffer_controller.dart';
import 'package:pre_ui/core/models/buffer_task.dart';

/// 只实现缓冲区三个接口的假仓库：发布/丢弃后自己把内容清空，模拟服务端行为。
class _FakeBufferRepository extends FileRepository {
  _FakeBufferRepository({List<BufferTask> tasks = const []})
    : _tasks = List.of(tasks);

  List<BufferTask> _tasks;
  String? listVersion;
  String? publishedVersion;
  String? discardedVersion;
  int listCalls = 0;

  @override
  Future<List<BufferTask>> listBuffer({String? version}) async {
    listCalls++;
    listVersion = version;
    return List.of(_tasks);
  }

  @override
  Future<({int applied, String version, String name})> publishBuffer({
    String? version,
  }) async {
    publishedVersion = version;
    final count = _tasks.length;
    _tasks = [];
    return (applied: count, version: 'update-1', name: 'update-1');
  }

  @override
  Future<int> discardBuffer({String? version}) async {
    discardedVersion = version;
    final count = _tasks.length;
    _tasks = [];
    return count;
  }
}

BufferTask _task(String path, {String operation = 'add'}) =>
    BufferTask(path: path, operation: operation);

void main() {
  late _FakeBufferRepository repository;
  late BufferController controller;

  setUp(() {
    repository = _FakeBufferRepository(
      tasks: [
        _task('mods/a.jar'),
        _task('mods/b.jar', operation: 'delete'),
      ],
    );
    controller = BufferController(repository: repository);
  });

  tearDown(() {
    controller.dispose();
  });

  test('refresh 按版本拉取待发布改动', () async {
    await controller.refresh('v1');

    expect(repository.listVersion, 'v1');
    expect(controller.version, 'v1');
    expect(controller.pending, 2);
    expect(controller.hasPending, isTrue);
    expect(controller.loading, isFalse);
  });

  test('refresh 空版本直接清空，不发请求', () async {
    await controller.refresh('v1');
    await controller.refresh('');

    expect(controller.pending, 0);
    expect(repository.listCalls, 1);
  });

  test('publish 发布当前版本，成功后切到新版本并清空缓冲区', () async {
    await controller.refresh('v1');

    final result = await controller.publish();

    expect(result.applied, 2);
    expect(result.version, 'update-1');
    expect(repository.publishedVersion, 'v1');
    // 缓冲区跟着切到服务端新建的版本（新版本的缓冲区是空的）。
    expect(controller.version, 'update-1');
    expect(controller.pending, 0);
    expect(controller.busy, isFalse);
  });

  test('discard 丢弃当前版本，成功后缓冲区刷新为空', () async {
    await controller.refresh('v1');

    final discarded = await controller.discard();

    expect(discarded, 2);
    expect(repository.discardedVersion, 'v1');
    expect(controller.pending, 0);
  });

  test('空版本 publish/discard 不调用服务端', () async {
    expect((await controller.publish()).applied, 0);
    expect(await controller.discard(), 0);
    expect(repository.publishedVersion, isNull);
    expect(repository.discardedVersion, isNull);
  });
}
