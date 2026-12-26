import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pre_ui/core/controllers/dashboard_controller.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/utils/message_service.dart';
import 'package:pre_ui/utils/pcolors.dart';

import 'dashboard_format.dart';
import 'dashboard_widgets.dart';

/// 仪表盘：只读地汇总当前版本、待发布改动、版本时间线和存储统计。
///
/// 页面本身不做发布/切换等写操作，所有动作都跳回 Manager；这样仪表盘不会
/// 抢走 Manager 的职责，也不需要在这里重复一套确认流程。
class DashboardPage extends StatefulWidget {
  const DashboardPage({
    super.key,
    this.active = true,
    this.onOpenManager,
    this.controller,
  });

  /// 当前是否显示在 AppShell 里；`IndexedStack` 会保活页面，
  /// 只有切到仪表盘时才拉取数据，避免后台一直轮询。
  final bool active;

  /// 点击版本/KPI 里的入口时切回 Manager。
  final VoidCallback? onOpenManager;

  /// 测试或预览时可以注入一个预加载的控制器。
  final DashboardController? controller;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage>
    with WidgetsBindingObserver {
  late final DashboardController _controller;
  late final bool _ownsController;
  final GlobalKey _diffKey = GlobalKey();
  Timer? _refreshTimer;
  Timer? _downloadTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = widget.controller ?? DashboardController();
    _ownsController = widget.controller == null;
    if (widget.active) {
      _controller.load();
      _startTimer();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      if (widget.active && !_controller.loading) {
        _controller.load();
        _controller.refreshDownloads();
        _startTimer();
      }
      return;
    }
    _stopTimer();
  }

  @override
  void didUpdateWidget(covariant DashboardPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active && widget.active) {
      _controller.load();
      _startTimer();
    } else if (oldWidget.active && !widget.active) {
      _stopTimer();
    }
  }

  void _startTimer() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (!mounted || !widget.active || _controller.loading) {
        return;
      }
      _controller.load();
    });
    _downloadTimer?.cancel();
    _downloadTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !widget.active) {
        return;
      }
      _controller.refreshDownloads();
    });
  }

  void _stopTimer() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
    _downloadTimer?.cancel();
    _downloadTimer = null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopTimer();
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  Future<void> _copyAddress() async {
    final address = _controller.serverAddress;
    if (address.isEmpty) {
      return;
    }
    final text = _controller.overview == null
        ? address
        : '${_controller.overview!.httpsEnabled ? 'https' : 'http'}://$address';
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) {
      return;
    }
    MsgStackData().push(
      MessageType.info,
      AppLocalizations.of(context).dashboardAddressCopied,
    );
  }

  Future<void> _showDiff() async {
    final context = _diffKey.currentContext;
    if (context == null) {
      return;
    }
    await Scrollable.ensureVisible(
      context,
      duration: const Duration(milliseconds: 300),
      alignment: 0.08,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final horizontal = constraints.maxWidth < 720 ? 16.0 : 24.0;
          final available = constraints.maxWidth - horizontal * 2;
          final contentWidth = math.min(available, 1440.0);

          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(horizontal, 20, horizontal, 28),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1440),
                child: ListenableBuilder(
                  listenable: _controller,
                  builder: (context, _) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _DashboardHeader(
                          controller: _controller,
                          compact: contentWidth < 620,
                          onRefresh: _controller.load,
                        ),
                        const SizedBox(height: 12),
                        if (!_controller.hasLoaded)
                          _initialBody(context, l10n)
                        else ...[
                          _HealthBar(
                            controller: _controller,
                            compact: contentWidth < 620,
                            showAddress: contentWidth >= 760,
                            onCopy: _copyAddress,
                          ),
                          if (_controller.error != null) ...[
                            const SizedBox(height: 8),
                            _ErrorBanner(onRetry: _controller.load),
                          ],
                          if (_controller.isOutdated) ...[
                            const SizedBox(height: 8),
                            _DriftBanner(
                              controller: _controller,
                              onViewDiff: _showDiff,
                            ),
                          ],
                          const SizedBox(height: 16),
                          if (_controller.versions.isEmpty)
                            _EmptyCard(onOpenManager: widget.onOpenManager)
                          else ...[
                            _KpiGrid(controller: _controller),
                            const SizedBox(height: 16),
                            _mainBody(context, contentWidth),
                          ],
                        ],
                      ],
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _initialBody(BuildContext context, AppLocalizations l10n) {
    if (_controller.error != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: _ErrorState(onRetry: _controller.load),
      );
    }
    return const Padding(
      padding: EdgeInsets.only(top: 16),
      child: _LoadingState(),
    );
  }

  Widget _mainBody(BuildContext context, double width) {
    final timeline = DashboardTimelineCard(
      controller: _controller,
      onOpenManager: widget.onOpenManager,
    );
    final diff = DashboardDiffCard(
      key: _diffKey,
      controller: _controller,
      onOpenManager: widget.onOpenManager,
    );
    final status = DashboardStatusCard(controller: _controller);
    final downloads = DashboardDownloadsCard(controller: _controller);
    final pending = DashboardPendingCard(
      controller: _controller,
      onOpenManager: widget.onOpenManager,
    );
    final composition = DashboardCompositionCard(controller: _controller);

    if (width >= 1060) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                timeline,
                const SizedBox(height: 16),
                diff,
                const SizedBox(height: 16),
                composition,
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            flex: 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                status,
                const SizedBox(height: 16),
                downloads,
                const SizedBox(height: 16),
                pending,
              ],
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        timeline,
        const SizedBox(height: 16),
        diff,
        const SizedBox(height: 16),
        downloads,
        const SizedBox(height: 16),
        pending,
        const SizedBox(height: 16),
        status,
        const SizedBox(height: 16),
        composition,
      ],
    );
  }
}

