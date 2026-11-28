import 'package:share/share.dart';

import 'api_client.dart';

/// 高级设置读取到的服务端配置摘要。
typedef AdvancedInfo = ({
  String minecraftDir,
  List<String> coveredDirs,
  int copyThreadCount,
  bool httpsEnabled,
  String currentVersion,
});

/// 二次验证后的短期提权会话。
typedef ElevationSession = ({String token, DateTime expiresAt});

/// 一次 copyFrom 的结果；[created] 为 false 表示内容没变化、没有生成新版本。
typedef CopyFromResult = ({String version, bool created});

/// `/api/advanced` 的客户端。
///
/// 普通请求走 20 秒超时；这里单独放宽到 12 分钟，因为 copyFrom 需要扫描
/// 整个 Minecraft 目录，文件多时远超普通接口的耗时。
class AdvancedRepository {
  AdvancedRepository({ApiClient? client})
    : _client = client ?? ApiClient(timeout: const Duration(minutes: 12));

  final ApiClient _client;

  Future<ElevationSession> reauth(String password) async {
    final response = await _client.post(WireEndpoint.advanced, {
      WireKey.command: WireCommand.advancedReauth,
      WireKey.password: password,
    }, authorize: true);

    final data = response.unwrapEnvelope() as Map<String, dynamic>;
    final token = data[WireKey.elevatedToken] as String? ?? '';
    final expiresAt = DateTime.tryParse(
      data[WireKey.elevationExpiresAt] as String? ?? '',
    );
    if (token.isEmpty || expiresAt == null) {
      throw StateError('服务端没有返回有效的提权 token。');
    }
    return (token: token, expiresAt: expiresAt);
  }

  Future<AdvancedInfo> info(String elevatedToken) async {
    final response = await _client.post(WireEndpoint.advanced, {
      WireKey.command: WireCommand.advancedInfo,
      WireKey.elevatedToken: elevatedToken,
    }, authorize: true);

    final data = response.unwrapEnvelope() as Map<String, dynamic>;
    final dirs = data[WireKey.coveredDirs] as List<dynamic>? ?? const [];
    return (
      minecraftDir: data[WireKey.minecraftDir] as String? ?? '',
      coveredDirs: dirs.cast<String>(),
      copyThreadCount: data[WireKey.copyThreadCount] as int? ?? 4,
      httpsEnabled: data[WireKey.httpsEnabled] as bool? ?? false,
      currentVersion: data[WireKey.currentVersion] as String? ?? '',
    );
  }

  Future<List<String>> addCoveredDir(String elevatedToken, String dir) async {
    final response = await _client.post(WireEndpoint.advanced, {
      WireKey.command: WireCommand.advancedAddCoveredDir,
      WireKey.elevatedToken: elevatedToken,
      WireKey.coveredDir: dir,
    }, authorize: true);
    return _coveredDirsOf(response);
  }

  Future<List<String>> removeCoveredDir(
    String elevatedToken,
    String dir,
  ) async {
    final response = await _client.post(WireEndpoint.advanced, {
      WireKey.command: WireCommand.advancedRemoveCoveredDir,
      WireKey.elevatedToken: elevatedToken,
      WireKey.coveredDir: dir,
    }, authorize: true);
    return _coveredDirsOf(response);
  }

  Future<String> setMinecraftDir(
    String elevatedToken,
    String minecraftDir,
  ) async {
    final response = await _client.post(WireEndpoint.advanced, {
      WireKey.command: WireCommand.advancedSetMinecraftDir,
      WireKey.elevatedToken: elevatedToken,
      WireKey.minecraftDir: minecraftDir,
    }, authorize: true);

    final data = response.unwrapEnvelope() as Map<String, dynamic>;
    return data[WireKey.minecraftDir] as String? ?? minecraftDir;
  }

  Future<CopyFromResult> copyFrom(String elevatedToken) async {
    final response = await _client.post(WireEndpoint.advanced, {
      WireKey.command: WireCommand.advancedCopyFrom,
      WireKey.elevatedToken: elevatedToken,
    }, authorize: true);

    final data = response.unwrapEnvelope() as Map<String, dynamic>;
    return (
      version: data[WireKey.version] as String? ?? '',
      created: data[WireKey.created] as bool? ?? false,
    );
  }

  Future<void> lock(String elevatedToken) async {
    await _client.post(WireEndpoint.advanced, {
      WireKey.command: WireCommand.advancedLock,
      WireKey.elevatedToken: elevatedToken,
    }, authorize: true);
  }

  List<String> _coveredDirsOf(ApiResponse response) {
    final data = response.unwrapEnvelope() as Map<String, dynamic>;
    final dirs = data[WireKey.coveredDirs] as List<dynamic>? ?? const [];
    return dirs.cast<String>();
  }
}
