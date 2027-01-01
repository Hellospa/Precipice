import 'package:flutter/material.dart';
import 'package:pre_ui/core/controllers/dashboard_controller.dart';
import 'package:pre_ui/core/models/diff_counts.dart';
import 'package:pre_ui/core/models/download_stats.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/utils/pcolors.dart';
import 'package:share/share.dart';

import 'dashboard_format.dart';

const Color _ink = Color(0xFF27373F);
const Color _muted = Color(0x9927373F);
const Color _faint = Color(0x6627373F);
const Color _link = Color(0xFF42606E);
const Color _success = Color(0xFF5BA861);
const Color _warning = Color(0xFFC68F24);

const TextStyle _cardTitleStyle = TextStyle(
  fontSize: 14,
  fontWeight: FontWeight.w700,
  color: _ink,
  height: 1.2,
);
const TextStyle _labelStyle = TextStyle(
  fontSize: 10,
  fontWeight: FontWeight.w600,
  color: _muted,
  letterSpacing: 0.2,
);
const TextStyle _bodyStyle = TextStyle(
  fontSize: 11,
  color: _muted,
  height: 1.35,
);
const TextStyle _smallStyle = TextStyle(fontSize: 10, color: _muted);
const TextStyle _tinyStyle = TextStyle(fontSize: 9, color: _faint);
const TextStyle _monoStyle = TextStyle(
  fontFamily: 'FiraCode-Regular',
  fontSize: 12,
  color: _ink,
);

/// 仪表盘统一卡片：半透明白底、12px 圆角、细边，和 Manager 面板一致。
class DashboardCard extends StatelessWidget {
  const DashboardCard({
    super.key,
    this.title,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });

  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.70),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PColors.brezze.withValues(alpha: 0.55)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null) ...[
            Row(
              children: [
                Expanded(child: Text(title!, style: _cardTitleStyle)),
                ?trailing,
              ],
            ),
            const SizedBox(height: 12),
          ],
          child,
        ],
      ),
    );
  }
}

class DashboardKpiCard extends StatelessWidget {
  const DashboardKpiCard({
    super.key,
    required this.label,
    required this.value,
    required this.detail,
    this.valueFontFamily,
    this.valueColor,
    this.trailing,
  });

  final String label;
  final String value;
  final String detail;
  final String? valueFontFamily;
  final Color? valueColor;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 108,
      child: DashboardCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(label, style: _labelStyle)),
                ?trailing,
              ],
            ),
            const SizedBox(height: 8),
            FittedBox(
              alignment: Alignment.centerLeft,
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  height: 1.0,
                  color: valueColor ?? _ink,
                  fontFamily: valueFontFamily,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _smallStyle,
            ),
          ],
        ),
      ),
    );
  }
}

class DashboardTimelineCard extends StatelessWidget {
  const DashboardTimelineCard({
    super.key,
    required this.controller,
    this.onOpenManager,
  });

  final DashboardController controller;
  final VoidCallback? onOpenManager;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final sorted = [...controller.versions]
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    final shown = sorted.take(5).toList();

    return DashboardCard(
      title: l10n.dashboardTimeline,
      trailing: onOpenManager == null
          ? null
          : _TextLink(label: l10n.dashboardViewAll, onTap: onOpenManager!),
      child: shown.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text(l10n.dashboardNoVersions, style: _bodyStyle),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < shown.length; i++)
                  _VersionRow(
                    version: shown[i],
                    running: shown[i].version == controller.currentVersion,
                    first: i == 0,
                    last: i == shown.length - 1,
                    files: controller.overview
                        ?.statsFor(shown[i].version)
                        ?.files,
                    onTap: onOpenManager,
                  ),
                const SizedBox(height: 6),
                Text(
                  l10n.dashboardTimelineFooter(
                    sorted.length,
                    formatDate(sorted.last.timestamp),
                  ),
                  style: _tinyStyle,
                ),
              ],
            ),
    );
  }
}

class _VersionRow extends StatelessWidget {
  const _VersionRow({
    required this.version,
    required this.running,
    required this.first,
    required this.last,
    required this.files,
    required this.onTap,
  });

