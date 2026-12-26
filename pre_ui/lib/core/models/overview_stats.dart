import 'package:share/share.dart';

import 'download_stats.dart';

/// `/api/overview` 里单个版本的统计。
class VersionStats {
  const VersionStats({
    required this.version,
    required this.files,
    required this.bytes,
    required this.syncCounts,
    required this.topDirs,
    required this.largestFilePath,
    required this.largestFileBytes,
  });

  final String version;
  final int files;
  final int bytes;

  /// `must` / `optional` / `ignore` -> 文件数。
  final Map<String, int> syncCounts;

  /// 一级目录 -> 文件数（服务端只保留前几个）。
  final Map<String, int> topDirs;

  /// 该版本里最大的文件（相对路径与字节数）；没有文件时都是空/0。
  final String largestFilePath;
  final int largestFileBytes;

  factory VersionStats.fromJson(Map<String, dynamic> json) {
    final largest = json[WireKey.largestFile];
    final largestMap = largest is Map<String, dynamic>
        ? largest
        : const <String, dynamic>{};
    return VersionStats(
      version: json[WireKey.version] as String? ?? '',
      files: (json[WireKey.files] as num?)?.toInt() ?? 0,
      bytes: (json[WireKey.bytes] as num?)?.toInt() ?? 0,
      syncCounts: _intMap(json[WireKey.sync]),
      topDirs: _intMap(json[WireKey.topDirs]),
      largestFilePath: largestMap[WireKey.path] as String? ?? '',
      largestFileBytes: (largestMap[WireKey.bytes] as num?)?.toInt() ?? 0,
    );
  }

  int syncCount(String mode) => syncCounts[mode] ?? 0;

  static Map<String, int> _intMap(Object? value) {
    if (value is! Map) {
      return const {};
    }
    return {
      for (final entry in value.entries)
        '${entry.key}': (entry.value as num?)?.toInt() ?? 0,
    };
  }
}

/// `/api/overview` 的完整响应。
class OverviewStats {
  const OverviewStats({
    required this.startedAt,
    required this.uptimeSeconds,
    required this.httpsEnabled,
    required this.protocolVersion,
    required this.currentVersion,
    required this.versions,
    required this.blobs,
    required this.blobBytes,
    required this.referencedBytes,
    required this.dedupRatio,
    required this.defaultMode,
    required this.ruleCount,
    this.initialized = true,
    this.passwordIsDefault = false,
    this.downloads,
  });

  final DateTime? startedAt;
  final int uptimeSeconds;
  final bool httpsEnabled;

  /// 服务端的配置是不是现成的。
  ///
  /// `false` 表示服务端这次启动是自动生成的默认配置（没有密码/Minecraft
  /// 目录可用），UI 应该先引导用户完成首次配置。旧服务端不带这个字段，
  /// [fromJson] 按 `true` 处理，不会误弹引导。
  final bool initialized;

  /// 密码是否还是服务端自动生成的默认值。
  ///
  /// 默认密码写在 `config.toml` 里、从没改过，UI 要一直提示这个风险。
  final bool passwordIsDefault;

  final int protocolVersion;
  final String currentVersion;
  final List<VersionStats> versions;

  /// 磁盘上的 blob 数量与实际字节数。
  final int blobs;
  final int blobBytes;

  /// 所有版本引用到的字节数（同一个 blob 被多个版本引用会重复计）。
  final int referencedBytes;
  final double dedupRatio;

  /// 默认同步模式与按文件名规则数量。
  final String defaultMode;
  final int ruleCount;

  /// 下载活动；旧服务端没有这个字段时为 null。
  final DownloadStats? downloads;

  factory OverviewStats.fromJson(Map<String, dynamic> json) {
    final storage = json[WireKey.storage];
    final storageMap = storage is Map<String, dynamic>
        ? storage
        : const <String, dynamic>{};
    final rules = json[WireKey.rules];
    final rulesMap = rules is Map<String, dynamic>
        ? rules
        : const <String, dynamic>{};
    final versionList = json[WireKey.versions] as List<dynamic>? ?? const [];
    return OverviewStats(
      startedAt: DateTime.tryParse(json[WireKey.startedAt] as String? ?? ''),
      uptimeSeconds: (json[WireKey.uptimeSeconds] as num?)?.toInt() ?? 0,
      httpsEnabled: json[WireKey.httpsEnabled] as bool? ?? false,
      initialized: json[WireKey.initialized] as bool? ?? true,
      passwordIsDefault: json[WireKey.passwordIsDefault] as bool? ?? false,
      protocolVersion: (json[WireKey.protocolVersion] as num?)?.toInt() ?? 0,
      currentVersion: json[WireKey.currentVersion] as String? ?? '',
      versions: [
        for (final item in versionList)
          if (item is Map<String, dynamic>) VersionStats.fromJson(item),
      ],
      blobs: (storageMap[WireKey.blobs] as num?)?.toInt() ?? 0,
      blobBytes: (storageMap[WireKey.bytes] as num?)?.toInt() ?? 0,
      referencedBytes:
          (storageMap[WireKey.referencedBytes] as num?)?.toInt() ?? 0,
      dedupRatio: (storageMap[WireKey.dedupRatio] as num?)?.toDouble() ?? 0,
      defaultMode: rulesMap[WireKey.defaultMode] as String? ?? 'must',
      ruleCount: (rulesMap[WireKey.count] as num?)?.toInt() ?? 0,
      downloads: json[WireKey.downloads] is Map<String, dynamic>
          ? DownloadStats.fromJson(
              json[WireKey.downloads] as Map<String, dynamic>,
            )
          : null,
    );
  }

  VersionStats? statsFor(String version) {
    for (final stats in versions) {
      if (stats.version == version) {
        return stats;
      }
    }
    return null;
  }

  int get totalFiles {
    var total = 0;
    for (final stats in versions) {
      total += stats.files;
    }
    return total;
  }
}