class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({
    required this.controller,
    required this.compact,
    required this.onRefresh,
  });

  final DashboardController controller;
  final bool compact;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final updated = controller.lastUpdated;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.space_dashboard_rounded,
          size: 24,
          color: PColors.darkTextColor,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.sidebarDashboard,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: PColors.darkTextColor,
                  height: 1.15,
                ),
              ),
              if (!compact) ...[
                const SizedBox(height: 3),
                Text(
                  l10n.dashboardSubtitle,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0x9927373F),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (!compact) ...[
          const SizedBox(width: 12),
          if (controller.loading)
            const Padding(
              padding: EdgeInsets.only(top: 4, right: 8),
              child: SizedBox(
                width: 13,
                height: 13,
                child: CircularProgressIndicator(strokeWidth: 1.6),
              ),
            ),
          Text(
            l10n.dashboardLastUpdated(
              updated == null ? '—' : formatClock(updated),
            ),
            style: const TextStyle(fontSize: 10, color: Color(0x9927373F)),
          ),
          const SizedBox(width: 10),
          _HeaderChip(label: l10n.dashboardAutoRefresh),
        ],
        const SizedBox(width: 4),
        IconButton(
          tooltip: l10n.dashboardRefresh,
          onPressed: controller.loading ? null : onRefresh,
          icon: const Icon(Icons.refresh_rounded, size: 20),
          color: const Color(0xCC27373F),
          visualDensity: VisualDensity.compact,
        ),
      ],
    );
  }
}

class _HeaderChip extends StatelessWidget {
  const _HeaderChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: PColors.brezze.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: const TextStyle(fontSize: 9, color: Color(0x9927373F)),
      ),
    );
  }
}

class _HealthBar extends StatelessWidget {
  const _HealthBar({
    required this.controller,
    required this.compact,
    required this.showAddress,
    required this.onCopy,
  });

