import 'package:flutter/foundation.dart';
import 'package:share/share.dart';

import '../api/download_repository.dart';
import '../api/file_repository.dart';
import '../api/overview_repository.dart';
import '../api/version_repository.dart';
import '../models/buffer_summary.dart';
import '../models/diff_counts.dart';
import '../models/download_stats.dart';
import '../models/overview_stats.dart';

/// 仪表盘的数据状态：一次并行加载版本树、缓冲区和概览统计。
///
/// 概览统计是“锦上添花”的数据：它失败时仪表盘仍然展示版本/缓冲区，
/// 只是体积、文件数等字段退化为“—”。
class DashboardController extends ChangeNotifier {
  DashboardController({
    VersionRepository? versions,
    FileRepository? files,
    OverviewRepository? overview,
    DownloadRepository? downloads,
  }) : _versionRepository = versions ?? VersionRepository(),
       _fileRepository = files ?? FileRepository(),
       _overviewRepository = overview ?? OverviewRepository(),
       _downloadRepository = downloads ?? DownloadRepository();

  final VersionRepository _versionRepository;
  final FileRepository _fileRepository;
  final OverviewRepository _overviewRepository;
  final DownloadRepository _downloadRepository;

  List<VersionData> _versions = const [];
  String _currentVersion = '';
  List<BufferSummary> _buffers = const [];
  OverviewStats? _overview;
  DiffCounts? _diff;
  DownloadStats? _downloadStats;
  ActiveDownloads _activeDownloads = ActiveDownloads.empty;
  bool _downloadsSupported = false;
  bool _refreshingDownloads = false;
  bool _loading = false;
  bool _hasLoaded = false;
  Object? _error;
  DateTime? _lastUpdated;
  int _requestSeq = 0;
  bool _disposed = false;

  List<VersionData> get versions => _versions;
  String get currentVersion => _currentVersion;

  /// 版本 ID 对应的显示名；找不到时回退为 ID 本身。
  String versionNameOf(String version) {
    for (final node in _versions) {
      if (node.version == version) {
        return node.name;
      }
    }
    return version;
  }

  List<BufferSummary> get buffers => _buffers;
  OverviewStats? get overview => _overview;
  DiffCounts? get diff => _diff;
  DownloadStats? get downloadStats => _downloadStats;
  ActiveDownloads get activeDownloads => _activeDownloads;
  bool get downloadsSupported => _downloadsSupported;
  bool get loading => _loading;
  bool get hasLoaded => _hasLoaded;
  Object? get error => _error;
  DateTime? get lastUpdated => _lastUpdated;
  String get serverAddress => _overviewRepository.address;

  /// 服务端当前运行版本对应的节点；旧服务端没给 currentVersion 时为 null。
  VersionData? get currentNode {
    for (final version in _versions) {
      if (version.version == _currentVersion) {
        return version;
      }
    }
    return null;
  }

  /// 时间最新的版本，不一定是当前运行版本。
  VersionData? get latestVersion {
    VersionData? latest;
    for (final version in _versions) {
      if (latest == null || version.timestamp.isAfter(latest.timestamp)) {
        latest = version;
      }
    }
    return latest;
  }

  /// 有比运行版本更新的版本：仪表盘据此提示“版本漂移”。
  ///
  /// 只表达时间先后，不判断两者是否在同一分支——分支场景下是否切换由人决定。
  bool get isOutdated {
    final current = currentNode;
    final latest = latestVersion;
    return current != null &&
        latest != null &&
        latest.version != current.version &&
        latest.timestamp.isAfter(current.timestamp);
  }

  VersionStats? get currentStats => _overview?.statsFor(_currentVersion);

  VersionStats? get latestStats {
    final latest = latestVersion;
    return latest == null ? null : _overview?.statsFor(latest.version);
  }

  /// 有待发布任务的缓冲区，最近更新的在前。
  List<BufferSummary> get pendingBuffers {
    final pending = [
      for (final buffer in _buffers)
        if (buffer.pending > 0) buffer,
    ];
    pending.sort((a, b) {
      final aTime = a.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bTime = b.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bTime.compareTo(aTime);
    });
    return pending;
  }

  int get pendingTotal {
    var total = 0;
    for (final buffer in _buffers) {
      total += buffer.pending;
    }
    return total;
  }

  bool get httpsEnabled => _overview?.httpsEnabled ?? false;

  Future<void> load() async {
    if (_loading) {
      return;
    }
    final seq = ++_requestSeq;
    _loading = true;
    _error = null;
    _notify();

    try {
      final results = await Future.wait<Object?>([
        _versionRepository.list(),
        _fileRepository.listAllBuffers(),
        _loadOverview(),
      ]);
      if (_disposed || seq != _requestSeq) {
        return;
      }

      final versionResult =
          results[0] as ({List<VersionData> versions, String currentVersion});
      _versions = versionResult.versions;
      _currentVersion = versionResult.currentVersion;
      _buffers = results[1] as List<BufferSummary>;
      final overview = results[2] as OverviewStats?;
      if (overview != null) {
        _overview = overview;
        _downloadStats = overview.downloads;
        _activeDownloads =
            overview.downloads?.activeDownloads ?? ActiveDownloads.empty;
        _downloadsSupported = overview.downloads != null;
      }
      _hasLoaded = true;
      _loading = false;
      _lastUpdated = DateTime.now();
      _notify();

      await _loadDiff(seq);
    } catch (error) {
      if (_disposed || seq != _requestSeq) {
        return;
      }
      _error = error;
      _loading = false;
      _notify();
    } finally {
      if (!_disposed && seq == _requestSeq && _loading) {
        _loading = false;
        _notify();
      }
    }
  }

  /// 高频轮询下载活动（页面每 5 秒调一次）。
  ///
  /// 这个接口只查下载统计表，不扫版本库/blob；失败时静默保留上一次数据。
  Future<void> refreshDownloads() async {
    if (!_downloadsSupported || _refreshingDownloads) {
      return;
    }
    _refreshingDownloads = true;
    try {
      final stats = await _downloadRepository.state();
      if (_disposed) {
        return;
      }
      _downloadsSupported = true;
      _downloadStats = stats;
      _activeDownloads = stats.activeDownloads;
      _notify();
    } catch (_) {
      // 下载统计不是核心数据，失败不打扰用户。
    } finally {
      _refreshingDownloads = false;
    }
  }

  /// 差异是第二段请求：运行版本与最新版本不同时才调用，失败就退化成提示。
  Future<void> _loadDiff(int seq) async {
    _diff = null;
    if (!isOutdated) {
      _notify();
      return;
    }
    final current = currentNode;
    final latest = latestVersion;
    if (current == null || latest == null) {
      return;
    }
    try {
      final diff = await _versionRepository.diff(
        version: latest.version,
        baseVersion: current.version,
      );
      if (_disposed || seq != _requestSeq) {
        return;
      }
      _diff = diff;
    } catch (_) {
      // 差异卡会显示“暂时无法读取”，不影响其它卡片。
    }
    if (!_disposed && seq == _requestSeq) {
      _notify();
    }
  }

  Future<OverviewStats?> _loadOverview() async {
    try {
      return await _overviewRepository.stats();
    } catch (_) {
      return null;
    }
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
