import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/protocol.dart';
import 'package:share/share.dart';
import 'package:pre_server/server_context.dart';

Future<Response> onRequest(RequestContext context) =>
    handleWire(() => _handle(context));

Future<Response> _handle(RequestContext context) async {
  final request = await WireRequest.read(context);
  if (request.command != WireCommand.downloadCompare) {
    throw WireException.invalidCommand('Unknown command: ${request.command}');
  }
  final clientHashs = request.body[WireKey.clientHashs];
  return wireOk({}); // placeholder
}
