import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/protocol.dart';
import 'package:pre_server/server_context.dart';
import 'package:share/share.dart';

Future<Response> onRequest(RequestContext context) =>
    handleWire(() => _handle(context));

Future<Response> _handle(RequestContext context) async {
  final request = await WireRequest.read(context);
  if (request.command != WireCommand.downloadGetCoveredDir) {
    throw WireException.invalidCommand('Unknown command: ${request.command}');
  }
  final serverContext = context.read<ServerContext>();
  return wireOk({
    WireKey.coveredDirs: serverContext.config[WireConfig.coveredDirs],
  });
}
