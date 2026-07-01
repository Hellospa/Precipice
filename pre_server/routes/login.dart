import 'dart:convert';
import 'dart:math';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/server_context.dart';

Future<Response> onRequest(RequestContext context) async {
  if (context.request.method != HttpMethod.post) {
    return Response.json(
      statusCode: 405,
      body: {'error': 'Method not allowed.'},
    );
  }

  final serverContext = context.read<ServerContext>();

  final auth = context.request.headers['authorization'];
  if (auth != null && auth.startsWith('Bearer ')) {
    final token = auth.substring(7);
    if (serverContext.allowedTokens.contains(token)) {
      return Response.json(
        statusCode: 400,
        body: {'error': 'Already authenticated.'},
      );
    }
  }

  final body = await context.request.body();
  final data = jsonDecode(body) as Map<String, dynamic>;

  if (data['password'] == serverContext.config['password']) {
    final token = generateToken();
    serverContext.allowedTokens.add(token);
    return Response.json(
      body: {'token': token}
    );
  }

  return Response.json(
    statusCode: 401,
    body: {'error': 'Invalid credentials.'},
  );
}

String generateToken() {
  final random = Random();
  final token = List.generate(
    16,
    (i) => random.nextInt(256),
  ).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  return token;
}
