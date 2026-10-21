import 'package:share/share.dart';

import 'api_client.dart';

class VersionRepository {
  VersionRepository({ApiClient? client}) : _client = client ?? ApiClient();

  final ApiClient _client;

  Future<List<VersionData>> list() async {
    final response = await _client.post(WireEndpoint.version, {
      WireKey.command: WireCommand.versionList,
    }, authorize: true);

    final data = response.unwrapEnvelope() as Map<String, dynamic>;
    return VersionData.fromJson(data[WireKey.versions] as List<dynamic>);
  }
}
