import 'dart:convert';
import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:share/share.dart';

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

Response update(List<FileTask> tasks) {
  for (final task in tasks) {
    final data = utf8.decode(task.appendData);
      switch (task.type) {
        case FileTaskType.add:
          final file = File(task.path);
          file.createSync();
          file.writeAsStringSync(data);
          break;
        case FileTaskType.delete:
          final file = File(task.path);
          if (file.existsSync()) {
            file.deleteSync();
          }
          break;
        case FileTaskType.replace:
          final file = File(task.path);
          if (file.existsSync()) {
            file.writeAsStringSync(data);
          }
          break;
        case FileTaskType.rename:
          final file = File(task.path);
          if (file.existsSync()) {
            file.renameSync(task.path.replaceFirst(task.path, data));
          }
          break;
      }
    }
  }
  return Response(body: 'Tasks completed');
}
