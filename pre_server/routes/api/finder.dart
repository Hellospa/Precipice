import 'dart:convert';
import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/server_context.dart';

enum FileTaskType { delete, rename, add, modify }

class FileTask {
  FileTask(this.path, this.type, this.targetName, this.metadata);
  final String path;
  final FileTaskType type;
  final String? targetName;
  final Map<String, String> metadata;
}

Future<Response> onRequest(RequestContext context) async {
  final contextBody =
      jsonDecode(await context.request.body()) as Map<String, dynamic>;
  final command = contextBody['command'] as String;
  switch (command) {
    case 'list':
      return list(contextBody['path'] as String);
    case 'update':
      return update(contextBody['tasks'] as List<Map<String, dynamic>>);
    default:
      return Response(statusCode: 400, body: 'Invalid command');
  }
}

Response list(
  String path,
) {
  final dir = Directory(path);
  if (!dir.existsSync()) {
    return Response(statusCode: 404, body: 'Directory not found');
  }
  final elements = dir.listSync();
  final elementsList = elements.map((element) {
    return {
      'name': element.path.replaceFirst(element.parent.path, ''),
      'isDirectory': element is Directory,
    };
  }).toList();
  return Response(
    body: jsonEncode({
      'syncMode': File('$path/.syncMode').existsSync()
          ? File('$path/.syncMode').readAsStringSync()
          : 'undefined',
      'elements': elementsList,
    }),
  );
}

Response update(List<Map<String, dynamic>> tasks) {
  for (final task in tasks) {
    final path = task['path'] as String;
    final type = task['type'] as int;
    final metadata = task['metadata'] as Map<String, String>;
    switch (FileTaskType.values[type]) {
      case FileTaskType.delete:
        final file = File(path);
        if (file.existsSync()) {
          file.deleteSync();
        }
      case FileTaskType.rename:
        final file = File(path);
        if (file.existsSync()) {
          file.renameSync(metadata['targetName']!);
        }
      case FileTaskType.add:
        final file = File(path);
        if (!file.existsSync()) {
          file.createSync();
        }
        if (metadata['content'] != null) {
          file.writeAsStringSync(metadata['content']!);
        }
      case FileTaskType.modify:
        final file = File(path);
        if (file.existsSync()) {
          file.writeAsStringSync(metadata['content']!);
        }
    }
  }
  return Response(body: 'Tasks completed');
}