  final VersionData version;
  final bool running;
  final bool first;
  final bool last;
  final int? files;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final kind = kindOf(version);
    final description = describeVersion(version, l10n);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        hoverColor: Colors.white.withValues(alpha: 0.35),
        child: Container(
          height: 66,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: running
                ? PColors.primaryColor.withValues(alpha: 0.22)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              _TimelineGutter(running: running, first: first, last: last),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            version.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _monoStyle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        DashboardChip(
                          label: typeLabel(kind, l10n),
                          foreground: const Color(0xFF42606E),
                          background: const Color(0x66B4CDDA),
                        ),
                        if (running) ...[
                          const SizedBox(width: 6),
                          DashboardChip(
                            label: l10n.dashboardRunning,
                            foreground: _success,
                            background: const Color(0x66B7D8B9),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      description.isEmpty ? typeLabel(kind, l10n) : description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _smallStyle,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 88,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatRelative(version.timestamp, l10n),
                      style: _smallStyle,
                    ),
                    if (files != null) ...[
                      const SizedBox(height: 3),
                      Text(l10n.dashboardFiles(files!), style: _tinyStyle),
                    ],
                  ],
                ),
              ),
              if (onTap != null)
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: _faint,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TimelineGutter extends StatelessWidget {
  const _TimelineGutter({
    required this.running,
    required this.first,
    required this.last,
  });

  final bool running;
  final bool first;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final lineColor = PColors.primaryColor.withValues(alpha: 0.55);
    return SizedBox(
      width: 26,
      height: 66,
      child: Stack(
        children: [
          if (!first)
            Positioned(
              left: 12.5,
              top: 0,
              height: 33,
              child: Container(width: 1, color: lineColor),
            ),
          if (!last)
            Positioned(
              left: 12.5,
              top: 33,
              bottom: 0,
              child: Container(width: 1, color: lineColor),
            ),
          Positioned(
            left: 7,
            top: 27,
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
                border: Border.all(
                  color: running ? _success : PColors.primaryColor,
                  width: 2,
                ),
              ),
              child: running
                  ? Center(
                      child: Container(
                        width: 4,
                        height: 4,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: _success,
                        ),
                      ),
                    )
                  : null,
            ),
          ),
        ],
      ),
    );
  }
}

class DashboardDiffCard extends StatelessWidget {
  const DashboardDiffCard({
    super.key,
    required this.controller,
    this.onOpenManager,
  });

  final DashboardController controller;
  final VoidCallback? onOpenManager;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final current = controller.currentNode;
    final latest = controller.latestVersion;
    final diff = controller.diff;

    return DashboardCard(
      title: l10n.dashboardDiffTitle,
      trailing: onOpenManager == null
          ? null
          : _TextLink(label: l10n.dashboardDiffCompare, onTap: onOpenManager!),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (current != null && latest != null && controller.isOutdated) ...[
            Text(
              '${formatVersionShort(current)}  →  ${formatVersionShort(latest)}',
              style: _monoStyle.copyWith(fontSize: 10, color: _faint),
            ),
            const SizedBox(height: 14),
            if (diff == null)
              Text(l10n.dashboardDiffUnavailable, style: _bodyStyle)
            else ...[
              Wrap(
                spacing: 26,
                runSpacing: 12,
                children: [
                  _DiffStat(
                    label: l10n.dashboardDiffAdd,
                    count: diff.add,
                    color: PColors.primaryColor,
                  ),
                  _DiffStat(
                    label: l10n.dashboardDiffModify,
                    count: diff.modify,
                    color: PColors.yellowGreen,
                  ),
                  _DiffStat(
                    label: l10n.dashboardDiffDelete,
                    count: diff.delete,
                    color: PColors.roseRed,
                  ),
                  _DiffStat(
                    label: l10n.dashboardDiffUnchanged,
                    count: diff.unchanged,
                    color: const Color(0xFFAAB8C0),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _DiffBar(diff: diff),
              const SizedBox(height: 12),
              Text(
                l10n.dashboardDiffNote(
                  controller.latestStats?.files ??
                      (diff.add + diff.modify + diff.delete + diff.unchanged),
                ),
                style: _smallStyle,
              ),
            ],
          ] else
            Row(
              children: [
                const Icon(
                  Icons.check_circle_outline_rounded,
                  size: 18,
                  color: _success,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(l10n.dashboardDiffUpToDate, style: _bodyStyle),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _DiffStat extends StatelessWidget {
  const _DiffStat({
    required this.label,
    required this.count,
    required this.color,
  });

  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 3,
          height: 18,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 7),
        Text(
          '$count',
          style: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w700,
            color: _ink,
            height: 1.0,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(width: 5),
        Text(label, style: _smallStyle),
      ],
    );
  }
}

class _DiffBar extends StatelessWidget {
  const _DiffBar({required this.diff});

  final DiffCounts diff;

  @override
  Widget build(BuildContext context) {
    final segments = <(int, Color)>[
      (diff.add, PColors.primaryColor),
      (diff.modify, PColors.yellowGreen),
      (diff.delete, PColors.roseRed),
      (diff.unchanged, const Color(0xFFBEC7CC)),
    ];
    final total = segments.fold<int>(0, (sum, item) => sum + item.$1);

    return ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: SizedBox(
        height: 10,
        child: total == 0
            ? Container(color: const Color(0xFFBEC7CC))
            : Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final segment in segments)
                    if (segment.$1 > 0)
                      Expanded(
                        flex: segment.$1,
                        child: ColoredBox(color: segment.$2),
                      ),
                ],
              ),
      ),
    );
  }
}

class DashboardDownloadsCard extends StatelessWidget {
  const DashboardDownloadsCard({super.key, required this.controller});

