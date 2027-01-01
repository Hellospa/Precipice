import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/protocol.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';

/// `POST /download/version` —— 取当前版本名。
///
/// 请求：`{"command": "get_current_version"}`
/// 成功：`{"ok": true, "data": {"currentVersion": "<ID>",
/// "currentVersionName": "<显示名>"}}`
Future<Response> onRequest(RequestContext context) =>
    handleWire(() => _handle(context));

Future<Response> _handle(RequestContext context) async {
  final request = await WireRequest.read(context);
  if (request.command != WireCommand.downloadCurrentVersion) {
    throw WireException.invalidCommand('Unknown command: ${request.command}');
  }
  final serverContext = context.read<ServerContext>();
  final indexer = serverContext.data['indexer'] as IndexerDatabase;
  return wireOk({
    WireKey.currentVersion: indexer.currentVersion,
    WireKey.currentVersionName: indexer.currentVersionName,
  });
}
