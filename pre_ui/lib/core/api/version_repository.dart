import 'package:share/share.dart';

import 'api_client.dart';

class VersionRepository {
  VersionRepository({ApiClient? client}) : _client = client ?? ApiClient();

  final ApiClient _client;

  /// 版本树 + 服务端当前版本（`currentVersion`，旧服务端没有这个字段时为空串）。
  Future<({List<VersionData> versions, String currentVersion})> list() async {
    final response = await _client.post(WireEndpoint.version, {
      WireKey.command: WireCommand.versionList,
    }, authorize: true);

    final data = response.unwrapEnvelope() as Map<String, dynamic>;
    return (
      versions: VersionData.fromJson(data[WireKey.versions] as List<dynamic>),
      currentVersion: data[WireKey.currentVersion] as String? ?? '',
    );
  }

  /// 把 [version] 设为服务端当前运行版本，返回服务端确认后的版本名。
  Future<String> setRunning(String version) async {
    final response = await _client.post(WireEndpoint.version, {
      WireKey.command: WireCommand.versionSetRunning,
      WireKey.version: version,
    }, authorize: true);

    final data = response.unwrapEnvelope() as Map<String, dynamic>;
    return data[WireKey.currentVersion] as String? ?? version;
  }

  /// 删除 [version] 以及版本树上从它派生出来的所有版本。
  ///
  /// 返回服务端实际删掉的版本名，以及删除后新的当前运行版本（可能为空串）。
  Future<({List<String> deleted, String currentVersion})> deleteVersionTree(
    String version,
  ) async {
    final response = await _client.post(WireEndpoint.version, {
      WireKey.command: WireCommand.versionDelete,
      WireKey.version: version,
    }, authorize: true);

    final data = response.unwrapEnvelope() as Map<String, dynamic>;
    return (
      deleted: (data[WireKey.deleted] as List<dynamic>? ?? const [])
          .cast<String>(),
      currentVersion: data[WireKey.currentVersion] as String? ?? '',
    );
  }
}