  final DashboardController controller;
  final bool compact;
  final bool showAddress;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final overview = controller.overview;
    final hasError = controller.error != null;
    final statusColor = hasError
        ? const Color(0xFFC0565F)
        : const Color(0xFF5BA861);
    final protocol = overview == null
        ? null
        : (overview.httpsEnabled ? 'HTTPS' : 'HTTP');
    final port = portOfAddress(controller.serverAddress);
    final address = controller.serverAddress;
    final activeDownloads = controller.activeDownloads.active;
    final addressText = overview == null
        ? address
        : '${overview.httpsEnabled ? 'https' : 'http'}://$address';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: PColors.brezze.withValues(alpha: 0.38)),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: statusColor,
            ),
          ),
          const SizedBox(width: 7),
          Text(
            hasError
                ? l10n.dashboardServiceError
                : l10n.dashboardServiceRunning,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Color(0xFF27373F),
            ),
          ),
          if (protocol != null) ...[
            const SizedBox(width: 12),
            _HealthDivider(),
            const SizedBox(width: 12),
            Text(
              protocol,
              style: const TextStyle(fontSize: 10, color: Color(0x9927373F)),
            ),
            if (port != null) ...[
              const SizedBox(width: 6),
              Text(
                '·',
                style: const TextStyle(fontSize: 10, color: Color(0x6627373F)),
              ),
              const SizedBox(width: 6),
              Text(
                l10n.dashboardPort(port),
                style: const TextStyle(fontSize: 10, color: Color(0x9927373F)),
              ),
            ],
          ],
          if (!compact && overview != null) ...[
            const SizedBox(width: 12),
            _HealthDivider(),
            const SizedBox(width: 12),
            Text(
              '${l10n.dashboardStatusUptime} ${formatUptime(overview.uptimeSeconds, l10n)}',
              style: const TextStyle(fontSize: 10, color: Color(0x9927373F)),
            ),
          ],
          if (!compact && activeDownloads > 0) ...[
            const SizedBox(width: 12),
            _HealthDivider(),
            const SizedBox(width: 12),
            const Icon(
              Icons.download_rounded,
              size: 14,
              color: Color(0xFF42606E),
            ),
            const SizedBox(width: 4),
            Text(
              l10n.dashboardDownloading(activeDownloads),
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: Color(0xFF42606E),
              ),
            ),
          ],
          const Spacer(),
          if (showAddress && controller.serverAddress.isNotEmpty) ...[
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 260),
              child: Text(
                addressText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'FiraCode-Regular',
                  fontSize: 10,
                  color: Color(0x9927373F),
                ),
              ),
            ),
            IconButton(
              tooltip: l10n.dashboardCopyAddress,
              onPressed: onCopy,
              icon: const Icon(Icons.copy_rounded, size: 15),
              color: const Color(0x9927373F),
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints.tightFor(width: 28, height: 28),
              padding: EdgeInsets.zero,
            ),
          ],
        ],
      ),
    );
  }
}

class _HealthDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 13, color: const Color(0x3327373F));
  }
}

class _DriftBanner extends StatelessWidget {
  const _DriftBanner({required this.controller, required this.onViewDiff});

