import 'dart:convert';
import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/sync.dart';

Future<HttpServer> run(
  Handler handler,
  InternetAddress address,
  int port,
) async {
  // copyFrom();
  final serverContext = ServerContext(loadConfig());

  final serverHandler = handler.use(
    provider<ServerContext>((_) => serverContext),
  );
  return serve(serverHandler, address, port);
}
