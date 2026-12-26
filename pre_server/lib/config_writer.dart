import 'dart:io';

import 'package:toml/toml.dart';

/// 服务端 TOML 配置的默认位置（相对服务端工作目录）。
const String defaultConfigPath = 'resources/config.toml';

/// 规范化一个 `coveredDirs` 条目。
///
/// 只接受 `minecraftDir` 下的相对子目录，统一使用 `/` 分隔；
/// 拒绝绝对路径、盘符、`..` 和控制字符，避免把扫描范围带出 Minecraft 目录。
String normalizeCoveredDir(String raw) {
  final value = raw.trim().replaceAll(r'\', '/');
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

/// 把 [values] 写回 `config.toml`，并可用 [comments] 给键加行尾注释。
///
/// 只做文本级改写：按路径定位到 `键 = 值` 后原地替换值（需要时连同该行的
/// 行尾注释一起替换），文件里的其他内容 —— 其他键、字段顺序、已有注释、
/// `[https]` 这样的表 —— 都原样保留。之所以不整份重新序列化，是因为
/// `package:toml` 的 AST 不保存注释，`TomlDocument.toString()` 会把注释和
/// 字段顺序一起丢掉。
///
/// [values] 里出现的键才会被写入。值可以是标量、数组或嵌套 `Map`；嵌套
/// `Map` 按 TOML 表处理，例如 `{'https': {'enabled': true}}` 会写进 `[https]`
/// 段。文件里没有的键会补上：顶层键插在第一张表之前（没有表就插在最后一个
/// 顶层键后面），表内键插在该表末尾，整张表不存在时在文件末尾新建。
///
/// [comments] 是「键名 -> 注释」：给了注释就替换该行原有的行尾注释，没给就
/// 保留文件里原来的。键名用点号表示层级（`https.enabled`），顶层键直接写
/// 键名；传空字符串表示删掉该行的行尾注释。注释里的换行会被压成空格，
/// TOML 的行尾注释只能是一行。
///
/// 写回前会用 `TomlDocument.parse` 自检，解析失败就不落盘并抛
/// [FormatException]，避免把改坏的配置写到磁盘上。
Future<void> writeConfig(
  Map<String, dynamic> values, {
  String path = defaultConfigPath,
  Map<String, String> comments = const {},
}) async {
  final file = File(path);
  final original = file.existsSync() ? await file.readAsString() : '';
  var updated = original;

  for (final leaf in _flattenValues(values)) {
    final comment = comments[leaf.path.join('.')];
    updated = _TomlText(updated).setValue(leaf.path, leaf.value, comment);
  }

  if (updated == original) {
    return;
  }

  try {
    TomlDocument.parse(updated);
  } on Object catch (error) {
    throw FormatException('写入后的 config.toml 无法解析，已放弃写入：$error');
  }

  await file.writeAsString(updated, flush: true);
}

/// 一个待写入的叶子值；嵌套表被展开成 `['https', 'enabled']` 这样的路径。
class _Leaf {
  const _Leaf(this.path, this.value);

  final List<String> path;
  final Object? value;
}

Iterable<_Leaf> _flattenValues(
  Map<String, dynamic> values, [
  List<String> prefix = const [],
]) sync* {
  for (final entry in values.entries) {
    final path = [...prefix, entry.key];
    final value = entry.value;
    // 空 Map 当值写（内联表），非空 Map 当表展开，才能落到对应的 [表] 里。
    if (value is Map && value.isNotEmpty) {
      yield* _flattenValues(value.cast<String, dynamic>(), path);
    } else {
      yield _Leaf(path, value);
    }
  }
}

/// 一份 `config.toml` 文本的索引。
///
/// 扫描出表头和每个键值对的值区间，用于「定位后原地改写」。它不是完整的
/// TOML 解析器，只要求认出 `键 = 值`、`[表]`、字符串、数组、内联表这些结构，
/// 保证替换区间不会切进字符串里；真正写盘前还会用 [TomlDocument.parse] 自检。
class _TomlText {
  _TomlText(this.text) : newline = text.contains('\r\n') ? '\r\n' : '\n' {
    _scan();
  }

  /// 原始文本。
  final String text;

  /// 文件使用的换行符。
  final String newline;

  final List<_TomlEntry> _entries = [];
  final List<_TomlHeader> _headers = [];

  /// 改写 [path] 对应键的值，返回新的文本。
  ///
  /// [comment] 为 `null` 时保留该行原有的行尾注释；为空字符串时删掉注释；
  /// 其他情况替换成 [comment]。
  String setValue(List<String> path, Object? value, String? comment) {
    final entry = _findEntry(path);
    if (entry != null) {
      return _patch(entry, value, comment);
    }

    final tablePath = path.sublist(0, path.length - 1);
    final line =
        '${_formatKey(path.last)} = ${_formatValue(value, newline, '')}'
        '${comment == null ? '' : _commentSuffix(comment)}';
    final header = _findHeader(tablePath);

    if (header == null) {
      return tablePath.isEmpty
          ? _insertTopLevel(line)
          : _appendSection(tablePath, line);
    }

    final last = _lastEntryOf(tablePath);
    final pos = last?.lineEnd ?? header.lineEnd;
    return text.replaceRange(pos, pos, '$newline$line');
  }

  // --------------------------------------------------------------------------
  // 改写
  // --------------------------------------------------------------------------

  /// 原地替换一个已存在的键，先改注释再改值，避免前面的偏移失效。
  String _patch(_TomlEntry entry, Object? value, String? comment) {
    final formatted = _formatValue(value, newline, entry.indent);
    var updated = text;
    if (comment != null) {
      updated = updated.replaceRange(
        entry.valueEnd,
        entry.lineEnd,
        _commentSuffix(comment),
      );
    }
    return updated.replaceRange(entry.valueStart, entry.valueEnd, formatted);
  }

  /// 把顶层键插在第一张表之前；直接追加到文件末尾会落进最后一张表。
  ///
  /// 文件里没有（没被注释掉的）表时，插在最后一个顶层键后面 —— 追加到文件
  /// 末尾会跑到 `# [https]` 这类尾部注释块后面，看起来像是给注释块加的键。
  String _insertTopLevel(String line) {
    if (_headers.isEmpty) {
      if (_entries.isEmpty) {
        return _appendLine(line);
      }
      final last = _entries.last;
      final suffix = last.lineEnd >= text.length ? newline : '';
      return text.replaceRange(
        last.lineEnd,
        last.lineEnd,
        '$newline$line$suffix',
      );
    }
    final header = _headers.first;

    // 往回跳过表头前的空白，插到上一块内容的末尾，保留表头前的空行。
    var pos = header.start;
    while (pos > 0 && _isBlank(text.codeUnitAt(pos - 1))) {
      pos--;
    }
    final gap = text.substring(pos, header.start);
    final newlines = '\n'.allMatches(gap).length;

    final before = pos > 0 ? newline : '';
    final after = newlines >= 2 ? '' : newline * (2 - newlines);
    return text.replaceRange(pos, header.start, '$before$line$after$gap');
  }

  /// 追加到文件末尾（没有表时用），保证文件以换行结尾。
  String _appendLine(String line) {
    if (text.isEmpty) {
      return '$line$newline';
    }
    final separator = text.endsWith('\n') ? '' : newline;
    return '$text$separator$line$newline';
  }

  /// 在文件末尾新建一张表。
  String _appendSection(List<String> path, String line) {
    final header = '[${path.map(_formatKey).join('.')}]';
    var out = text;
    if (out.isNotEmpty && !out.endsWith('\n')) {
      out = '$out$newline';
    }
    if (out.isNotEmpty && !out.endsWith('$newline$newline')) {
      out = '$out$newline';
    }
    return '$out$header$newline$line$newline';
  }

  // --------------------------------------------------------------------------
  // 查找
  // --------------------------------------------------------------------------

  _TomlEntry? _findEntry(List<String> path) {
    for (final entry in _entries.reversed) {
      if (_samePath(entry.path, path)) {
        return entry;
      }
    }
    return null;
  }

  _TomlHeader? _findHeader(List<String> path) {
    for (final header in _headers.reversed) {
      if (_samePath(header.path, path)) {
        return header;
      }
    }
    return null;
  }

  /// 表 [tablePath] 里的最后一个键值对，用来决定新键插在哪一行后面。
  _TomlEntry? _lastEntryOf(List<String> tablePath) {
    for (final entry in _entries.reversed) {
      if (entry.path.length == tablePath.length + 1 &&
          _samePath(entry.path.sublist(0, tablePath.length), tablePath)) {
        return entry;
      }
    }
    return null;
  }

  // --------------------------------------------------------------------------
  // 扫描
  // --------------------------------------------------------------------------

  /// 逐行扫描，记录表头与 `键 = 值` 的区间。
  void _scan() {
    var path = <String>[];
    var pos = 0;
    while (pos < text.length) {
      final lineStart = pos;
      var i = pos;
      while (i < text.length && (text[i] == ' ' || text[i] == '\t')) {
        i++;
      }
      if (i >= text.length) {
        break;
      }
      if (_isNewline(i)) {
        pos = _nextLine(i);
        continue;
      }
      if (text[i] == '#') {
        pos = _nextLine(_endOfLine(i));
        continue;
      }

      if (text[i] == '[') {
        final arrayTable = _startsWith(i, '[[');
        final nameStart = i + (arrayTable ? 2 : 1);
        final close = _indexOf(arrayTable ? ']]' : ']', nameStart);
        final nameEnd = close < 0 ? text.length : close;
        path = _parseKeyPath(text.substring(nameStart, nameEnd));
        final afterName = close < 0
            ? text.length
            : close + (arrayTable ? 2 : 1);
        final lineEnd = _endOfLine(afterName);
        _headers.add(_TomlHeader(path: path, start: i, lineEnd: lineEnd));
        pos = _nextLine(lineEnd);
        continue;
      }

      final lineEndBound = _endOfLine(i);
      final equals = _indexOf('=', i);
      if (equals < 0 || equals > lineEndBound) {
        // 认不出来的行：跳过，交给写盘前的解析自检兜底。
        pos = _nextLine(lineEndBound);
        continue;
      }

      final keyPath = _parseKeyPath(text.substring(i, equals));
      if (keyPath.isEmpty) {
        pos = _nextLine(lineEndBound);
        continue;
      }

      var valueStart = equals + 1;
      while (valueStart < text.length &&
          (text[valueStart] == ' ' || text[valueStart] == '\t')) {
        valueStart++;
      }
      final valueEnd = _scanValue(valueStart);
      final lineEnd = _endOfLine(valueEnd);
      _entries.add(
        _TomlEntry(
          path: [...path, ...keyPath],
          indent: text.substring(lineStart, i),
          valueStart: valueStart,
          valueEnd: valueEnd,
          lineEnd: lineEnd,
        ),
      );
      pos = _nextLine(lineEnd);
    }
  }

  /// 找值的结束位置（返回下标之后一位）。
  int _scanValue(int start) {
    if (start >= text.length) {
      return start;
    }
    final char = text[start];

    if (char == '[') {
      return _balanced(start, '[', ']');
    }
    if (char == '{') {
      return _balanced(start, '{', '}');
    }
    if (char == '"' || char == "'") {
      if (_startsWith(start, '$char$char$char')) {
        return _multiline(start, '$char$char$char', escapes: char == '"');
      }
      return _singleLine(start, char, escapes: char == '"');
    }

    // 日期、数字、布尔之类的裸值：到行尾或注释为止。
    var end = start;
    while (end < text.length && !_isNewline(end) && text[end] != '#') {
      end++;
    }
    while (end > start && (text[end - 1] == ' ' || text[end - 1] == '\t')) {
      end--;
    }
    return end;
  }

  /// 匹配成对的 `[]` / `{}`，跳过里面的字符串和注释。
  int _balanced(int start, String open, String close) {
    var depth = 0;
    var i = start;
    while (i < text.length) {
      final char = text[i];
      if (char == '"' || char == "'") {
        i = _stringEnd(i);
        continue;
      }
      if (char == '#') {
        i = _nextLine(_endOfLine(i));
        continue;
      }
      if (char == open) {
        depth++;
      } else if (char == close) {
        depth--;
        if (depth == 0) {
          return i + 1;
        }
      }
      i++;
    }
    return text.length;
  }

  /// 字符串的结束位置，自动区分单行、多行和原始字符串。
  int _stringEnd(int start) {
    final quote = text[start];
    final delimiter = '$quote$quote$quote';
    if (_startsWith(start, delimiter)) {
      return _multiline(start, delimiter, escapes: quote == '"');
    }
    return _singleLine(start, quote, escapes: quote == '"');
  }

  /// 单行字符串的结束位置（返回闭合引号之后一位）。
  int _singleLine(int start, String quote, {required bool escapes}) {
    var i = start + 1;
    while (i < text.length) {
      final char = text[i];
      if (escapes && char == r'\') {
        i += 2;
        continue;
      }
      if (char == quote) {
        return i + 1;
      }
      if (_isNewline(i)) {
        return i;
      }
      i++;
    }
    return text.length;
  }

  /// 多行字符串的结束位置（返回闭合分隔符之后一位）。
  int _multiline(int start, String delimiter, {required bool escapes}) {
    var i = start + delimiter.length;
    while (i < text.length) {
      if (escapes && text[i] == r'\') {
        i += 2;
        continue;
      }
      if (_startsWith(i, delimiter)) {
        return i + delimiter.length;
      }
      i++;
    }
    return text.length;
  }

  /// 解析键路径，支持 `a.b` 和带引号的键。
  List<String> _parseKeyPath(String raw) {
    final parts = <String>[];
    final buffer = StringBuffer();
    var quote = '';
    var i = 0;

    while (i < raw.length) {
      final char = raw[i];
      if (quote.isNotEmpty) {
        if (quote == '"' && char == r'\' && i + 1 < raw.length) {
          buffer
            ..write(char)
            ..write(raw[i + 1]);
          i += 2;
          continue;
        }
        if (char == quote) {
          quote = '';
        }
        buffer.write(char);
        i++;
        continue;
      }
      if (char == '"' || char == "'") {
        quote = char;
        buffer.write(char);
        i++;
        continue;
      }
      if (char == '.') {
        _flushKeyPart(buffer, parts);
        i++;
        continue;
      }
      buffer.write(char);
      i++;
    }

    _flushKeyPart(buffer, parts);
    return parts;
  }

  void _flushKeyPart(StringBuffer buffer, List<String> parts) {
    final raw = buffer.toString().trim();
    buffer.clear();
    if (raw.isNotEmpty) {
      parts.add(_unquoteKey(raw));
    }
  }

  // --------------------------------------------------------------------------
  // 文本工具
  // --------------------------------------------------------------------------

  bool _startsWith(int pos, String pattern) =>
      pos + pattern.length <= text.length && text.startsWith(pattern, pos);

  int _indexOf(String pattern, int from) =>
      from >= text.length ? -1 : text.indexOf(pattern, from);

  bool _isNewline(int pos) => text[pos] == '\n' || text[pos] == '\r';

  /// 从 [from] 起本行换行符的下标；没有换行时返回文本长度。
  int _endOfLine(int from) {
    var i = from;
    while (i < text.length && !_isNewline(i)) {
      i++;
    }
    return i;
  }

  /// 下一行的起始下标。
  int _nextLine(int pos) {
    if (pos >= text.length) {
      return text.length;
    }
    if (text[pos] == '\r' && pos + 1 < text.length && text[pos + 1] == '\n') {
      return pos + 2;
    }
    return pos + 1;
  }
}

/// 一个键值对在文本里的位置。
class _TomlEntry {
  const _TomlEntry({
    required this.path,
    required this.indent,
    required this.valueStart,
    required this.valueEnd,
    required this.lineEnd,
  });

  /// 完整路径，例如 `['https', 'enabled']`。
  final List<String> path;

  /// 键前面的缩进，多行数组按它对齐。
  final String indent;

  /// 值文本的区间 `[valueStart, valueEnd)`。
  final int valueStart;
  final int valueEnd;

  /// 该行换行符的下标；文件末尾没有换行时等于文本长度。
  final int lineEnd;
}

/// 一个表头在文本里的位置。
class _TomlHeader {
  const _TomlHeader({
    required this.path,
    required this.start,
    required this.lineEnd,
  });

  final List<String> path;

  /// `[` 的下标。
  final int start;

  /// 该行换行符的下标。
  final int lineEnd;
}

bool _samePath(List<String> a, List<String> b) {
  if (a.length != b.length) {
    return false;
  }
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) {
      return false;
    }
  }
  return true;
}

