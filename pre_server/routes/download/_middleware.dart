import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/server_context.dart';

Handler middleware(Handler handler) {
  return (RequestContext context) {
    final serverContext = context.read<ServerContext>();
    final insideDownloadToken =
        serverContext.config['insideDownloadToken'] as String;
    if (context.request.headers['download-token'] != insideDownloadToken) {
      return Response(
        statusCode: HttpStatus.unauthorized,
        body: 'Unauthorized',
      );
    }
    return handler(context);
  };
}
