import 'dart:convert';

import 'package:share/version_data.dart';

import 'api_client.dart';
import 'api_exception.dart';

class VersionRepository {
  VersionRepository({ApiClient? client}) : _client = client ?? ApiClient();

  final ApiClient _client;

  Future<List<VersionData>> list() async {
    final response = await _client.post('api/version', {
      'command': 'list',
    }, authorize: true);
    if (!response.ok) {
      throw ApiException.http(response.statusCode);
    }
    return VersionData.fromJson(jsonDecode(response.body) as List<dynamic>);
  }
}
