import 'dart:io';

import 'package:pre_server/config_writer.dart';
import 'package:share/share.dart';
import 'package:test/test.dart';
import 'package:toml/toml.dart';

void main() {
  late Directory tempDir;
  late File configFile;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('config_writer_test');
    configFile = File('${tempDir.path}/config.toml');
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  const sample = '''
# 顶部注释要保留
password = "pw" # 管理员密码
minecraftDir = "/srv/mc" # 原来的 MC 目录
coveredDirs = [
    "mods",
] # 需要同步的目录
copyThreadCount = 4

[https]
enabled = false # 先关掉
''';

  Map<String, dynamic> parseConfig() {
    return TomlDocument.parse(configFile.readAsStringSync()).toMap();
  }

  /// 取第一行以 [prefix] 开头的完整行，方便断言行尾注释。
  String lineOf(String text, String prefix) {
    return text
        .split('\n')
        .firstWhere(
          (line) => line.startsWith(prefix),
          orElse: () => '<missing: $prefix>',
        );
  }

  test('coveredDir 只接受 minecraftDir 下的相对子目录', () {
    expect(normalizeCoveredDir(' config '), 'config');
    expect(normalizeCoveredDir(r'mods\config'), 'mods/config');
    expect(normalizeCoveredDir('a//b/./c'), 'a/b/c');

    for (final invalid in [
      '',
      '/abs',
      r'C:\mc',
      '../mods',
      'mods/../x',
      'a:b',
    ]) {
      expect(
        () => normalizeCoveredDir(invalid),
        throwsFormatException,
        reason: invalid,
      );
    }
  });

  test('minecraftDir 去掉首尾空白并拒绝换行', () {
    expect(normalizeMinecraftDir(r'  D:\MC  '), r'D:\MC');
    expect(() => normalizeMinecraftDir('  '), throwsFormatException);
    expect(() => normalizeMinecraftDir('a\nb'), throwsFormatException);
  });

  test('写入 coveredDirs 保留注释和其他配置', () async {
    configFile.writeAsStringSync(sample);

    await writeConfig({
      'coveredDirs': ['mods', 'config'],
    }, path: configFile.path);

    final text = configFile.readAsStringSync();
    expect(text, contains('# 顶部注释要保留'));
    expect(lineOf(text, 'password'), 'password = "pw" # 管理员密码');
    // 数组换行写了，闭合括号后面的行尾注释也要留着
    expect(lineOf(text, '] #'), '] # 需要同步的目录');

    final config = parseConfig();
    expect(config[WireConfig.coveredDirs], ['mods', 'config']);
    expect(config[WireConfig.copyThreadCount], 4);
    expect(config[WireConfig.https], isA<Map<String, dynamic>>());
  });

  test('写入 minecraftDir 会转义 Windows 反斜杠', () async {
    configFile.writeAsStringSync(sample);

    await writeConfig({
      'minecraftDir': r'D:\MC\instance',
    }, path: configFile.path);

    expect(parseConfig()[WireConfig.minecraftDir], r'D:\MC\instance');
  });

  test('缺少 coveredDirs 时插到第一张表之前，不会落进 [https]', () async {
    configFile.writeAsStringSync('''
password = "pw"
minecraftDir = "/srv/mc"

[https]
enabled = false
''');

    await writeConfig({
      'coveredDirs': ['mods'],
    }, path: configFile.path);

    final config = parseConfig();
    expect(config[WireConfig.coveredDirs], ['mods']);
    expect(
      (config[WireConfig.https] as Map).containsKey(
        WireConfig.coveredDirs,
      ),
      isFalse,
    );
  });

  test('注释参数可以替换、保留和删除行尾注释', () async {
    configFile.writeAsStringSync(sample);

    await writeConfig(
      {'minecraftDir': '/srv/mc2'},
      path: configFile.path,
      comments: {'minecraftDir': '新的 MC 目录'},
    );
    expect(
      lineOf(configFile.readAsStringSync(), 'minecraftDir'),
      'minecraftDir = "/srv/mc2" # 新的 MC 目录',
    );

    await writeConfig(
      {'copyThreadCount': 8},
      path: configFile.path,
      comments: {'copyThreadCount': '线程数'},
    );
    expect(
      lineOf(configFile.readAsStringSync(), 'copyThreadCount'),
      'copyThreadCount = 8 # 线程数',
    );

    // 不传注释就保留文件里原来的行尾注释
    await writeConfig({'password': 'pw2'}, path: configFile.path);
    expect(
      lineOf(configFile.readAsStringSync(), 'password'),
      'password = "pw2" # 管理员密码',
    );

    // 空字符串表示删掉行尾注释
    await writeConfig(
      {'password': 'pw3'},
      path: configFile.path,
      comments: {'password': ''},
    );
    expect(
      lineOf(configFile.readAsStringSync(), 'password'),
      'password = "pw3"',
    );
  });

  test('文件里没有的顶层键会补写，并带上注释', () async {
    configFile.writeAsStringSync(sample);

    await writeConfig(
      {'newSwitch': true},
      path: configFile.path,
      comments: {'newSwitch': '新增开关'},
    );

    final text = configFile.readAsStringSync();
    expect(lineOf(text, 'newSwitch'), 'newSwitch = true # 新增开关');
    expect(text.indexOf('newSwitch'), lessThan(text.indexOf('[https]')));
    expect(parseConfig()['newSwitch'], isTrue);
  });

  test('嵌套 Map 写进对应的表，缺的键补在表内', () async {
    configFile.writeAsStringSync(sample);

    await writeConfig(
      {
        'https': {
          'enabled': true,
          'keyFile': 'resources/certs/server.key',
        },
      },
      path: configFile.path,
    );

    final config = parseConfig();
    final https = config[WireConfig.https] as Map;
    expect(https[WireConfig.enabled], isTrue);
    expect(https['keyFile'], 'resources/certs/server.key');
    // 已存在的键只换值，行尾注释保留
    expect(
      lineOf(configFile.readAsStringSync(), 'enabled'),
      'enabled = true # 先关掉',
    );
  });

  test('文件里没有的表会在末尾新建', () async {
    configFile.writeAsStringSync(sample);

    await writeConfig(
      {
        'extra': {'port': 8080, 'name': 'test'},
      },
      path: configFile.path,
      comments: {'extra.name': '名字'},
    );

    final text = configFile.readAsStringSync();
    expect(text, contains('[extra]'));
    expect(lineOf(text, 'name'), 'name = "test" # 名字');
    expect(parseConfig()['extra'], {'port': 8080, 'name': 'test'});
  });

  test('末尾只有注释掉的表时，新键插在最后一个键后面', () async {
    configFile.writeAsStringSync('''
password = "pw"

# HTTPS：默认关闭（走 HTTP）
# [https]
# enabled = true
''');

    await writeConfig(
      {'newKey': 1},
      path: configFile.path,
      comments: {'newKey': '新键'},
    );

    final lines = configFile.readAsStringSync().split('\n');
    expect(lines[0], 'password = "pw"');
    expect(lines[1], 'newKey = 1 # 新键');
    expect(configFile.readAsStringSync(), contains('# [https]'));
  });

  test('文件不存在时按 values 新建', () async {
    final target = File('${tempDir.path}/new.toml');

    await writeConfig(
      {
        'a': 1,
        'b': ['x'],
      },
      path: target.path,
      comments: {'a': '甲'},
    );

    expect(target.existsSync(), isTrue);
    final text = target.readAsStringSync();
    expect(lineOf(text, 'a'), 'a = 1 # 甲');
    expect(TomlDocument.parse(text).toMap(), {
      'a': 1,
      'b': ['x'],
    });
  });

  test('不支持的类型抛 FormatException 且不改动文件', () async {
    configFile.writeAsStringSync(sample);

    await expectLater(
      writeConfig({'when': DateTime(2020)}, path: configFile.path),
      throwsFormatException,
    );

    expect(configFile.readAsStringSync(), sample);
  });

  test('重复写入相同的值是幂等的', () async {
    configFile.writeAsStringSync(sample);
    const values = <String, dynamic>{
      'coveredDirs': ['mods'],
      'copyThreadCount': 4,
    };

    await writeConfig(values, path: configFile.path);
    final first = configFile.readAsStringSync();

    await writeConfig(values, path: configFile.path);

    expect(configFile.readAsStringSync(), first);
    expect(first, sample);
  });
}