  final DashboardController controller;
  final VoidCallback onViewDiff;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final latest = controller.latestVersion;
    final current = controller.currentNode;
    if (latest == null || current == null) {
      return const SizedBox.shrink();
    }
    final latestFiles = controller.latestStats?.files;
    final currentFiles = controller.currentStats?.files;
    final difference = latestFiles != null && currentFiles != null
        ? latestFiles - currentFiles
        : null;
    final version = formatVersionShort(latest);
    final body = difference != null && difference > 0
        ? l10n.dashboardDriftBody(version, difference)
        : l10n.dashboardDriftBodyNoCount(version);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFC68F24).withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: const Color(0xFFC68F24).withValues(alpha: 0.38),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 18,
            height: 18,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFFC68F24),
            ),
            child: const Center(
              child: Text(
                '!',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  height: 1,
                ),
              ),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.dashboardDriftTitle,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF7A520B),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  body,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    color: Color(0x9927373F),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: onViewDiff,
            style: TextButton.styleFrom(
              minimumSize: Size.zero,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              foregroundColor: const Color(0xFF7A520B),
            ),
            child: Text(
              l10n.dashboardViewDiff,
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFC0565F).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: const Color(0xFFC0565F).withValues(alpha: 0.28),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 16,
            color: Color(0xFFC0565F),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n.dashboardLoadFailed,
              style: const TextStyle(fontSize: 10, color: Color(0xFF8A3A42)),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(
              minimumSize: Size.zero,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(l10n.dashboardRetry),
          ),
        ],
      ),
    );
  }
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.controller});

  final DashboardController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final current = controller.currentNode;
    final latest = controller.latestVersion;
    final currentStats = controller.currentStats;
    final overview = controller.overview;

    final pendingTotal = controller.pendingTotal;
    final pending = controller.pendingBuffers;
    final pendingUpdated = pending.isEmpty ? null : pending.first.updatedAt;

    final cards = <Widget>[
      DashboardKpiCard(
        label: l10n.dashboardCurrentVersion,
        value: current == null ? '—' : formatVersionShort(current),
        valueFontFamily: 'FiraCode-Regular',
        detail: current == null
            ? controller.versions.isEmpty
                  ? l10n.dashboardNoVersions
                  : l10n.dashboardNoRunningVersion
            : [
                formatRelative(current.timestamp, l10n),
                if (currentStats != null)
                  l10n.dashboardFiles(currentStats.files),
              ].join(' · '),
        trailing: current == null ? null : const _RunningBadge(),
      ),
      DashboardKpiCard(
        label: l10n.dashboardPending,
        value: l10n.dashboardPendingCount(pendingTotal),
        valueColor: pendingTotal > 0 ? const Color(0xFFC68F24) : null,
        detail: pendingTotal == 0
            ? l10n.dashboardNoPending
            : l10n.dashboardPendingDetail(
                pending.length,
                pendingUpdated == null
                    ? '—'
                    : formatRelative(pendingUpdated, l10n),
              ),
      ),
      DashboardKpiCard(
        label: l10n.dashboardVersionCountLabel,
        value: l10n.dashboardVersionCount(controller.versions.length),
        detail: latest == null
            ? l10n.dashboardNoVersions
            : l10n.dashboardLatest(formatRelative(latest.timestamp, l10n)),
      ),
      DashboardKpiCard(
        label: l10n.dashboardStorage,
        value: overview == null ? '—' : formatBytes(overview.blobBytes),
        detail: overview == null
            ? l10n.dashboardStorageUnknown
            : l10n.dashboardStorageDetail(
                formatPercent(overview.dedupRatio),
                overview.blobs,
              ),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1000
            ? 4
            : constraints.maxWidth >= 540
            ? 2
            : 1;
        final cardWidth = (constraints.maxWidth - (columns - 1) * 16) / columns;
        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final card in cards) SizedBox(width: cardWidth, child: card),
          ],
        );
      },
    );
  }
}

class _RunningBadge extends StatelessWidget {
  const _RunningBadge();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Color(0xFF5BA861),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          l10n.dashboardRunning,
          style: const TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w600,
            color: Color(0xFF5BA861),
          ),
        ),
      ],
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({this.onOpenManager});

  final VoidCallback? onOpenManager;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return DashboardCard(
      child: Column(
        children: [
          const Icon(
            Icons.inventory_2_outlined,
            size: 34,
            color: Color(0x6627373F),
          ),
          const SizedBox(height: 12),
          Text(
            l10n.dashboardNoVersions,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Color(0xFF27373F),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            l10n.dashboardEmptyBody,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: Color(0x9927373F)),
          ),
          if (onOpenManager != null) ...[
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: onOpenManager,
              child: Text(l10n.dashboardOpenManager),
            ),
          ],
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return DashboardCard(
      child: Column(
        children: [
          const Icon(
            Icons.cloud_off_rounded,
            size: 34,
            color: Color(0x99C0565F),
          ),
          const SizedBox(height: 12),
          Text(
            l10n.dashboardLoadFailed,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Color(0xFF27373F),
            ),
          ),
          const SizedBox(height: 10),
          FilledButton.tonal(
            onPressed: onRetry,
            child: Text(l10n.dashboardRetry),
          ),
        ],
      ),
    );
  }
}

class _LoadingState extends StatelessWidget {
  const _LoadingState();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Skeleton(height: 40),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 1000 ? 4 : 2;
            final width = (constraints.maxWidth - (columns - 1) * 16) / columns;
            return Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (var i = 0; i < 4; i++)
                  SizedBox(
                    width: width,
                    height: 108,
                    child: const _Skeleton(height: 108),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 1060) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 2, child: const _Skeleton(height: 380)),
                  const SizedBox(width: 16),
                  Expanded(flex: 1, child: const _Skeleton(height: 380)),
                ],
              );
            }
            return const _Skeleton(height: 380);
          },
        ),
      ],
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PColors.brezze.withValues(alpha: 0.25)),
      ),
    );
  }
}
