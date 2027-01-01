import 'package:share/share.dart';

import 'api_client.dart';
import 'api_exception.dart';
import 'job_waiter.dart';
import '../models/buffer_summary.dart';
import '../models/buffer_task.dart';
import '../models/element_data.dart';
import '../models/file_content.dart';

class FileRepository {
  FileRepository({ApiClient? client}) : _client = client ?? ApiClient();

  final ApiClient _client;

  /// 上传前检查内容寻址 blob 是否已经存在；不存在时再走原始流 PUT。
  Future<bool> blobExists(String hash, {required int size}) async {
    final status = await _client.head(
      '${WireEndpoint.blobs}/$hash?${WireKey.size}=$size',
      authorize: true,
    );
    if (status == 200) {
      return true;
    }
    if (status == 404) {
      return false;
    }
    throw ApiException.http(status);
  }

  /// 用 `PUT /api/blobs/<sha256>` 上传原始字节。
  ///
  /// 这里不再把内容塞进 JSON；服务端边收边算哈希，落盘成功后返回同一哈希。
  Future<void> uploadBlob(String hash, List<int> bytes) async {
    final response = await _client.putBytes(
      '${WireEndpoint.blobs}/$hash?${WireKey.size}=${bytes.length}',
      bytes,
      authorize: true,
    );
    final data = response.unwrapEnvelope();
    if (data is Map) {
      if (data[WireKey.blobHash] != hash ||
          data[WireKey.size] != bytes.length) {
        throw StateError('服务端确认的 blob 哈希或大小与上传内容不一致。');
      }
    }
  }

  Future<List<ElementData>> list({
    required String path,
    String? version,
  }) async {
    final response = await _client.post(WireEndpoint.finder, {
      WireKey.command: WireCommand.fileList,
      WireKey.path: path,
      if (version != null && version.isNotEmpty) WireKey.version: version,
    }, authorize: true);

    final data = response.unwrapEnvelope() as Map<String, dynamic>;
    return [
      for (final element in data[WireKey.elements] as List<dynamic>)
        ElementData.fromJson(element as Map<String, dynamic>),
    ];
  }

  /// 在 [version] 的 [path] 目录下按文件名搜索 [query]。
  ///
  /// [scope] 决定搜索范围：全局 / 本层 / 下层（见 [FileSearchScope]）。
  /// 服务端只返回文件，每个结果的 [ElementData.path] 都是完整虚拟路径。
  Future<List<ElementData>> search({
    required String path,
    required String query,
    required FileSearchScope scope,
    String? version,
  }) async {
    final response = await _client.post(WireEndpoint.finder, {
      WireKey.command: WireCommand.fileSearch,
      WireKey.path: path,
      WireKey.query: query,
      WireKey.scope: scope.name,
      if (version != null && version.isNotEmpty) WireKey.version: version,
    }, authorize: true);

    final data = response.unwrapEnvelope() as Map<String, dynamic>;
    return [
      for (final element in data[WireKey.elements] as List<dynamic>)
        ElementData.fromJson(element as Map<String, dynamic>),
    ];
  }

  /// 读取 [path] 的文本内容，供在线编辑器使用。
  ///
  /// 二进制与超大文件只返回标志位，不返回内容（见 [FileContent]）。
  Future<FileContent> read({required String path, String? version}) async {
    final response = await _client.post(WireEndpoint.finder, {
      WireKey.command: WireCommand.fileRead,
      WireKey.path: path,
      if (version != null && version.isNotEmpty) WireKey.version: version,
    }, authorize: true);

    final data = response.unwrapEnvelope() as Map<String, dynamic>;
    return FileContent.fromJson(data);
  }

  /// 把任务直接上传到版本，返回服务端新建的版本名。
  ///
  /// 服务端会在 [version]（缺省当前版本）的快照基础上复制出一个新版本，
  /// 再应用任务并把当前版本指向它；[version] 本身不会被修改。
  Future<String> update(List<FileTask> tasks, {String? version}) async {
    final response = await _client.post(WireEndpoint.finder, {
      WireKey.command: WireCommand.fileUpdate,
      WireKey.tasks: tasksToBytes(tasks),
      if (version != null && version.isNotEmpty) WireKey.version: version,
    }, authorize: true);
    // 失败时 unwrapEnvelope 会抛 ApiException。
    final data = response.unwrapEnvelope() as Map<String, dynamic>;
    return data[WireKey.version] as String? ?? '';
  }

