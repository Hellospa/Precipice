import 'dart:math' as math;

import 'package:pre_server/download_monitor.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';

/// 仪表盘概览：把版本索引、blob 存储和同步策略压成一次只读请求。
///
/// 这里刻意不返回 `minecraftDir` / `coveredDirs` 这类本机绝对路径——它们属于
/// 高级设置，需要二次验证后才能看。仪表盘只关心“有多少、多大、什么模式”。
Map<String, dynamic> buildOverview(ServerContext context) {
  final indexer = context.data['indexer'] as IndexerDatabase;
  final blob = context.data['blob'] as BlobStore;
  final blobStats = blob.stats;

  var referencedBytes = 0;
  final versions = <Map<String, dynamic>>[];
  for (final node in indexer.versionData) {
    final hashes = indexer.listFiles(node.version);
    final modes = indexer.syncModes(node.version);
    final syncCounts = {
      for (final mode in SyncMode.values) mode.name: 0,
    };
    final dirCounts = <String, int>{};
    var versionBytes = 0;
    var largestPath = '';
    var largestBytes = 0;

    for (final entry in hashes.entries) {
      final size = blob.sizeOf(entry.value);
      versionBytes += size;
      final mode = modes[entry.key] ?? indexer.defaultSyncMode;
      syncCounts[mode.name] = (syncCounts[mode.name] ?? 0) + 1;
      final dir = _topLevelDir(entry.key);
      dirCounts[dir] = (dirCounts[dir] ?? 0) + 1;
      if (size > largestBytes) {
        largestBytes = size;
        largestPath = entry.key;
      }
    }
    referencedBytes += versionBytes;

    final sortedDirs = dirCounts.entries.toList()
      ..sort((a, b) {
        final byCount = b.value.compareTo(a.value);
        return byCount != 0 ? byCount : a.key.compareTo(b.key);
      });
    versions.add({
      WireKey.version: node.version,
      WireKey.name: node.name,
      WireKey.files: hashes.length,
      WireKey.bytes: versionBytes,
      WireKey.sync: syncCounts,
      WireKey.topDirs: {
        for (final entry in sortedDirs.take(4)) entry.key: entry.value,
      },
      WireKey.largestFile: largestPath.isEmpty
          ? const <String, Object>{}
          : {WireKey.path: largestPath, WireKey.bytes: largestBytes},
    });
  }

  final httpsConfig = context.config[WireConfig.https];
  final httpsEnabled =
      httpsConfig is Map && httpsConfig[WireConfig.enabled] == true;
  final downloads = context.data['downloads'] as DownloadMonitor?;
  final uptime = DateTime.now().difference(context.startedAt);

  return {
    WireKey.startedAt: context.startedAt.toIso8601String(),
    WireKey.uptimeSeconds: math.max(0, uptime.inSeconds),
    WireKey.httpsEnabled: httpsEnabled,
    // false 表示这次启动自动生成了 config.toml，UI 据此引导首次配置。
    WireKey.initialized: context.initialized,
    // true 表示密码还是自动生成的默认值，UI 要提示尽快改掉。
    WireKey.passwordIsDefault: context.passwordIsDefault,
    WireKey.protocolVersion: Wire.protocolVersion,
    WireKey.currentVersion: indexer.currentVersion,
    WireKey.currentVersionName: indexer.currentVersionName,
    WireKey.versions: versions,
    WireKey.storage: {
      WireKey.blobs: blobStats.count,
      WireKey.bytes: blobStats.bytes,
      WireKey.referencedBytes: referencedBytes,
      WireKey.dedupRatio: referencedBytes <= 0
          ? 0.0
          : (1 - blobStats.bytes / referencedBytes).clamp(0.0, 1.0),
    },
    WireKey.rules: {
      WireKey.defaultMode: indexer.defaultSyncMode.name,
      WireKey.count: indexer.syncRules().length,
    },
    if (downloads != null) WireKey.downloads: downloads.snapshot(),
  };
}

/// 路径的一级目录；根目录文件统一归到空串（界面显示为“根目录”）。
String _topLevelDir(String path) {
  final index = path.indexOf('/');
  return index <= 0 ? '' : path.substring(0, index);
}
