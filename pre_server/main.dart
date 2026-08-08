import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/sync.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';

ServerContext globalContext = ServerContext();

Future<void> init(InternetAddress address, int port) async {
  IndexerDatabase indexer;
  if (!checkBaseInitialized()) {
    indexer = IndexerDatabase('base')
      ..init()
      ..currentVersion = 'default';
  } else {
    indexer = IndexerDatabase('base')..open();
  }
  globalContext
    ..config = loadConfig()
    ..addData('syncManager', SyncModeManager())
    ..addData('blob', BlobStore('base'))
    ..addData('indexer', indexer);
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

bool checkBaseInitialized() {
  final result =
      File('base/indexer/indexer.db').existsSync() &&
      Directory('base/blob').existsSync();
  return result;
}
