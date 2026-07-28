import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:dart_frog/dart_frog.dart';
import 'package:share/file_task.dart';
import 'package:share/sync_manager.dart';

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
  final syncManager = SyncModeManager()
  ..fromSMFile('$path/.sm');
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
      case FileTaskType.replace:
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