bool _isBlank(int codeUnit) =>
    codeUnit == 0x20 ||
    codeUnit == 0x09 ||
    codeUnit == 0x0A ||
    codeUnit == 0x0D;

/// 把注释压成一行；空注释返回空串（调用方据此删掉行尾注释）。
String _commentSuffix(String comment) {
  final text = comment.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
  return text.isEmpty ? '' : ' # $text';
}

/// 把键写成裸键；含特殊字符时退化成带引号的键。
String _formatKey(String key) {
  if (RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(key)) {
    return key;
  }
  return '"${_escapeTomlString(key)}"';
}

/// 把 [value] 写成 TOML 值；多行数组按 [indent] 对齐。
String _formatValue(Object? value, String newline, String indent) {
  if (value is String) {
    return '"${_escapeTomlString(value)}"';
  }
  if (value is bool) {
    return value ? 'true' : 'false';
  }
  if (value is int) {
    return value.toString();
  }
  if (value is BigInt) {
    return value.toString();
  }
  if (value is double) {
    return _formatDouble(value);
  }
  if (value is List) {
    return _formatArray(value, newline, indent);
  }
  if (value is Map) {
    return _formatInlineTable(value, newline, indent);
  }
  throw FormatException('config.toml 不支持写入的类型：${value.runtimeType}');
}