  final DashboardController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final stats = controller.downloadStats;
    final active = controller.activeDownloads;
    final hasActive = active.active > 0;
    final showStats = stats != null && stats.totalDownloads > 0;

    return DashboardCard(
      title: l10n.dashboardDownloads,
      trailing: _DownloadBadge(active: active.active),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showStats) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _DownloadPeriod(
                    label: l10n.dashboardDownloadsToday,
                    count: stats.todayDownloads,
                    bytes: stats.todayBytes,
                  ),
                ),
                Expanded(
                  child: _DownloadPeriod(
                    label: l10n.dashboardDownloadsWeek,
                    count: stats.weekDownloads,
                    bytes: stats.weekBytes,
                  ),
                ),
                Expanded(
                  child: _DownloadPeriod(
                    label: l10n.dashboardDownloadsTotal,
                    count: stats.totalDownloads,
                    bytes: stats.totalBytes,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ] else if (stats != null && !hasActive)
            Text(l10n.dashboardDownloadsEmpty, style: _bodyStyle)
          else if (stats == null)
            Text(l10n.dashboardStatsUnavailable, style: _bodyStyle),

          if (hasActive) ...[
            for (final item in active.items.take(2)) ...[
              const SizedBox(height: 8),
              _ActiveDownloadRow(
                item: item,
                versionName: controller.versionNameOf(item.version),
              ),
            ],
            if (active.items.length > 2) ...[
              const SizedBox(height: 6),
              Text(
                l10n.dashboardMoreActive(active.items.length - 2),
                style: _tinyStyle,
              ),
            ],
          ] else if (stats != null) ...[
            const SizedBox(height: 8),
            Text(l10n.dashboardNoActiveDownloads, style: _tinyStyle),
          ],

          if (showStats && stats.lastAt != null) ...[
            const SizedBox(height: 8),
            Text(
              l10n.dashboardLastDownload(formatRelative(stats.lastAt!, l10n)),
              style: _tinyStyle,
            ),
          ],
        ],
      ),
    );
  }
}

class _DownloadBadge extends StatelessWidget {
  const _DownloadBadge({required this.active});

  final int active;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final color = active > 0 ? PColors.primaryColor : _faint;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 5),
        Text(
          active > 0
              ? l10n.dashboardDownloading(active)
              : l10n.dashboardDownloadsIdle,
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w600,
            color: active > 0 ? _link : _muted,
          ),
        ),
      ],
    );
  }
}

class _DownloadPeriod extends StatelessWidget {
  const _DownloadPeriod({
    required this.label,
    required this.count,
    required this.bytes,
  });