  /// 把任务上传到服务端缓冲区：只进缓冲区，不动版本快照。
  ///
  /// 客户端对比版本时看不到这些改动，要等缓冲区发布到版本后才生效。
  Future<void> updateToBuffer(List<FileTask> tasks, {String? version}) async {
    final response = await _client.post(WireEndpoint.buffer, {
      WireKey.command: WireCommand.bufferUpdate,
      WireKey.tasks: tasksToBytes(tasks),
      if (version != null && version.isNotEmpty) WireKey.version: version,
    }, authorize: true);
    response.unwrapEnvelope();
  }

  /// 所有版本的缓冲区摘要，供仪表盘展示“哪些版本还有未发布改动”。
  Future<List<BufferSummary>> listAllBuffers() async {
    final response = await _client.post(WireEndpoint.buffer, {
      WireKey.command: WireCommand.bufferList,
    }, authorize: true);

    final data = response.unwrapEnvelope() as Map<String, dynamic>;
    final buffers = data[WireKey.buffers] as List<dynamic>? ?? const [];
    return [
      for (final entry in buffers)
        BufferSummary.fromJson(entry as Map<String, dynamic>),
    ];
  }

  /// [version] 缓冲区里还没发布的改动；没有时返回空列表。
  Future<List<BufferTask>> listBuffer({String? version}) async {
    final response = await _client.post(WireEndpoint.buffer, {
      WireKey.command: WireCommand.bufferList,
      if (version != null && version.isNotEmpty) WireKey.version: version,
    }, authorize: true);

    final data = response.unwrapEnvelope() as Map<String, dynamic>;
    final buffers = data[WireKey.buffers] as List<dynamic>? ?? const [];
    for (final entry in buffers) {
      final buffer = entry as Map<String, dynamic>;
      if (version != null &&
          version.isNotEmpty &&
          buffer[WireKey.version] != version) {
        continue;
      }
      final tasks = buffer[WireKey.tasks] as List<dynamic>? ?? const [];
      return [
        for (final task in tasks)
          BufferTask.fromJson(task as Map<String, dynamic>),
      ];
    }
    return const [];
  }

  /// 把 [version] 的缓冲区发布到一个新版本。
  ///
  /// 服务端返回 202 + job，这里轮询到终态后返回
  /// `(applied: 应用的任务数, version: 新版本名)`；[version] 本身不会被修改。
  /// 兼容旧服务端直接返回最终结果的形状，页面调用方无需区分。
  Future<({int applied, String version, String name})> publishBuffer({
    String? version,
  }) async {
    final response = await _client.post(WireEndpoint.buffer, {
      WireKey.command: WireCommand.bufferPublish,
      if (version != null && version.isNotEmpty) WireKey.version: version,
    }, authorize: true);
    var data = response.unwrapEnvelope() as Map<String, dynamic>;
    final job = data[WireKey.job];
    if (job is Map) {
      data = await waitForJobResult(_client, Map<String, dynamic>.from(job));
    }
    return (
      applied: data[WireKey.applied] as int? ?? 0,
      version: data[WireKey.version] as String? ?? '',
      name: data[WireKey.name] as String? ?? '',
    );
  }

  /// 丢弃 [version] 的缓冲区，返回被丢掉的任务数。
  Future<int> discardBuffer({String? version}) async {
    final response = await _client.post(WireEndpoint.buffer, {
      WireKey.command: WireCommand.bufferDiscard,
      if (version != null && version.isNotEmpty) WireKey.version: version,
    }, authorize: true);
    final data = response.unwrapEnvelope() as Map<String, dynamic>;
    return data[WireKey.discarded] as int? ?? 0;
  }
}
