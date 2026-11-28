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
password = "pw"
minecraftDir = "/srv/mc"
coveredDirs = [
    "mods",
]
copyThreadCount = 4

[https]
enabled = false
''';

  Map<String, dynamic> parseConfig() {
    return TomlDocument.parse(configFile.readAsStringSync()).toMap();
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
    expect(normalizeMinecraftDir('  D:\\MC  '), r'D:\MC');
    expect(() => normalizeMinecraftDir('  '), throwsFormatException);
    expect(() => normalizeMinecraftDir('a\nb'), throwsFormatException);
  });

  test('更新 coveredDirs 保留注释和其他配置', () async {
    configFile.writeAsStringSync(sample);

    await updateConfigFile(
      path: configFile.path,
      coveredDirs: const ['mods', 'config'],
    );

    final text = configFile.readAsStringSync();
    expect(text, contains('# 顶部注释要保留'));
    final config = parseConfig();
    expect(config[WireConfig.coveredDirs], ['mods', 'config']);
    expect(config[WireConfig.copyThreadCount], 4);
    expect(config[WireConfig.https], isA<Map<String, dynamic>>());
  });

  test('更新 minecraftDir 会转义 Windows 反斜杠', () async {
    configFile.writeAsStringSync(sample);

    await updateConfigFile(
      path: configFile.path,
      minecraftDir: r'D:\MC\instance',
    );

    expect(parseConfig()[WireConfig.minecraftDir], r'D:\MC\instance');
  });

  test('缺少 coveredDirs 时插到第一张表之前，不会落进 [https]', () async {
    configFile.writeAsStringSync('''
password = "pw"
minecraftDir = "/srv/mc"

[https]
enabled = false
''');

    await updateConfigFile(
      path: configFile.path,
      coveredDirs: const ['mods'],
    );

    final config = parseConfig();
    expect(config[WireConfig.coveredDirs], ['mods']);
    expect(
      (config[WireConfig.https] as Map).containsKey(
        WireConfig.coveredDirs,
      ),
      isFalse,
    );
  });
}
