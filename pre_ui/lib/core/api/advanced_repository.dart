import 'package:share/share.dart';

import 'api_client.dart';
import 'job_waiter.dart';

/// 高级设置读取到的服务端配置摘要。
typedef AdvancedInfo = ({
  String minecraftDir,
  List<String> coveredDirs,
  int copyThreadCount,
  bool httpsEnabled,
  bool passwordIsDefault,
  String currentVersion,
});

/// 二次验证后的短期提权会话。
typedef ElevationSession = ({String token, DateTime expiresAt});

/// 一次 copyFrom 的结果；[created] 为 false 表示内容没变化、没有生成新版本。
/// [version] 是版本 ID，[name] 是显示名。
typedef CopyFromResult = ({String version, String name, bool created});

/// `/api/advanced` 的客户端。
///
/// `copy_from` 现在是后台任务：入队请求立即返回 job，这里轮询任务状态直到完成
/// 并把 result 还原成 [CopyFromResult]。超时放宽到 12 分钟，主要留给仍然同步
/// 执行的目录扫描（scan_covered_dirs）。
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
      passwordIsDefault: data[WireKey.passwordIsDefault] as bool? ?? false,
      currentVersion: data[WireKey.currentVersion] as String? ?? '',
    );
  }

  /// 改管理员密码：服务端写回 `config.toml`，并让现有 token 全部失效。
  ///
  /// 调用方要准备好换新密码重新登录（[AuthRepository.login]）。
  Future<void> setPassword(String elevatedToken, String password) async {
    await _client.post(WireEndpoint.advanced, {
      WireKey.command: WireCommand.advancedSetPassword,
      WireKey.elevatedToken: elevatedToken,
      WireKey.password: password,
    }, authorize: true);
  }

  /// 扫描 [minecraftDir] 下可同步的目录。
  ///
  /// 返回「相对路径 -> 建议的同步模式（`must` / `optional`）」。不传
  /// [minecraftDir] 时扫服务端配置里已经存下来的目录。
  Future<Map<String, String>> scanCoveredDirs(
    String elevatedToken, {
    String? minecraftDir,
  }) async {
    final response = await _client.post(WireEndpoint.advanced, {
      WireKey.command: WireCommand.advancedScanCoveredDirs,
      WireKey.elevatedToken: elevatedToken,
      WireKey.minecraftDir: ?minecraftDir,
    }, authorize: true);

    final data = response.unwrapEnvelope() as Map<String, dynamic>;
    final possible = data[WireKey.possibleCoveredDirs];
    if (possible is! Map) {
      return const {};
    }
    return {
      for (final entry in possible.entries) '${entry.key}': '${entry.value}',
    };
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

    var data = response.unwrapEnvelope() as Map<String, dynamic>;
    final job = data[WireKey.job];
    if (job is Map) {
      data = await waitForJobResult(_client, Map<String, dynamic>.from(job));
    }
    return (
      version: data[WireKey.version] as String? ?? '',
      name:
          data[WireKey.name] as String? ??
          data[WireKey.version] as String? ??
          '',
      created: data[WireKey.created] as bool? ?? false,
    );
  }

  /// 首次配置做完：让服务端记住“已经配好了”，之后登录不再引导首次配置。
  ///
  /// 服务端要求 `minecraftDir` 已经设好，否则返回 400。
  Future<void> completeSetup(String elevatedToken) async {
    await _client.post(WireEndpoint.advanced, {
      WireKey.command: WireCommand.advancedCompleteSetup,
      WireKey.elevatedToken: elevatedToken,
    }, authorize: true);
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
