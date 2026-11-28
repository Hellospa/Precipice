import 'package:share/share.dart';

import 'api_client.dart';
import '../models/buffer_task.dart';
import '../models/element_data.dart';
import '../models/file_content.dart';

class FileRepository {
  FileRepository({ApiClient? client}) : _client = client ?? ApiClient();

  final ApiClient _client;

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
  /// 返回 `(applied: 应用的任务数, version: 新版本名)`；[version] 本身不会被修改。
  /// 缓冲区为空时服务端不建新版本，`version` 原样返回。
  Future<({int applied, String version})> publishBuffer({
    String? version,
  }) async {
    final response = await _client.post(WireEndpoint.buffer, {
      WireKey.command: WireCommand.bufferPublish,
      if (version != null && version.isNotEmpty) WireKey.version: version,
    }, authorize: true);
    final data = response.unwrapEnvelope() as Map<String, dynamic>;
    return (
      applied: data[WireKey.applied] as int? ?? 0,
      version: data[WireKey.version] as String? ?? '',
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
