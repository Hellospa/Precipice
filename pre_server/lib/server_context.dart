import 'dart:convert';
import 'dart:io';
import 'package:toml/toml.dart' as toml;

class ServerContext {
  ServerContext(this.config);
  Map<String, dynamic> config;
  Set<String> allowedTokens = {};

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

  void toContext(String contextPath) {
    final context = File(contextPath);
    final content = jsonEncode({'allowedTokens': allowedTokens.toList()});
    context.writeAsStringSync(content);
  }
}

Map<String, dynamic> loadConfig() {
  final file = File('resources/config.toml');
  if (!file.existsSync()) {
    throw Exception('config.toml file not found');
  }
  final content = file.readAsStringSync();
  final config = toml.TomlDocument.parse(content).toMap();
  return config;
}
