import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/test.dart';

import '../../routes/index.dart' as route;

class _MockRequestContext extends Mock implements RequestContext {}

void main() {
  group('GET /', () {
    test('返回 public/index.html（打包好的前端页面）', () async {
      final context = _MockRequestContext();
      final response = route.onRequest(context);

      expect(response.statusCode, equals(HttpStatus.ok));
      expect(response.headers['content-type'], startsWith('text/html'));
      final body = await response.body();
      expect(body, contains('<!DOCTYPE html>'));
      expect(body, contains('flutter_bootstrap.js'));
    });
  });
}
