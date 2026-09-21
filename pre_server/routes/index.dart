import 'dart:io';

import 'package:dart_frog/dart_frog.dart';

Response onRequest(RequestContext context) {
  return Response(
    statusCode: HttpStatus.ok,
    body: 'Welcome to Dart Frog!',
  );
}
