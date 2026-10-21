import 'dart:convert';
import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pre_server/auth.dart';
import 'package:pre_server/server_context.dart';
import 'package:share/share.dart';
import 'package:test/test.dart';

import '../routes/api/_middleware.dart' as api;
import '../routes/download/_middleware.dart' as download;
import '../routes/login.dart' as login;

class _MockRequestContext extends Mock implements RequestContext {}

class _MockRequest extends Mock implements Request {}

/// 鉴权是“四端统一”里最容易各写一套的地方，这里把规则钉死：
/// 一个头（Authorization）、一种方案（Bearer）、两种角色（admin / download）。
void main() {
  late ServerContext serverContext;

  const adminToken = 'admin-token';
  const downloadCode = 'download-code';

  setUp(() {
    serverContext = ServerContext()
      ..config = {
        WireConfig.password: 'secret',
        WireConfig.downloadCode: downloadCode,
      };
    serverContext.allowedTokens.add(adminToken);
  });

  RequestContext context({
    Map<String, String> headers = const {},
    String body = '',
    HttpMethod method = HttpMethod.post,
  }) {
    final request = _MockRequest();
    when(() => request.method).thenReturn(method);
    when(() => request.headers).thenReturn(headers);
    when(() => request.body()).thenAnswer((_) async => body);
    when(() => request.uri).thenReturn(Uri.parse('http://localhost/'));

    final ctx = _MockRequestContext();
    when(() => ctx.read<ServerContext>()).thenReturn(serverContext);
    when(() => ctx.request).thenReturn(request);
    return ctx;
  }

  Map<String, dynamic> envelope(String raw) =>
      jsonDecode(raw) as Map<String, dynamic>;

  Future<Map<String, dynamic>> errorCodeOf(Response response) async {
    final body = envelope(await response.body());
    expect(body[WireKey.ok], isFalse);
    return (body[WireKey.error] as Map<String, dynamic>);
  }

  group('bearerToken', () {
    test('大小写不敏感地取 Bearer token', () {
      expect(
        bearerToken(
          _requestWith({
            'authorization': 'bearer   abc123  ',
          }),
        ),
        'abc123',
      );
    });

    test('没有头、方案不对、token 为空时返回 null', () {
      expect(bearerToken(_requestWith({})), isNull);
      expect(bearerToken(_requestWith({'Authorization': 'Basic abc'})), isNull);
      expect(bearerToken(_requestWith({'Authorization': 'Bearer   '})), isNull);
    });
  });

  group('/login', () {
    test('密码正确时发 token（成功信封）', () async {
      final response = await login.onRequest(
        context(
          body: jsonEncode({
            WireKey.command: WireCommand.login,
            WireKey.password: 'secret',
          }),
        ),
      );

      expect(response.statusCode, HttpStatus.ok);
      final body = envelope(await response.body());
      expect(body[WireKey.ok], isTrue);
      final token = (body[WireKey.data] as Map<String, dynamic>)[WireKey.token];
      expect(token, isA<String>());
      expect(serverContext.allowedTokens, contains(token));
    });

    test('密码错误时 401 invalid_credentials', () async {
      final response = await login.onRequest(
        context(
          body: jsonEncode({
            WireKey.command: WireCommand.login,
            WireKey.password: 'wrong',
          }),
        ),
      );

      expect(response.statusCode, HttpStatus.unauthorized);
      expect(
        (await errorCodeOf(response))[WireKey.code],
        WireError.invalidCredentials,
      );
    });

    test('带着有效 token 再来登录时 400 already_authenticated', () async {
      final response = await login.onRequest(
        context(
          headers: {Wire.authHeader: '${Wire.bearerPrefix}$adminToken'},
          body: jsonEncode({
            WireKey.command: WireCommand.login,
            WireKey.password: 'secret',
          }),
        ),
      );

      expect(response.statusCode, HttpStatus.badRequest);
      expect(
        (await errorCodeOf(response))[WireKey.code],
        WireError.alreadyAuthenticated,
      );
    });

    test('command 不是 login 时 400 invalid_command', () async {
      final response = await login.onRequest(
        context(body: jsonEncode({WireKey.command: 'nope'})),
      );
      expect(response.statusCode, HttpStatus.badRequest);
      expect(
        (await errorCodeOf(response))[WireKey.code],
        WireError.invalidCommand,
      );
    });
  });

  group('/api 中间件', () {
    Future<Response> run(RequestContext ctx) async =>
        await api.middleware((_) async => Response(body: 'ok'))(ctx);

    test('缺凭证 401', () async {
      final response = await run(context());
      expect(response.statusCode, HttpStatus.unauthorized);
      expect(
        (await errorCodeOf(response))[WireKey.code],
        WireError.unauthorized,
      );
    });

    test('admin token 放行', () async {
      final response = await run(
        context(headers: {Wire.authHeader: '${Wire.bearerPrefix}$adminToken'}),
      );
      expect(response.statusCode, HttpStatus.ok);
    });

    test('下载码不能当 admin 用', () async {
      final response = await run(
        context(headers: {Wire.authHeader: '${Wire.bearerPrefix}$downloadCode'}),
      );
      expect(response.statusCode, HttpStatus.unauthorized);
    });
  });

  group('/download 中间件', () {
    Future<Response> run(RequestContext ctx) async =>
        await download.middleware((_) async => Response(body: 'zip'))(ctx);

    test('下载码放行', () async {
      final response = await run(
        context(headers: {Wire.authHeader: '${Wire.bearerPrefix}$downloadCode'}),
      );
      expect(response.statusCode, HttpStatus.ok);
    });

    test('admin token 不能用于下载', () async {
      final response = await run(
        context(headers: {Wire.authHeader: '${Wire.bearerPrefix}$adminToken'}),
      );
      expect(response.statusCode, HttpStatus.unauthorized);
    });

    test('配置里没有 downloadCode 时 500 not_configured', () async {
      serverContext.config = {WireConfig.password: 'secret'};
      final response = await run(context());
      expect(response.statusCode, HttpStatus.internalServerError);
      expect(
        (await errorCodeOf(response))[WireKey.code],
        WireError.notConfigured,
      );
    });
  });
}

/// 只带请求头的假 [Request]，用于测 [bearerToken]。
Request _requestWith(Map<String, String> headers) {
  final request = _MockRequest();
  when(() => request.headers).thenReturn(headers);
  return request;
}
