import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/sync.dart';
import 'package:share/share.dart';
import 'package:pre_server/version_indexer.dart';

ServerContext globalContext = ServerContext();

Future<void> init(InternetAddress address, int port) async {
  globalContext.config = loadConfig();
  globalContext..addData('syncManager', SyncModeManager())
  ..addData('blob', BlobStore('base'))
  ..addData('indexer', IndexerDatabase('base')..init());
  await copyFrom(config: globalContext.config);
}

Future<HttpServer> run(
  Handler handler,
  InternetAddress address,
  int port,
) async {
  final serverHandler = handler.use(
    provider<ServerContext>((_) => globalContext),
  );
  return serve(serverHandler, address, port);
}