  final String label;
  final int count;
  final int bytes;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: _labelStyle),
        const SizedBox(height: 3),
        Text(
          l10n.dashboardDownloadCount(count),
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: _ink,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 2),
        Text(formatBytes(bytes), style: _tinyStyle),
      ],
    );
  }
}

class _ActiveDownloadRow extends StatelessWidget {
  const _ActiveDownloadRow({required this.item, required this.versionName});

  final ActiveDownloadInfo item;
  final String versionName;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final startedAt = item.startedAt;
    return Container(
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  formatVersionNameShort(versionName),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _monoStyle.copyWith(fontSize: 10),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                startedAt == null ? '—' : formatRelative(startedAt, l10n),
                style: _tinyStyle,
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: item.progress,
              minHeight: 4,
              backgroundColor: const Color(0x3327373F),
              valueColor: const AlwaysStoppedAnimation(PColors.primaryColor),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                '${formatBytes(item.bytes)} / ${formatBytes(item.totalBytes)}',
                style: _tinyStyle,
              ),
              const Spacer(),
              Text(l10n.dashboardFiles(item.paths), style: _tinyStyle),
            ],
          ),
        ],
      ),
    );
  }
}

class DashboardStatusCard extends StatelessWidget {
  const DashboardStatusCard({super.key, required this.controller});

  final DashboardController controller;
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final overview = controller.overview;
    final rows = <Widget>[
      if (overview != null) ...[
        _StatusRow(
          label: l10n.dashboardStatusUptime,
          value: formatUptime(overview.uptimeSeconds, l10n),
        ),
        _StatusRow(
          label: l10n.dashboardStatusAccess,
          value: _accessLabel(
            overview.httpsEnabled,
            controller.serverAddress,
            l10n,
          ),
        ),
        _StatusRow(
          label: l10n.dashboardStatusIndex,
          value: l10n.dashboardIndexDetail(
            controller.versions.length,
            overview.totalFiles,
          ),
        ),
        _StatusRow(
          label: l10n.dashboardStatusPolicy,
          value: l10n.dashboardPolicyDetail(
            overview.defaultMode,
            overview.ruleCount,
          ),
        ),
        if (overview.startedAt != null)
          _StatusRow(
            label: l10n.dashboardStatusStarted,
            value: formatDateTime(overview.startedAt!),
          ),
      ] else
        _StatusRow(
          label: l10n.dashboardStatusIndex,
          value: l10n.dashboardStatsUnavailable,
        ),
    ];

    return DashboardCard(
      title: l10n.dashboardStatus,
      trailing: _StatusBadge(
        label: overview == null
            ? l10n.dashboardStatsUnavailable
            : l10n.dashboardNormal,
        color: overview == null ? _warning : _success,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const SizedBox(height: 9),
            rows[i],
          ],
        ],
      ),
    );
  }

  String _accessLabel(bool https, String address, AppLocalizations l10n) {
    final protocol = https ? 'HTTPS' : 'HTTP';
    final port = portOfAddress(address);
    return port == null ? protocol : '$protocol · ${l10n.dashboardPort(port)}';
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: _bodyStyle),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: _bodyStyle.copyWith(color: _ink),
          ),
        ),
      ],
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}

class DashboardPendingCard extends StatelessWidget {
  const DashboardPendingCard({
    super.key,
    required this.controller,
    this.onOpenManager,
  });

  final DashboardController controller;
  final VoidCallback? onOpenManager;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pending = controller.pendingBuffers;
    final shown = pending.take(3).toList();

