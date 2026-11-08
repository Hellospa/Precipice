import 'dart:io';
import 'package:path/path.dart' as path;
import 'package:dart_frog/dart_frog.dart';

Response onRequest(RequestContext context) {
  final file = File(path.join(Directory.current.path, 'public', "index.html"));
  if (!file.existsSync()) {
    return Response(body: 'Not Found', statusCode: 404);
  }
  final html = file.readAsStringSync();
  return Response(
    statusCode: HttpStatus.ok,
    headers: {'content-type': 'text/html'},
    body: html,
  );
}
