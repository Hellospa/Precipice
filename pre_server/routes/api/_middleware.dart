import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/server_context.dart';

Handler middleware(Handler handler) {
  // Just for development, allow all requests :)
  return (RequestContext context) {
    return handler(context);
  };
  // return (RequestContext context) {
  //   final serverContext = context.read<ServerContext>();
  //   final token = context.request.headers['Authorization'];
  //   if (token != null && serverContext.allowedTokens.contains(token)) {
  //     return handler(context);
  //   }
  //   return Response(statusCode: 401, body: 'Unauthorized');
  // };
}
