import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/download_monitor.dart';
import 'package:pre_server/protocol.dart';
import 'package:pre_server/server_context.dart';
import 'package:share/share.dart';

/// `POST /api/downloads` —— 下载活动的轻量查询。
///
/// 目前只有 `active`：返回正在进行的下载 + 历史次数/流量。它只查下载统计表，
/// 不扫版本库/blob，适合仪表盘每 5 秒轮询；`/api/overview` 里的 `downloads`
/// 是同一份快照，供首屏/低频刷新使用。
Future<Response> onRequest(RequestContext context) =>
    handleWire(() => _handle(context));

Future<Response> _handle(RequestContext context) async {
  final request = await WireRequest.read(context);
  final serverContext = request.context.read<ServerContext>();

  switch (request.command) {
    case WireCommand.downloadsActive:
      final monitor = serverContext.data['downloads'] as DownloadMonitor?;
      return wireOk(
        monitor?.snapshot() ??
            {
              WireKey.active: 0,
              WireKey.items: const <Object>[],
              WireKey.totalDownloads: 0,
              WireKey.totalDownloadBytes: 0,
              WireKey.todayDownloads: 0,
              WireKey.todayDownloadBytes: 0,
              WireKey.weekDownloads: 0,
              WireKey.weekDownloadBytes: 0,
              WireKey.lastDownloadAt: null,
            },
      );
    default:
      throw WireException.invalidCommand('Unknown command: ${request.command}');
  }
}
