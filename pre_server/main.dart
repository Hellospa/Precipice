import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/sync.dart';
import 'package:share/share.dart';

Future<HttpServer> run(
  Handler handler,
  InternetAddress address,
  int port,
) async {
  await copyFrom();
  final serverContext = ServerContext(loadConfig())
    ..addData('syncManager', SyncModeManager());
  final serverHandler = handler.use(
    provider<ServerContext>((_) => serverContext),
  );
  return serve(serverHandler, address, port);
}
