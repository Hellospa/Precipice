import 'dart:convert';
import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';
import 'package:test/test.dart';
import 'package:toml/toml.dart';

import '../../routes/api/advanced.dart' as route;

class _MockRequestContext extends Mock implements RequestContext {}

class _MockRequest extends Mock implements Request {}

void main() {
  late Directory tempDir;
  late Directory minecraftDir;
  late File configFile;
  late ServerContext serverContext;
  late IndexerDatabase indexer;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('advanced_route_test');
    minecraftDir = Directory('${tempDir.path}/mc')..createSync();
    Directory('${minecraftDir.path}/mods').createSync();
    File(
      '${minecraftDir.path}/mods/a.jar',
    ).writeAsBytesSync([1, 2, 3]);
    Directory('${minecraftDir.path}/config').createSync();

    configFile = File('${tempDir.path}/config.toml')
      ..writeAsStringSync('''
password = "pw"
minecraftDir = "${minecraftDir.path.replaceAll('\\', '\\\\')}"
coveredDirs = [
    "mods",
]
copyThreadCount = 2
''');

    indexer = IndexerDatabase('${tempDir.path}/base')..init();
    serverContext = ServerContext()
      ..config = {
        WireConfig.password: 'pw',
        WireConfig.minecraftDir: minecraftDir.path,
        WireConfig.coveredDirs: ['mods'],
        WireConfig.copyThreadCount: 2,
      }
      ..addData('blob', BlobStore('${tempDir.path}/base'))
      ..addData('indexer', indexer)
      ..addData('configPath', configFile.path);
  });

  tearDown(() {
    indexer.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  RequestContext contextFor(Map<String, dynamic> body) {
    final request = _MockRequest();
    when(() => request.method).thenReturn(HttpMethod.post);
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

  Future<String> reauth() async {
    final data = await dataOf(
      await route.onRequest(
        contextFor({
          WireKey.command: WireCommand.advancedReauth,
          WireKey.password: 'pw',
        }),
      ),
    );
    return data[WireKey.elevatedToken] as String;
  }

  Map<String, dynamic> configFromFile() =>
      TomlDocument.parse(configFile.readAsStringSync()).toMap();

  test('reauth 密码错误返回 401，正确时签发提权 token', () async {
    final wrong = await route.onRequest(
      contextFor({
        WireKey.command: WireCommand.advancedReauth,
        WireKey.password: 'bad',
      }),
    );
    expect(wrong.statusCode, 401);
    final wrongBody = await envelopeOf(wrong);
    expect(
      (wrongBody[WireKey.error] as Map)[WireKey.code],
      WireError.invalidCredentials,
    );

    final data = await dataOf(
      await route.onRequest(
        contextFor({
          WireKey.command: WireCommand.advancedReauth,
          WireKey.password: 'pw',
        }),
      ),
    );
    expect(data[WireKey.elevatedToken], isNotEmpty);
    expect(data[WireKey.elevationExpiresAt], isA<String>());
  });

  test('没有提权 token 时高级命令返回 401 reauth_required', () async {
    final response = await route.onRequest(
      contextFor({WireKey.command: WireCommand.advancedInfo}),
    );
    expect(response.statusCode, 401);
    final body = await envelopeOf(response);
    expect(
      (body[WireKey.error] as Map)[WireKey.code],
      WireError.reauthRequired,
    );
  });

  test('info 返回当前配置摘要', () async {
    final token = await reauth();
    final data = await dataOf(
      await route.onRequest(
        contextFor({
          WireKey.command: WireCommand.advancedInfo,
          WireKey.elevatedToken: token,
        }),
      ),
    );

    expect(data[WireKey.minecraftDir], minecraftDir.path);
    expect(data[WireKey.coveredDirs], ['mods']);
    expect(data[WireKey.copyThreadCount], 2);
    expect(data[WireKey.httpsEnabled], isFalse);
  });

  test('add_covered_dir 更新内存与 config.toml，重复添加不重复写', () async {
    final token = await reauth();
    final data = await dataOf(
      await route.onRequest(
        contextFor({
          WireKey.command: WireCommand.advancedAddCoveredDir,
          WireKey.elevatedToken: token,
          WireKey.coveredDir: 'config',
        }),
      ),
    );

    expect(data[WireKey.coveredDirs], ['mods', 'config']);
    expect(data[WireKey.created], isTrue);
    expect(serverContext.config[WireConfig.coveredDirs], ['mods', 'config']);
    expect(configFromFile()[WireConfig.coveredDirs], ['mods', 'config']);

    final again = await dataOf(
      await route.onRequest(
        contextFor({
          WireKey.command: WireCommand.advancedAddCoveredDir,
          WireKey.elevatedToken: token,
          WireKey.coveredDir: 'config',
        }),
      ),
    );
    expect(again[WireKey.created], isFalse);
    expect(again[WireKey.coveredDirs], ['mods', 'config']);
  });

  test('目录不存在或越界时拒绝添加', () async {
    final token = await reauth();
    for (final dir in ['missing', '../outside']) {
      final response = await route.onRequest(
        contextFor({
          WireKey.command: WireCommand.advancedAddCoveredDir,
          WireKey.elevatedToken: token,
          WireKey.coveredDir: dir,
        }),
      );
      expect(response.statusCode, 400, reason: dir);
    }
  });

  test('remove_covered_dir 至少保留一个目录', () async {
    final token = await reauth();
    await route.onRequest(
      contextFor({
        WireKey.command: WireCommand.advancedAddCoveredDir,
        WireKey.elevatedToken: token,
        WireKey.coveredDir: 'config',
      }),
    );

    final removed = await dataOf(
      await route.onRequest(
        contextFor({
          WireKey.command: WireCommand.advancedRemoveCoveredDir,
          WireKey.elevatedToken: token,
          WireKey.coveredDir: 'mods',
        }),
      ),
    );
    expect(removed[WireKey.coveredDirs], ['config']);
    expect(configFromFile()[WireConfig.coveredDirs], ['config']);

    final last = await route.onRequest(
      contextFor({
        WireKey.command: WireCommand.advancedRemoveCoveredDir,
        WireKey.elevatedToken: token,
        WireKey.coveredDir: 'config',
      }),
    );
    expect(last.statusCode, 400);
  });

  test('set_minecraft_dir 更新配置并校验目录存在', () async {
    final token = await reauth();
    final other = Directory('${tempDir.path}/other')..createSync();

    final data = await dataOf(
      await route.onRequest(
        contextFor({
          WireKey.command: WireCommand.advancedSetMinecraftDir,
          WireKey.elevatedToken: token,
          WireKey.minecraftDir: other.path,
        }),
      ),
    );
    expect(data[WireKey.minecraftDir], other.path);
    expect(configFromFile()[WireConfig.minecraftDir], other.path);

    final missing = await route.onRequest(
      contextFor({
        WireKey.command: WireCommand.advancedSetMinecraftDir,
        WireKey.elevatedToken: token,
        WireKey.minecraftDir: '${tempDir.path}/missing',
      }),
    );
    expect(missing.statusCode, 400);
  });

  test('copy_from 生成版本，内容未变化时 created=false', () async {
    final token = await reauth();

    final first = await dataOf(
      await route.onRequest(
        contextFor({
          WireKey.command: WireCommand.advancedCopyFrom,
          WireKey.elevatedToken: token,
        }),
      ),
    );
    final version = first[WireKey.version] as String;
    expect(version, startsWith('copy-'));
    expect(first[WireKey.created], isTrue);
    expect(indexer.listFiles(version), contains('mods/a.jar'));
    expect(
      indexer.versionData.map((node) => node.version),
      contains(version),
    );

    final second = await dataOf(
      await route.onRequest(
        contextFor({
          WireKey.command: WireCommand.advancedCopyFrom,
          WireKey.elevatedToken: token,
        }),
      ),
    );
    expect(second[WireKey.created], isFalse);
  });

  test('lock 立即作废提权 token', () async {
    final token = await reauth();
    await route.onRequest(
      contextFor({
        WireKey.command: WireCommand.advancedLock,
        WireKey.elevatedToken: token,
      }),
    );

    final response = await route.onRequest(
      contextFor({
        WireKey.command: WireCommand.advancedInfo,
        WireKey.elevatedToken: token,
      }),
    );
    expect(response.statusCode, 401);
  });
}
