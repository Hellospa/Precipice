import 'package:share/share.dart';

import 'api_client.dart';
import 'job_waiter.dart';
import '../models/diff_counts.dart';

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

  /// 只改 [version]（ID）的显示名；返回服务端确认后的新名字。
  Future<String> rename(String version, String name) async {
    final response = await _client.post(WireEndpoint.version, {
      WireKey.command: WireCommand.versionRename,
      WireKey.version: version,
      WireKey.name: name,
    }, authorize: true);

    final data = response.unwrapEnvelope() as Map<String, dynamic>;
    return data[WireKey.name] as String? ?? name;
  }

  /// 把 [version] 恢复到服务器 Minecraft 目录（后台任务，完成后返回版本名）。
  Future<String> pushToMcServer(String version) async {
    final response = await _client.post(WireEndpoint.version, {
      WireKey.command: WireCommand.versionPushToMcServer,
      WireKey.version: version,
    }, authorize: true);
    var data = response.unwrapEnvelope() as Map<String, dynamic>;
    final job = data[WireKey.job];
    if (job is Map) {
      data = await waitForJobResult(_client, Map<String, dynamic>.from(job));
    }
    return data[WireKey.version] as String? ?? version;
  }

  /// [baseVersion] 到 [version] 的变更计数。
  ///
  /// 服务端同时会返回 `operations`，仪表盘只取 `counts`；版本很大时这次调用
  /// 仍然会构造完整操作列表，所以只在页面加载时算一次，不要拿它轮询。
  Future<DiffCounts> diff({
    required String version,
    required String baseVersion,
  }) async {
    final response = await _client.post(WireEndpoint.version, {
      WireKey.command: WireCommand.versionDiff,
      WireKey.version: version,
      WireKey.baseVersion: baseVersion,
    }, authorize: true);

    final data = response.unwrapEnvelope() as Map<String, dynamic>;
    return DiffCounts.fromJson(
      data[WireKey.counts] as Map<String, dynamic>? ?? const {},
    );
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
