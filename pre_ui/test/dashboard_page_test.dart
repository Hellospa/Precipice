import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/core/api/file_repository.dart';
import 'package:pre_ui/core/api/overview_repository.dart';
import 'package:pre_ui/core/api/version_repository.dart';
import 'package:pre_ui/core/controllers/dashboard_controller.dart';
import 'package:pre_ui/core/models/buffer_summary.dart';
import 'package:pre_ui/core/models/diff_counts.dart';
import 'package:pre_ui/core/models/download_stats.dart';
import 'package:pre_ui/core/models/overview_stats.dart';
import 'package:pre_ui/dashboard/dashboard_page.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:share/share.dart';

const _current = 'update-2026-11-27T22:54:31.909657';
const _latest = 'copy-2026-11-28T21:18:30.719478';
const _oldest = 'copy-2026-09-24T17:59:47.665331';

Widget _host(Widget page) {
  return MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: ThemeData(
      colorScheme: ColorScheme.light(primary: const Color(0xFFB4CDDA)),
    ),
    home: Scaffold(body: page),
  );
}

class _FakeVersionRepository extends VersionRepository {
  _FakeVersionRepository({
    required this.items,
    required this.current,
    this.diffCounts,
  });

  final List<VersionData> items;
  final String current;
  final DiffCounts? diffCounts;

  @override
  Future<({List<VersionData> versions, String currentVersion})> list() async {
    return (versions: items, currentVersion: current);
  }

  @override
  Future<DiffCounts> diff({
    required String version,
    required String baseVersion,
  }) async {
    return diffCounts ??
        const DiffCounts(
          add: 0,
          modify: 0,
          delete: 0,
          unchanged: 0,
          ignored: 0,
          kept: 0,
        );
  }
}

class _FakeFileRepository extends FileRepository {
  _FakeFileRepository(this.buffers);

  final List<BufferSummary> buffers;

  @override
  Future<List<BufferSummary>> listAllBuffers() async => buffers;
}

class _FakeOverviewRepository extends OverviewRepository {
  _FakeOverviewRepository(this.value);

  final OverviewStats value;

  @override
  Future<OverviewStats> stats() async => value;
}

List<VersionData> _versions() {
  return [
    VersionData(
      version: _oldest,
      description: 'Synced from D:\\Pcl\\.minecraft\\versions\\1.20.1-Forge',
      timestamp: DateTime(2026, 9, 24, 17, 59),
      childVersions: [_current],
    ),
    VersionData(
      version: _current,
      description: 'Updated via web UI (1 changes)',
      timestamp: DateTime(2026, 11, 27, 22, 54),
      childVersions: [_latest],
    ),
    VersionData(
      version: _latest,
      description: 'Synced from D:\\Pcl\\.minecraft\\versions\\1.20.1-Forge',
      timestamp: DateTime(2026, 11, 28, 21, 18),
      childVersions: const [],
    ),
  ];
}

OverviewStats _overview() {
  return OverviewStats(
    startedAt: DateTime(2026, 11, 29, 8, 22),
    uptimeSeconds: 3 * 86400 + 4 * 3600,
    httpsEnabled: true,
    protocolVersion: Wire.protocolVersion,
    currentVersion: _current,
    versions: [
      VersionStats(
        version: _oldest,
        files: 7,
        bytes: 1000,
        syncCounts: const {'must': 7, 'optional': 0, 'ignore': 0},
        topDirs: const {'config': 5, 'mods': 2},
        largestFilePath: 'mods/a.jar',
        largestFileBytes: 500,
      ),
      VersionStats(
        version: _current,
        files: 6,
        bytes: 800,
        syncCounts: const {'must': 6, 'optional': 0, 'ignore': 0},
        topDirs: const {'config': 6},
        largestFilePath: 'config/a.toml',
        largestFileBytes: 200,
      ),
      VersionStats(
        version: _latest,
        files: 35,
        bytes: 397234639,
        syncCounts: const {'must': 35, 'optional': 0, 'ignore': 0},
        topDirs: const {'config': 26, 'mods': 9},
        largestFilePath: 'mods/EvilHunter.jar',
        largestFileBytes: 296500000,
      ),
    ],
    blobs: 35,
    blobBytes: 397369115,
    referencedBytes: 564380201,
    dedupRatio: 0.296,
    defaultMode: 'must',
    ruleCount: 0,
    downloads: DownloadStats(
      active: 1,
      items: [
        ActiveDownloadInfo(
          version: _latest,
          paths: 3,
          bytes: 40000000,
          totalBytes: 397234639,
          startedAt: DateTime(2026, 12, 2, 10, 30),
        ),
      ],
      totalDownloads: 4,
      totalBytes: 123456789,
      todayDownloads: 2,
      todayBytes: 50000000,
      weekDownloads: 3,
      weekBytes: 80000000,
      lastAt: DateTime(2026, 12, 2, 12),
    ),
  );
}

DashboardController _controller({bool withData = true}) {
  return DashboardController(
    versions: _FakeVersionRepository(
      items: withData ? _versions() : const [],
      current: withData ? _current : '',
      diffCounts: const DiffCounts(
        add: 29,
        modify: 0,
        delete: 0,
        unchanged: 6,
        ignored: 0,
        kept: 0,
      ),
    ),
    files: _FakeFileRepository(
      withData
          ? [
              BufferSummary(
                version: _latest,
                name: _latest,
                pending: 3,
                updatedAt: DateTime(2026, 12, 2, 10, 30),
              ),
            ]
          : const [],
    ),
    overview: _FakeOverviewRepository(_overview()),
  );
}

void main() {
  testWidgets('仪表盘展示运行版本、漂移提示、时间线和待发布改动', (tester) async {
    final controller = _controller();
    await controller.load();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _host(
        DashboardPage(
          active: false,
          controller: controller,
          onOpenManager: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('仪表盘'), findsOneWidget);
    expect(find.text('当前运行版本'), findsOneWidget);
    expect(find.text('待发布改动'), findsWidgets);
    expect(find.text('版本时间线'), findsOneWidget);
    expect(find.text('有更新的版本未设为运行中'), findsOneWidget);
    expect(find.text('运行版本 vs 最新版本'), findsOneWidget);
    expect(find.textContaining('比当前版本多 29 个文件'), findsOneWidget);
    expect(find.text('397 MB'), findsOneWidget);
    expect(find.text('下载活动'), findsOneWidget);
    expect(find.text('下载中 1'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('没有版本时显示引导空状态', (tester) async {
    final controller = _controller(withData: false);
    await controller.load();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _host(DashboardPage(active: false, controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(find.text('还没有版本'), findsWidgets);
    expect(find.text('先在高级设置里执行 copyFrom，再发布一个版本。'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('窄屏单列排布不溢出', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = _controller();
    await controller.load();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _host(DashboardPage(active: false, controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(find.text('版本时间线'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
