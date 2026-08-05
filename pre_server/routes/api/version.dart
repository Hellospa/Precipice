import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:pre_server/server_context.dart';
import 'dart:convert';

Future<Response> onRequest(RequestContext context) async {
  final serverContext = context.read<ServerContext>();

  final requestBody =
      jsonDecode(await context.request.body()) as Map<String, dynamic>;
  final command = requestBody['command'] as String;
  final targetVersion = requestBody['targetVersion'] as String?;

  switch (command) {
    case 'list':
      return getVersionList(serverContext);
    default:
      return Response.json(
        body: {'error': 'Invalid command'},
        statusCode: 400,
      );
  }
}

Response getVersionList(ServerContext context) {
  final versionIndexer = context.data['indexer'] as IndexerDatabase;
  final versions = versionIndexer.versions();

  return Response.json(
    body: versions,
  );
}
