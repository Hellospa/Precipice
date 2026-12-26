import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:pre_server/config_writer.dart';
import 'package:pre_server/server_logger.dart';
import 'package:share/share.dart';
import 'package:toml/toml.dart' as toml;

/// Represents the context of the server
/// including configuration and allowed tokens.
class ServerContext {
  ServerContext();

  /// 进程启动时间；仪表盘的“已运行”用它计算。测试里可直接改。
  DateTime startedAt = DateTime.now();

  /// 配置是否来自一份**已经存在**的 `config.toml`。
  ///
  /// `false` 表示这次启动没找到配置文件，[loadConfig] 刚生成了一份默认配置：
  /// 密码和下载码是随机生成的，`minecraftDir` 还是空的。服务端照常能跑，但
  /// 还不能真正同步 —— UI 可以据此把用户引导到首次配置。
  bool initialized = true;

  /// 密码是否还是默认状态（`config.toml` 里没设密码，或 `passwordChanged = false`）。
  ///
  /// 独立于 [initialized]：首次启动之后配置文件就存在了，但密码可能一直没设 /
  /// 没改过，UI 需要一直提示这个风险。
  bool get passwordIsDefault =>
      !hasPassword || config[WireConfig.passwordChanged] == false;

  /// 是否已经设置过管理员密码（`password` 非空）。
  bool get hasPassword {
    final value = config[WireConfig.password];
    return value is String && value.isNotEmpty;
  }

  Map<String, dynamic> config = {};
  Set<String> allowedTokens = {};

  /// 高级设置二次验证签发的短期 token -> 过期时间。
  ///
  /// 只存在内存里：服务端重启后需要重新输密码，符合“高级操作临时授权”的语义。
  final Map<String, DateTime> elevationTokens = {};

  /// the data that is stored in the server context.
  /// They don't need to be saved to a file. They are stored in memory.
  Map<String, dynamic> data = {};

  /// Load allowed tokens from a JSON file.
  void fromContext(String contextPath) {
    final context = File(contextPath);
    if (context.existsSync()) {
      final content = context.readAsStringSync();
      final data = jsonDecode(content) as Map<String, dynamic>;
      allowedTokens = Set.from(data['allowedTokens'] as List);
    } else {
      allowedTokens = {};
    }
  }

  /// Save allowed tokens to a JSON file.
  void toContext(String contextPath) {
    final context = File(contextPath);
    final content = jsonEncode({'allowedTokens': allowedTokens.toList()});
    context.writeAsStringSync(content);
  }

  /// Add data to the server context.
  void addData(String key, dynamic value) {
    data[key] = value;
  }

  /// Get data from the server context.
  /// Returns null if the key is not found.
  dynamic getData(String key) {
    return data[key];
  }
}

/// 加载 `config.toml`。
/// 文件不存在时不会报错，而是把 [defaultConfig]（带注释和 `[https]` 模板）
/// 写到 [path]，并把 [context] 的 [ServerContext.initialized] 置为 false。
/// 返回的是**磁盘上那份配置**的解析结果，保证内存和文件一致。
Future<Map<String, dynamic>> loadConfig({
  String path = defaultConfigPath,
  ServerContext? context,
}) async {
  final file = File(path);
  if (!file.existsSync()) {
    await _writeDefaultConfig(path);
    context?.initialized = false;
    serverLogger.log('config.toml not found, wrote a default config to $path');
  }
  final content = await file.readAsString();
  final config = toml.TomlDocument.parse(content).toMap();
  // 顺手放回 context，[ServerContext.passwordIsDefault] 之类的派生状态读的是它。
  context?.config = config;
  return config;
}

/// `config.toml` 的实际路径。
///
/// 测试里用 `context.addData('configPath', ...)` 指到临时文件，生产环境就是
/// [defaultConfigPath]。
String configPathOf(ServerContext context) {
  final value = context.data['configPath'];
  return value is String && value.isNotEmpty ? value : defaultConfigPath;
}

/// 首次启动时写进 `config.toml` 的默认配置。
///
/// 密码**故意留空**：不预先塞一个谁都不知道的随机密码，由用户在首次配置页里
/// 自己设（`/bootstrap`），没设之前登录一律 409 引导到配置页。
/// 下载码是给客户端用的凭证，随机生成没关系，省得用户自己编。
Map<String, dynamic> defaultConfig() => {
  WireConfig.password: '',
  WireConfig.passwordChanged: false,
  WireConfig.minecraftDir: '',
  WireConfig.coveredDirs: const <String>[],
  WireConfig.copyThreadCount: 4,
  WireConfig.downloadCode: _randomSecret(16),
  WireConfig.maxDownloadPackCount: 50,
};

/// [defaultConfig] 每一项的行尾注释，写进文件后仍然是自解释的。
const Map<String, String> defaultConfigComments = {
  WireConfig.password: '管理密码：首次配置时设置，至少 8 位，只有你知道。',
  WireConfig.passwordChanged: '服务端维护：密码设过没有。false 表示还不能登录。',
  WireConfig.minecraftDir: 'Minecraft 服务端目录（绝对路径或相对工作目录）；留空表示还没配好。',
  WireConfig.coveredDirs: '要同步到 Precipice 的子目录，例如 ["mods", "config"]。',
  WireConfig.copyThreadCount: '复制文件用的线程数，不要超过机器的 CPU 核心数。',
  WireConfig.downloadCode: '客户端下载用的下载码，放在请求头 Authorization: Bearer <code> 里。',
  WireConfig.maxDownloadPackCount: '单次 /download 请求最多打包多少个文件。',
};

/// 默认配置末尾追加的 HTTPS 说明：和手写的配置样例保持一样的引导。
const String httpsConfigTemplate = '''
# HTTPS：默认关闭（走 HTTP）。要启用就取消下面四行的注释并填好证书路径，
# 重启服务端后同一个端口改说 HTTPS；客户端也要换成 https://。
# [https]
# enabled = true
# certFile = "resources/certs/server.crt"
# keyFile = "resources/certs/server.key"
# keyPassword = ""
''';

/// 把默认配置写到 [path]，再补上 [httpsConfigTemplate]。
Future<void> _writeDefaultConfig(String path) async {
  final file = File(path);
  if (!file.parent.existsSync()) {
    file.parent.createSync(recursive: true);
  }
  await writeConfig(
    defaultConfig(),
    path: path,
    comments: defaultConfigComments,
  );
  // 注释块没法通过 writeConfig 写（它只写键值），生成完默认键值后追加。
  // 前面补一个换行，让 HTTPS 说明和上面那组配置之间空一行 —— Dart 的
  // 多行字符串会吃掉开头紧跟 `'''` 的那个换行。
  await file.writeAsString(
    '\n$httpsConfigTemplate',
    mode: FileMode.append,
    flush: true,
  );
}

/// [bytes] 字节的平台安全随机数，输出十六进制串。
String _randomSecret(int bytes) {
  final random = Random.secure();
  return List.generate(
    bytes,
    (_) => random.nextInt(256),
  ).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
}
