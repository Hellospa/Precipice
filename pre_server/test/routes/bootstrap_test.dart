import 'dart:convert';
import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pre_server/server_context.dart';
import 'package:share/share.dart';
import 'package:test/test.dart';
import 'package:toml/toml.dart';

import '../../routes/bootstrap.dart' as bootstrap;
import '../../routes/login.dart' as login;

class _MockRequestContext extends Mock implements RequestContext {}

class _MockRequest extends Mock implements Request {}

void main() {
  late Directory tempDir;
  late File configFile;
  late ServerContext serverContext;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('bootstrap_route_test');
    configFile = File('${tempDir.path}/config.toml')
      ..writeAsStringSync('password = ""\npasswordChanged = false\n');
    serverContext = ServerContext()
      ..config = {
        WireConfig.password: '',
        WireConfig.passwordChanged: false,
      }
      ..addData('configPath', configFile.path);
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  RequestContext contextFor(Map<String, dynamic> body) {
    final request = _MockRequest();
    when(() => request.method).thenReturn(HttpMethod.post);
    when(() => request.headers).thenReturn(const <String, String>{});
    when(request.body).thenAnswer((_) async => jsonEncode(body));

    final context = _MockRequestContext();
    when(() => context.read<ServerContext>()).thenReturn(serverContext);
    when(() => context.request).thenReturn(request);
    return context;
  }

  Future<Map<String, dynamic>> envelopeOf(Response response) async =>
      jsonDecode(await response.body()) as Map<String, dynamic>;

  Future<Map<String, dynamic>> dataOf(Response response) async {
    final body = await envelopeOf(response);
    expect(body[WireKey.ok], isTrue, reason: '$body');
    return body[WireKey.data] as Map<String, dynamic>;
  }

  test('没设密码时登录返回 409 not_configured', () async {
    final response = await login.onRequest(
      contextFor({
        WireKey.command: WireCommand.login,
        WireKey.password: 'whatever',
      }),
    );

    expect(response.statusCode, 409);
    final body = await envelopeOf(response);
    expect(
      (body[WireKey.error] as Map)[WireKey.code],
      WireError.notConfigured,
    );
  });

  test('status 是公开的，只回答有没有密码', () async {
    var data = await dataOf(
      await bootstrap.onRequest(
        contextFor({WireKey.command: WireCommand.bootstrapStatus}),
      ),
    );
    expect(data[WireKey.hasPassword], isFalse);

    serverContext.config[WireConfig.password] = 'pw';
    data = await dataOf(
      await bootstrap.onRequest(
        contextFor({WireKey.command: WireCommand.bootstrapStatus}),
      ),
    );
    expect(data[WireKey.hasPassword], isTrue);
  });

  test('bootstrap 设置第一个密码：写回 config.toml 并直接返回 token', () async {
    final data = await dataOf(
      await bootstrap.onRequest(
        contextFor({
          WireKey.command: WireCommand.bootstrapSetPassword,
          WireKey.password: 'new-password-1',
        }),
      ),
    );

    final token = data[WireKey.token] as String;
    expect(token, isNotEmpty);
    expect(serverContext.hasPassword, isTrue);
    expect(serverContext.passwordIsDefault, isFalse);
    expect(serverContext.allowedTokens, contains(token));

    final saved = TomlDocument.parse(configFile.readAsStringSync()).toMap();
    expect(saved[WireConfig.password], 'new-password-1');
    expect(saved[WireConfig.passwordChanged], isTrue);

    // 设好之后再调 bootstrap：409，不再接受任何命令。
    final again = await bootstrap.onRequest(
      contextFor({
        WireKey.command: WireCommand.bootstrapSetPassword,
        WireKey.password: 'another-password',
      }),
    );
    expect(again.statusCode, 409);

    // 新密码可以正常登录。
    final logged = await dataOf(
      await login.onRequest(
        contextFor({
          WireKey.command: WireCommand.login,
          WireKey.password: 'new-password-1',
        }),
      ),
    );
    expect(logged[WireKey.token], isNotEmpty);
  });

  test('bootstrap 拒绝过短的密码，且不动文件', () async {
    final response = await bootstrap.onRequest(
      contextFor({
        WireKey.command: WireCommand.bootstrapSetPassword,
        WireKey.password: '1234567',
      }),
    );

    expect(response.statusCode, 400);
    expect(serverContext.hasPassword, isFalse);
    expect(configFile.readAsStringSync(), contains('password = ""'));
  });
}
