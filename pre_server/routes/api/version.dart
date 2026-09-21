import 'dart:convert';
import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/sync.dart';
import 'package:pre_server/version_indexer.dart';

Future<Response> onRequest(RequestContext context) async {
  final serverContext = context.read<ServerContext>();

  final requestBody =
      jsonDecode(await context.request.body()) as Map<String, dynamic>;
  final command = requestBody['command'] as String;
  final targetVersion = requestBody['targetVersion'] as String?;

  switch (command) {
    case 'list':
      return getVersionList(serverContext);
    case 'copyToBase':
      return copyToBase(serverContext, targetVersion: targetVersion);
    case 'pushToMCServer':
      if (targetVersion == null) {
        return Response.json(
          body: {'error': 'Target version is required for push'},
          statusCode: HttpStatus.badRequest,
        );
      }
      return pushToMCServer(serverContext, targetVersion);
    default:
      return Response.json(
        body: {'error': 'Invalid command'},
        statusCode: HttpStatus.badRequest,
      );
  }
}

Future<Response> copyToBase(
  ServerContext context, {
  String? targetVersion,
}) async {
  final date = DateTime.now();
  final created = await copyFrom(
    store: context.data['blob'] as BlobStore,
    indexer: context.data['indexer'] as IndexerDatabase,
    config: context.config,
    version: targetVersion ?? 'copy-${date.toIso8601String()}',
    skipIfUnchanged: true,
  );
  return Response.json(
    body: {
      'message': created ? 'Copy completed' : 'No changes, version skipped',
      'created': created,
    },
  );
}

Future<Response> pushToMCServer(
  ServerContext context,
  String targetVersion,
) async {
  await copyTo(
    store: context.data['blob'] as BlobStore,
    indexer: context.data['indexer'] as IndexerDatabase,
    version: targetVersion,
    deleteMissing: true,
    config: context.config,
  );
  return Response.json(body: {'message': 'Push completed'});
}

Response getVersionList(ServerContext context) {
  final versionIndexer = context.data['indexer'] as IndexerDatabase;
  final versions = versionIndexer.versionData;

  return Response.json(body: versions);
}
