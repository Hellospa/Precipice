import 'dart:io';

import 'package:pre_server/server_context.dart';
import 'package:share/share.dart';
import 'package:test/test.dart';
import 'package:toml/toml.dart';

void main() {
  late Directory tempDir;
  late File configFile;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('load_config_test');
    configFile = File('${tempDir.path}/config.toml');
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('ServerContext 默认算已初始化', () {
    expect(ServerContext().initialized, isTrue);
  });

  test('配置文件不存在时生成默认配置，并把 initialized 置为 false', () async {
    final context = ServerContext();

    final config = await loadConfig(path: configFile.path, context: context);

    expect(configFile.existsSync(), isTrue);
    expect(context.initialized, isFalse);

    // 默认值要够服务端直接跑起来：密码留空等用户自己设，下载码是随机串。
    expect(config[WireConfig.password], '');
    expect(config[WireConfig.passwordChanged], isFalse);
    expect(context.passwordIsDefault, isTrue);
    expect(config[WireConfig.minecraftDir], '');
    expect(config[WireConfig.coveredDirs], isEmpty);
    expect(config[WireConfig.copyThreadCount], 4);
    expect(config[WireConfig.downloadCode], hasLength(32));
    expect(config[WireConfig.maxDownloadPackCount], 50);

    // 生成的文件是自解释的：带每一项的注释和 HTTPS 模板。
    final text = configFile.readAsStringSync();
    expect(text, contains('# 管理密码'));
    expect(text, contains('# [https]'));

    // 返回的是磁盘上那份配置，不是内存里的默认值。
    expect(TomlDocument.parse(text).toMap(), config);
  });

  test('已存在的配置文件原样读回，initialized 保持 true', () async {
    const source = 'password = "pw" # 已有配置\nminecraftDir = "/srv/mc"\n';
    configFile.writeAsStringSync(source);
    final context = ServerContext();

    final config = await loadConfig(path: configFile.path, context: context);

    expect(context.initialized, isTrue);
    expect(context.passwordIsDefault, isFalse);
    expect(config[WireConfig.password], 'pw');
    expect(config[WireConfig.minecraftDir], '/srv/mc');
    expect(configFile.readAsStringSync(), source);
  });

  test('不传 context 也能加载，父目录不存在时会创建', () async {
    final nested = File('${tempDir.path}/a/b/config.toml');

    final config = await loadConfig(path: nested.path);

    expect(nested.existsSync(), isTrue);
    expect(config[WireConfig.copyThreadCount], 4);
  });

  test('两次生成的下载码不重复', () async {
    final first = await loadConfig(path: configFile.path);
    final second = await loadConfig(
      path: File('${tempDir.path}/other.toml').path,
    );

    expect(
      first[WireConfig.downloadCode],
      isNot(second[WireConfig.downloadCode]),
    );
  });
}
