import 'dart:io';

/// 服务端 TOML 配置的默认位置（相对服务端工作目录）。
const String defaultConfigPath = 'resources/config.toml';

/// 规范化一个 `coveredDirs` 条目。
///
/// 只接受 `minecraftDir` 下的相对子目录，统一使用 `/` 分隔；
/// 拒绝绝对路径、盘符、`..` 和控制字符，避免把扫描范围带出 Minecraft 目录。
String normalizeCoveredDir(String raw) {
  final value = raw.trim().replaceAll('\\', '/');
  if (value.isEmpty) {
    throw const FormatException('目录不能为空。');
  }
  if (value.startsWith('/') || RegExp('^[A-Za-z]:').hasMatch(value)) {
    throw const FormatException('请填写相对 Minecraft 目录的子目录。');
  }
  if (value.contains(':')) {
    throw const FormatException('目录名不能包含冒号。');
  }

  final segments = <String>[];
  for (final segment in value.split('/')) {
    if (segment.isEmpty || segment == '.') {
      continue;
    }
    if (segment == '..') {
      throw const FormatException('目录不能包含 ".."。');
    }
    if (segment.contains('\n') ||
        segment.contains('\r') ||
        segment.contains('\t') ||
        segment.contains('\x00')) {
      throw const FormatException('目录名包含非法字符。');
    }
    segments.add(segment);
  }
  if (segments.isEmpty) {
    throw const FormatException('目录不能为空。');
  }
  return segments.join('/');
}

/// 规范化 `minecraftDir`：去掉首尾空白，拒绝空值和换行。
///
/// 允许绝对路径或服务端工作目录下的相对路径，是否真实存在由路由层检查。
String normalizeMinecraftDir(String raw) {
  final value = raw.trim();
  if (value.isEmpty) {
    throw const FormatException('Minecraft 目录不能为空。');
  }
  if (value.contains('\n') || value.contains('\r') || value.contains('\x00')) {
    throw const FormatException('Minecraft 目录包含非法字符。');
  }
  return value;
}

/// 把配置写回 `config.toml`。
///
/// 只替换 `coveredDirs` 数组和 `minecraftDir` 标量，保留注释、HTTPS 表
/// 和其他配置；不做整份 TOML 重新序列化，避免丢注释或改变字段顺序。
Future<void> updateConfigFile({
  String path = defaultConfigPath,
  List<String>? coveredDirs,
  String? minecraftDir,
}) async {
  final file = File(path);
  final original = await file.readAsString();
  var updated = original;

  if (coveredDirs != null) {
    updated = _replaceCoveredDirs(updated, coveredDirs);
  }
  if (minecraftDir != null) {
    updated = _replaceMinecraftDir(updated, minecraftDir);
  }
  if (updated != original) {
    await file.writeAsString(updated, flush: true);
  }
}

String _replaceCoveredDirs(String text, List<String> coveredDirs) {
  final newline = text.contains('\r\n') ? '\r\n' : '\n';
  final pattern = RegExp(
    r'^([ \t]*)coveredDirs[ \t]*=[ \t]*\[',
    multiLine: true,
  );
  final match = pattern.firstMatch(text);

  if (match == null) {
    // 配置里没有这个字段时插到第一张表之前；直接追加到文件末尾会落进
    // 最后一个 TOML 表（例如 [https]），变成那张表的子键。
    final line =
        'coveredDirs = ${_formatArray(coveredDirs, '', newline)}$newline';
    final table = RegExp(r'^[ \t]*\[', multiLine: true).firstMatch(text);
    final index = table?.start ?? text.length;
    return text.replaceRange(index, index, line);
  }

  final open = text.indexOf('[', match.start);
  final close = _matchingBracket(text, open);
  if (close < 0) {
    throw const FormatException('config.toml 里的 coveredDirs 数组没有闭合。');
  }

  final indent = match.group(1) ?? '';
  final replacement =
      '${indent}coveredDirs = ${_formatArray(coveredDirs, indent, newline)}';
  return text.replaceRange(match.start, close + 1, replacement);
}

String _replaceMinecraftDir(String text, String minecraftDir) {
  final newline = text.contains('\r\n') ? '\r\n' : '\n';
  final pattern = RegExp(
    r'^([ \t]*)minecraftDir[ \t]*=[ \t]*"(?:[^"\\]|\\.)*"',
    multiLine: true,
  );
  final match = pattern.firstMatch(text);
  final line = 'minecraftDir = "${_escapeTomlString(minecraftDir)}"';

  if (match == null) {
    final table = RegExp(r'^[ \t]*\[', multiLine: true).firstMatch(text);
    final index = table?.start ?? text.length;
    return text.replaceRange(index, index, '$line$newline');
  }

  return text.replaceRange(
    match.start,
    match.end,
    '${match.group(1) ?? ''}$line',
  );
}

String _formatArray(List<String> values, String indent, String newline) {
  if (values.isEmpty) {
    return '[]';
  }
  final buffer = StringBuffer('[$newline');
  for (final value in values) {
    buffer.write('$indent    "${_escapeTomlString(value)}",$newline');
  }
  buffer.write('$indent]');
  return buffer.toString();
}

String _escapeTomlString(String value) {
  return value.replaceAll('\\', '\\\\').replaceAll('"', '\\"');
}

/// 从 [open] 处的 `[` 开始找配对的 `]`，跳过字符串里的方括号。
int _matchingBracket(String text, int open) {
  var depth = 0;
  var inString = false;
  var escaped = false;
  for (var i = open; i < text.length; i++) {
    final char = text[i];
    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (char == '\\') {
        escaped = true;
      } else if (char == '"') {
        inString = false;
      }
      continue;
    }
    if (char == '"') {
      inString = true;
    } else if (char == '[') {
      depth++;
    } else if (char == ']') {
      depth--;
      if (depth == 0) {
        return i;
      }
    }
  }
  return -1;
}