    return DashboardCard(
      title: l10n.dashboardPending,
      trailing: pending.isEmpty
          ? null
          : Text(
              l10n.dashboardPendingCount(controller.pendingTotal),
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: _warning,
              ),
            ),
      child: pending.isEmpty
          ? Row(
              children: [
                const Icon(
                  Icons.check_circle_outline_rounded,
                  size: 18,
                  color: _success,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(l10n.dashboardNoPending, style: _bodyStyle),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < shown.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  _PendingRow(
                    version: formatVersionNameShort(shown[i].name),
                    count: shown[i].pending,
                    updatedAt: shown[i].updatedAt,
                  ),
                ],
                if (onOpenManager != null) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: _TextLink(
                      label: l10n.dashboardPendingAction,
                      onTap: onOpenManager!,
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _PendingRow extends StatelessWidget {
  const _PendingRow({
    required this.version,
    required this.count,
    required this.updatedAt,
  });

  final String version;
  final int count;
  final DateTime? updatedAt;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.38),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: _warning,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(version, style: _monoStyle.copyWith(fontSize: 11)),
                if (updatedAt != null) ...[
                  const SizedBox(height: 2),
                  Text(formatRelative(updatedAt!, l10n), style: _tinyStyle),
                ],
              ],
            ),
          ),
          Text(
            l10n.dashboardPendingCount(count),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: _warning,
            ),
          ),
        ],
      ),
    );
  }
}

class DashboardCompositionCard extends StatelessWidget {
  const DashboardCompositionCard({super.key, required this.controller});

  final DashboardController controller;

  static const List<Color> _palette = [
    PColors.primaryColor,
    PColors.lightGreen,
    PColors.lightOrange,
    PColors.moon,
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final stats = controller.currentStats ?? controller.latestStats;

    if (stats == null) {
      return DashboardCard(
        title: l10n.dashboardComposition,
        child: Text(l10n.dashboardStatsUnavailable, style: _bodyStyle),
      );
    }

    final dirs = stats.topDirs.entries.toList();
    final top = dirs.take(3).toList();
    final known = top.fold<int>(0, (sum, entry) => sum + entry.value);
    final other = stats.files - known;
    final entries = <(String, int)>[
      for (final entry in top) (entry.key, entry.value),
      if (other > 0) ('__other__', other),
    ];
    final total = stats.files;
    final colors = [
      for (var i = 0; i < entries.length; i++)
        entries[i].$1 == '__other__'
            ? const Color(0xFFBEC7CC)
            : _palette[i % _palette.length],
    ];
    final modes = <String, int>{
      'must': stats.syncCount('must'),
      'optional': stats.syncCount('optional'),
      'ignore': stats.syncCount('ignore'),
    };
    final presentModes = modes.entries
        .where((entry) => entry.value > 0)
        .toList();

    return DashboardCard(
      title: l10n.dashboardComposition,
      trailing: Text(l10n.dashboardFiles(stats.files), style: _smallStyle),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: SizedBox(
              height: 10,
              child: total == 0
                  ? Container(color: const Color(0xFFBEC7CC))
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < entries.length; i++)
                          if (entries[i].$2 > 0)
                            Expanded(
                              flex: entries[i].$2,
                              child: ColoredBox(color: colors[i]),
                            ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              for (var i = 0; i < entries.length; i++)
                _LegendItem(
                  label: entries[i].$1 == '__other__'
                      ? l10n.dashboardOtherDirs(entries[i].$2)
                      : entries[i].$1.isEmpty
                      ? l10n.dashboardRootDir
                      : entries[i].$1,
                  count: entries[i].$1 == '__other__' ? null : entries[i].$2,
                  color: colors[i],
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (stats.largestFileBytes > 0 && stats.bytes > 0)
            Text(
              l10n.dashboardCompositionLargest(
                formatBytes(stats.largestFileBytes),
                formatPercent(stats.largestFileBytes / stats.bytes),
              ),
              style: _smallStyle,
            ),
          const SizedBox(height: 6),
          Text(
            presentModes.length == 1
                ? l10n.dashboardCompositionModes(presentModes.single.key)
                : 'must ${modes['must']} · optional ${modes['optional']} · ignore ${modes['ignore']}',
            style: _tinyStyle,
          ),
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({
    required this.label,
    required this.count,
    required this.color,
  });

  final String label;
  final int? count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 5),
        Text(
          count == null ? label : '$label  $count',
          style: _tinyStyle.copyWith(color: _muted),
        ),
      ],
    );
  }
}

class DashboardChip extends StatelessWidget {
  const DashboardChip({
    super.key,
    required this.label,
    required this.foreground,
    required this.background,
  });

  final String label;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w600,
          color: foreground,
        ),
      ),
    );
  }
}

class _TextLink extends StatelessWidget {
  const _TextLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: _link,
          ),
        ),
      ),
    );
  }
}