String _formatDouble(double value) {
  if (value.isNaN) {
    return 'nan';
  }
  if (value.isInfinite) {
    return value.isNegative ? '-inf' : 'inf';
  }
  final text = value.toString();
  if (text.contains('.') || text.contains('e') || text.contains('E')) {
    return text;
  }
  return '$text.0';
}

String _formatArray(List<dynamic> values, String newline, String indent) {
  if (values.isEmpty) {
    return '[]';
  }
  final buffer = StringBuffer('[$newline');
  for (final value in values) {
    buffer.write(
      '$indent    ${_formatValue(value, newline, '$indent    ')},$newline',
    );
  }
  buffer.write('$indent]');
  return buffer.toString();
}

String _formatInlineTable(
  Map<dynamic, dynamic> value,
  String newline,
  String indent,
) {
  if (value.isEmpty) {
    return '{}';
  }
  final pairs = <String>[];
  for (final entry in value.entries) {
    final key = _formatKey('${entry.key}');
    final formatted = _formatValue(entry.value, newline, indent);
    pairs.add('$key = $formatted');
  }
  return '{ ${pairs.join(', ')} }';
}

/// 转义成 TOML 基本字符串的内容（含引号内部的换行和控制字符）。
String _escapeTomlString(String value) {
  final buffer = StringBuffer();
  for (final rune in value.runes) {
    switch (rune) {
      case 0x22:
        buffer.write(r'\"');
      case 0x5C:
        buffer.write(r'\\');
      case 0x08:
        buffer.write(r'\b');
      case 0x09:
        buffer.write(r'\t');
      case 0x0A:
        buffer.write(r'\n');
      case 0x0C:
        buffer.write(r'\f');
      case 0x0D:
        buffer.write(r'\r');
      default:
        if (rune < 0x20 || rune == 0x7F) {
          buffer.write('\\u${rune.toRadixString(16).padLeft(4, '0')}');
        } else {
          buffer.writeCharCode(rune);
        }
    }
  }
  return buffer.toString();
}

/// 去掉键两边的引号，并还原基本字符串里的转义。
String _unquoteKey(String raw) {
  if (raw.length < 2) {
    return raw;
  }
  final first = raw[0];
  final last = raw[raw.length - 1];
  if (first != last || (first != '"' && first != "'")) {
    return raw;
  }
  final body = raw.substring(1, raw.length - 1);
  if (first == "'") {
    return body;
  }
  return body.replaceAll(r'\"', '"').replaceAll(r'\\', r'\');
}
