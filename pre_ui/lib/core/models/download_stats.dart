import 'package:share/share.dart';

/// 一条正在进行的下载。
class ActiveDownloadInfo {
  const ActiveDownloadInfo({
    required this.version,
    required this.paths,
    required this.bytes,
    required this.totalBytes,
    required this.startedAt,
  });

  final String version;
  final int paths;
  final int bytes;
  final int totalBytes;
  final DateTime? startedAt;

  double get progress {
    if (totalBytes <= 0) {
      return 0;
    }
    return (bytes / totalBytes).clamp(0.0, 1.0);
  }

  factory ActiveDownloadInfo.fromJson(Map<String, dynamic> json) {
    return ActiveDownloadInfo(
      version: json[WireKey.version] as String? ?? '',
      paths: (json[WireKey.paths] as num?)?.toInt() ?? 0,
      bytes: (json[WireKey.bytes] as num?)?.toInt() ?? 0,
      totalBytes: (json[WireKey.totalBytes] as num?)?.toInt() ?? 0,
      startedAt: DateTime.tryParse(json[WireKey.startedAt] as String? ?? ''),
    );
  }

  static List<ActiveDownloadInfo> listFrom(Object? value) {
    if (value is! List) {
      return const [];
    }
    return [
      for (final item in value)
        if (item is Map<String, dynamic>) ActiveDownloadInfo.fromJson(item),
    ];
  }
}

/// 进行中的下载集合，单独给健康条和下载卡使用。
class ActiveDownloads {
  const ActiveDownloads({required this.active, required this.items});

  static const empty = ActiveDownloads(active: 0, items: []);

  final int active;
  final List<ActiveDownloadInfo> items;

  factory ActiveDownloads.fromJson(Map<String, dynamic> json) {
    return ActiveDownloads(
      active: (json[WireKey.active] as num?)?.toInt() ?? 0,
      items: ActiveDownloadInfo.listFrom(json[WireKey.items]),
    );
  }
}

/// `/api/overview` 的 `downloads` / `/api/downloads` 的完整下载统计。
class DownloadStats {
  const DownloadStats({
    required this.active,
    required this.items,
    required this.totalDownloads,
    required this.totalBytes,
    required this.todayDownloads,
    required this.todayBytes,
    required this.weekDownloads,
    required this.weekBytes,
    required this.lastAt,
  });

  static const empty = DownloadStats(
    active: 0,
    items: [],
    totalDownloads: 0,
    totalBytes: 0,
    todayDownloads: 0,
    todayBytes: 0,
    weekDownloads: 0,
    weekBytes: 0,
    lastAt: null,
  );

  final int active;
  final List<ActiveDownloadInfo> items;
  final int totalDownloads;
  final int totalBytes;
  final int todayDownloads;
  final int todayBytes;
  final int weekDownloads;
  final int weekBytes;
  final DateTime? lastAt;

  ActiveDownloads get activeDownloads =>
      ActiveDownloads(active: active, items: items);

  factory DownloadStats.fromJson(Map<String, dynamic> json) {
    return DownloadStats(
      active: (json[WireKey.active] as num?)?.toInt() ?? 0,
      items: ActiveDownloadInfo.listFrom(json[WireKey.items]),
      totalDownloads: (json[WireKey.totalDownloads] as num?)?.toInt() ?? 0,
      totalBytes: (json[WireKey.totalDownloadBytes] as num?)?.toInt() ?? 0,
      todayDownloads: (json[WireKey.todayDownloads] as num?)?.toInt() ?? 0,
      todayBytes: (json[WireKey.todayDownloadBytes] as num?)?.toInt() ?? 0,
      weekDownloads: (json[WireKey.weekDownloads] as num?)?.toInt() ?? 0,
      weekBytes: (json[WireKey.weekDownloadBytes] as num?)?.toInt() ?? 0,
      lastAt: DateTime.tryParse(json[WireKey.lastDownloadAt] as String? ?? ''),
    );
  }
}
