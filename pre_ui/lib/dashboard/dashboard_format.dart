import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:share/share.dart';

/// 版本来源的粗分类，只用于时间线上的小标签。
enum VersionKind { sync, web, other }

VersionKind kindOf(VersionData version) {
  final description = version.description.toLowerCase();
  if (description.startsWith('synced from') ||
      version.version.startsWith('copy-')) {
    return VersionKind.sync;
  }
  if (description.startsWith('updated via web ui') ||
      description.startsWith('published via web ui') ||
      version.version.startsWith('update-')) {
    return VersionKind.web;
  }
  return VersionKind.other;
}

String typeLabel(VersionKind kind, AppLocalizations l10n) {
  return switch (kind) {
    VersionKind.sync => l10n.dashboardTypeSync,
    VersionKind.web => l10n.dashboardTypeWeb,
    VersionKind.other => l10n.dashboardTypeOther,
  };
}

/// 把服务端的英文描述换成更短的中文/英文说明；解析不了就原样展示。
String describeVersion(VersionData version, AppLocalizations l10n) {
  final description = version.description.trim();
  final lower = description.toLowerCase();

  if (lower.startsWith('synced from ')) {
    final path = description.substring('synced from '.length).trim();
    final segments = path.split(RegExp(r'[\\/]'));
    final name = segments.lastWhere(
      (segment) => segment.isNotEmpty,
      orElse: () => path,
    );
    return l10n.dashboardDescSyncedFrom(name);
  }

  final web = RegExp(
    r'(updated|published) via web ui \((\d+) changes?\)',
    caseSensitive: false,
  ).firstMatch(description);
  if (web != null) {
    final count = int.tryParse(web.group(2) ?? '') ?? 0;
    return web.group(1)!.toLowerCase() == 'published'
        ? l10n.dashboardDescPublished(count)
        : l10n.dashboardDescWebUpdate(count);
  }

  return description;
}

String twoDigits(int value) => value.toString().padLeft(2, '0');

/// `11-27 22:54`：版本名太长，时间线/KPI 统一用这个短格式。
String formatVersionShort(VersionData version) {
  final time = version.timestamp;
  return '${twoDigits(time.month)}-${twoDigits(time.day)} '
      '${twoDigits(time.hour)}:${twoDigits(time.minute)}';
}

/// 从版本名里的 ISO 时间截出 `MM-dd HH:mm`，缓冲区里的版本可能已不在版本树上。
String formatVersionNameShort(String version) {
  final match = RegExp(
    r'(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})',
  ).firstMatch(version);
  if (match == null) {
    return version;
  }
  return '${match.group(2)}-${match.group(3)} '
      '${match.group(4)}:${match.group(5)}';
}

String formatClock(DateTime time) =>
    '${twoDigits(time.hour)}:${twoDigits(time.minute)}:'
    '${twoDigits(time.second)}';

String formatDate(DateTime time) =>
    '${time.year}-${twoDigits(time.month)}-${twoDigits(time.day)}';

String formatDateTime(DateTime time) =>
    '${formatDate(time)} ${twoDigits(time.hour)}:${twoDigits(time.minute)}';

String formatRelative(DateTime time, AppLocalizations l10n, {DateTime? now}) {
  final difference = (now ?? DateTime.now()).difference(time);
  if (difference.isNegative || difference.inMinutes < 1) {
    return l10n.dashboardJustNow;
  }
  if (difference.inHours < 1) {
    return l10n.dashboardMinutesAgo(difference.inMinutes);
  }
  if (difference.inDays < 1) {
    return l10n.dashboardHoursAgo(difference.inHours);
  }
  if (difference.inDays < 7) {
    return l10n.dashboardDaysAgo(difference.inDays);
  }
  return formatDate(time);
}

String formatUptime(int seconds, AppLocalizations l10n) {
  final safe = seconds < 0 ? 0 : seconds;
  final days = safe ~/ 86400;
  final hours = (safe % 86400) ~/ 3600;
  final minutes = (safe % 3600) ~/ 60;
  if (days > 0) {
    return l10n.dashboardUptimeDays(days, hours);
  }
  if (hours > 0) {
    return l10n.dashboardUptimeHours(hours, minutes);
  }
  return l10n.dashboardUptimeMinutes(minutes);
}

/// 十进制单位（1 KB = 1000 B），与常见的“仓库体积”口径一致。
String formatBytes(int bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes < 0 ? 0.0 : bytes.toDouble();
  var unit = 0;
  while (value >= 1000 && unit < units.length - 1) {
    value /= 1000;
    unit++;
  }
  final text = unit == 0
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(value >= 100 ? 0 : 1);
  return '$text ${units[unit]}';
}

/// `0.296` -> `29.6`；`0.3` -> `30`。
String formatPercent(double ratio) {
  final value = (ratio.isFinite ? ratio : 0) * 100;
  return value.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
}

String? portOfAddress(String address) {
  final uri = Uri.tryParse('http://$address');
  if (uri == null || !uri.hasPort) {
    return null;
  }
  return '${uri.port}';
}
