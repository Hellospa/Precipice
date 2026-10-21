import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pre_server/protocol.dart';
import 'package:share/share.dart';
import 'package:test/test.dart';

class _MockRequestContext extends Mock implements RequestContext {}

class _MockRequest extends Mock implements Request {}

/// [WireRequest] 的取内容方式：原始文本、整个 Map、以及类型化字段。
void main() {
  RequestContext context(String body, {HttpMethod method = HttpMethod.post}) {
    final request = _MockRequest();
    when(() => request.method).thenReturn(method);
    when(() => request.body()).thenAnswer((_) async => body);
    when(() => request.uri).thenReturn(Uri.parse('http://localhost/'));

    final ctx = _MockRequestContext();
    when(() => ctx.request).thenReturn(request);
    return ctx;
  }

  test('read 之后能拿到原始 body 与解析后的 map', () async {
    const raw = '{"command":"list","path":"mods","version":"v1"}';

    final request = await WireRequest.read(context(raw));

    expect(request.rawBody, raw);
    expect(request.body[WireKey.path], 'mods');
    expect(request.command, WireCommand.fileList);
    expect(request.optionalString(WireKey.version), 'v1');
  });

  test('body 是只读视图，改不动原始数据', () async {
    final request = await WireRequest.read(
      context('{"command":"list","extra":1}'),
    );

    expect(
      () => request.body['extra'] = 2,
      throwsUnsupportedError,
    );
    expect(request.body['extra'], 1);
  });

  test('非 POST 返回 405 method_not_allowed', () async {
    await expectLater(
      WireRequest.read(context('{}', method: HttpMethod.get)),
      throwsA(
        isA<WireException>()
            .having((e) => e.statusCode, 'statusCode', HttpStatus.methodNotAllowed)
            .having((e) => e.code, 'code', WireError.methodNotAllowed),
      ),
    );
  });

  test('body 不是 JSON 对象时 400 invalid_argument', () async {
    await expectLater(
      WireRequest.read(context('not json')),
      throwsA(
        isA<WireException>()
            .having((e) => e.statusCode, 'statusCode', HttpStatus.badRequest)
            .having((e) => e.code, 'code', WireError.invalidArgument),
      ),
    );
  });

  test('缺 command 时 400 invalid_argument', () async {
    await expectLater(
      WireRequest.read(context('{"path":"mods"}')),
      throwsA(
        isA<WireException>().having(
          (e) => e.code,
          'code',
          WireError.invalidArgument,
        ),
      ),
    );
  });

  test('optionalString 把空串当作未提供', () async {
    final request = await WireRequest.read(
      context('{"command":"list","path":"   "}'),
    );

    expect(request.optionalString(WireKey.path), isNull);
  });

  test('handleWire 把 WireException 变成统一错误信封', () async {
    final response = await handleWire(
      () => throw WireException.invalidArgument('boom'),
    );

    expect(response.statusCode, HttpStatus.badRequest);
    expect(
      response.headers['content-type'],
      contains('application/json'),
    );
  });

  test('wireOk 把数据塞进 data 字段', () async {
    final response = wireOk({WireKey.version: 'v1'});

    expect(response.statusCode, HttpStatus.ok);
    expect(await response.body(), contains('"ok":true'));
    expect(await response.body(), contains('"version":"v1"'));
  });
}
