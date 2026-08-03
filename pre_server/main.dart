import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/sync.dart';
import 'package:share/share.dart';
import 'package:pre_server/version_indexer.dart';

Future<void> init(InternetAddress address, int port) async {
  await copyFrom();
}

Future<HttpServer> run(
  Handler handler,
  InternetAddress address,
  int port,
) async {
  final serverContext = ServerContext(loadConfig())
    ..addData('syncManager', SyncModeManager())
    ..addData('blob', BlobStore('base'))
    ..addData('indexer', IndexerDatabase('base'));
  
  final serverHandler = handler.use(
    provider<ServerContext>((_) => serverContext),
  );
  return serve(serverHandler, address, port);
}
