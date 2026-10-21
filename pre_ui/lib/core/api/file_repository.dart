import 'package:share/share.dart';

import 'api_client.dart';
import '../models/element_data.dart';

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

  Future<void> update(List<FileTask> tasks, {String? version}) async {
    final response = await _client.post(WireEndpoint.finder, {
      WireKey.command: WireCommand.fileUpdate,
      WireKey.tasks: tasksToBytes(tasks),
      if (version != null && version.isNotEmpty) WireKey.version: version,
    }, authorize: true);
    // 只关心是否成功：失败时 unwrapEnvelope 会抛 ApiException。
    response.unwrapEnvelope();
  }
}
