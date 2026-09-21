import 'dart:convert';

import 'package:share/share.dart';

import 'api_client.dart';
import 'api_exception.dart';
import '../models/element_data.dart';

class FileRepository {
  FileRepository({ApiClient? client}) : _client = client ?? ApiClient();

  final ApiClient _client;

  Future<List<ElementData>> list({
    required String path,
    String? version,
  }) async {
    final response = await _client.post('api/finder', {
      'path': path,
      'command': 'list',
      if (version != null && version.isNotEmpty) 'version': version,
    }, authorize: true);
    if (!response.ok) {
      throw ApiException.http(response.statusCode);
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return (data['elements'] as List<dynamic>)
        .map((e) => ElementData.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> update(List<FileTask> tasks, {String? version}) async {
    final response = await _client.post('api/finder', {
      'command': 'update',
      'tasks': tasksToBytes(tasks),
      if (version != null && version.isNotEmpty) 'version': version,
    }, authorize: true);
    if (!response.ok) {
      throw ApiException.http(response.statusCode);
    }
  }
}
