import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/byte_cast.dart';
import 'package:share/file_task.dart';

Future<Response> onRequest(RequestContext context) async {
  final contextBody =
      jsonDecode(await context.request.body()) as Map<String, dynamic>;
  final command = contextBody['command'] as String;
  switch (command) {
    case 'list':
      return list(contextBody['path'] as String);
    case 'update':
      return update(tasksFromBytes(contextBody['tasks'] as Uint8List));
    default:
      return Response(statusCode: 400, body: 'Invalid command');
  }
}

Response list(String path, RequestContext context) {
  final serverContext = context.read<ServerContext>();

  final indexer = serverContext.data['indexer'] as IndexerDatabase;
  final files = indexer.query(
    'SELECT * FROM ${indexer.currentVersion} WHERE path LIKE ?',
    ['%$path%'],
  );
}

Response update(List<FileTask> tasks) {
  for (final task in tasks) {
    switch (task.type) {
      case FileTaskType.add:
        final file = File(task.path);
        file.createSync(recursive: true);
        file.writeAsBytesSync(task.appendData);
      case FileTaskType.delete:
        final file = File(task.path);
        if (file.existsSync()) {
          file.deleteSync();
        }
      case FileTaskType.modify:
        final file = File(task.path);
        if (file.existsSync()) {
          file.writeAsStringSync(utf8.decode(task.appendData));
        }
      case FileTaskType.rename:
        final file = File(task.path);
        if (file.existsSync()) {
          final newPath = task.path.replaceFirst(
            task.path,
            utf8.decode(task.appendData),
          );
          file.renameSync(newPath);
        }
      case FileTaskType.changeSyncMode:
        break;
    }
  }
  return Response(body: 'Tasks completed');
}
