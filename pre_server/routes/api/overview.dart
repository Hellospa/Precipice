import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/overview_stats.dart';
import 'package:pre_server/protocol.dart';
import 'package:pre_server/server_context.dart';
import 'package:share/share.dart';

/// `POST /api/overview` —— 仪表盘用的只读统计。
///
/// 请求：
///
/// ```json
/// {"command": "stats"}
/// ```
///
/// 响应 `data` 见 [buildOverview]；不需要 advanced 的提权 token。
Future<Response> onRequest(RequestContext context) =>
    handleWire(() => _handle(context));

Future<Response> _handle(RequestContext context) async {
  final request = await WireRequest.read(context);
  if (request.command != WireCommand.overviewStats) {
    throw WireException.invalidCommand('Unknown command: ${request.command}');
  }
  final serverContext = request.context.read<ServerContext>();
  return wireOk(buildOverview(serverContext));
}
