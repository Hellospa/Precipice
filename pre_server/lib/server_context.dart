import 'dart:convert';
import 'dart:io';
import 'package:toml/toml.dart' as toml;

/// Represents the context of the server
/// including configuration and allowed tokens.
class ServerContext {
  ServerContext();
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

/// Load configuration from a TOML file.
Map<String, dynamic> loadConfig() {
  final file = File('resources/config.toml');
  if (!file.existsSync()) {
    throw Exception('config.toml file not found');
  }
  final content = file.readAsStringSync();
  final config = toml.TomlDocument.parse(content).toMap();
  return config;
}
