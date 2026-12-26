import 'package:pre_server/download_store.dart';
import 'package:pre_server/server_logger.dart';
import 'package:share/share.dart';

/// 一次正在进行的下载。
class ActiveDownload {
  ActiveDownload({
    required this.id,
    required this.version,
    required this.paths,
    required this.totalBytes,
    required this.startedAt,
  });

  final int id;
  final String version;
  final int paths;
  final int totalBytes;
  final DateTime startedAt;

  /// 已经交给 HTTP 响应流的字节数（接近实际发出的流量）。
  int bytes = 0;

  double get progress {
    if (totalBytes <= 0) {
      return 0;
    }
    return (bytes / totalBytes).clamp(0.0, 1.0);
  }

  Map<String, dynamic> toJson() {
    return {
      WireKey.version: version,
      WireKey.paths: paths,
      WireKey.bytes: bytes,
      WireKey.totalBytes: totalBytes,
      WireKey.startedAt: startedAt.toIso8601String(),
    };
  }
}

/// 下载活动：内存里的“正在下载”表 + 持久化的按天历史。
///
/// 这里必须自己记状态，不能靠请求日志：日志中间件在 handler 返回时就写完了，
/// 而 zip 是之后才边读边发的；日志里既没有“开始/结束”的配对，也没有字节数。
class DownloadMonitor {
  DownloadMonitor({DownloadStore? store}) : _store = store;

  final DownloadStore? _store;
  final Map<int, ActiveDownload> _active = {};
  int _nextId = 1;

  /// 标记一次下载开始；返回的对象由响应流在结束时 finish。
  ActiveDownload start({
    required String version,
    required int paths,
    required int totalBytes,
  }) {
    final item = ActiveDownload(
      id: _nextId++,
      version: version,
      paths: paths,
      totalBytes: totalBytes,
      startedAt: DateTime.now(),
    );
    _active[item.id] = item;
    serverLogger.log(
      'download started version=$version files=$paths totalBytes=$totalBytes',
    );
    return item;
  }

  /// 响应流每写出一块就累加一次。
  void addBytes(int? id, int count) {
    if (id == null || count <= 0) {
      return;
    }
    final item = _active[id];
    if (item != null) {
      item.bytes += count;
    }
  }

  /// 结束一次下载并落盘。
  ///
  /// [completed] 为 false 时（客户端取消、读文件出错）只记流量，不记完成次数。
  void finish(int? id, {required bool completed}) {
    if (id == null) {
      return;
    }
    final item = _active.remove(id);
    if (item == null) {
      return;
    }
    final elapsed = DateTime.now().difference(item.startedAt);
    try {
      _store?.record(
        at: DateTime.now(),
        bytes: item.bytes,
        completed: completed,
      );
    } catch (error, stackTrace) {
      // 统计失败不能影响已经发完的下载。
      serverLogger.insideLog(
        'failed to record download stats',
        error: error,
        stackTrace: stackTrace,
      );
    }
    serverLogger.log(
      'download ${completed ? 'finished' : 'aborted'} '
      'version=${item.version} files=${item.paths} bytes=${item.bytes} '
      'elapsedMs=${elapsed.inMilliseconds}',
    );
  }

  List<ActiveDownload> get activeDownloads {
    final items = _active.values.toList()
      ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
    return items;
  }

  int get activeCount => _active.length;

  /// 只返回进行中的下载，供仪表盘 5 秒轮询。
  Map<String, dynamic> activeSnapshot() {
    return {
      WireKey.active: _active.length,
      WireKey.items: [for (final item in activeDownloads) item.toJson()],
    };
  }

  /// 完整快照：进行中 + 历史次数/流量。
  Map<String, dynamic> snapshot() {
    DownloadSummary summary;
    try {
      summary = _store?.summary() ?? DownloadSummary.empty;
    } catch (error, stackTrace) {
      serverLogger.insideLog(
        'failed to read download stats',
        error: error,
        stackTrace: stackTrace,
      );
      summary = DownloadSummary.empty;
    }

    return {
      ...activeSnapshot(),
      WireKey.totalDownloads: summary.totalCount,
      WireKey.totalDownloadBytes: summary.totalBytes,
      WireKey.todayDownloads: summary.todayCount,
      WireKey.todayDownloadBytes: summary.todayBytes,
      WireKey.weekDownloads: summary.weekCount,
      WireKey.weekDownloadBytes: summary.weekBytes,
      WireKey.lastDownloadAt: summary.lastAt?.toIso8601String(),
    };
  }

  /// 关闭底层历史库。
  void close() {
    _store?.close();
  }
}
