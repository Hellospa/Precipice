/// 把虚拟路径规范化为不带首尾斜杠的相对路径（'' 为根）。
String normalizePath(String path) {
  var normalized = path.replaceAll(r'\', '/').trim();
  while (normalized.startsWith('/')) {
    normalized = normalized.substring(1);
  }
  while (normalized.endsWith('/') && normalized.isNotEmpty) {
    normalized = normalized.substring(0, normalized.length - 1);
  }
  return normalized;
}

/// 拼接虚拟路径，自动规范化。
String joinPath(String parent, String name) {
  final base = normalizePath(parent);
  final child = normalizePath(name);
  return base.isEmpty ? child : '$base/$child';
}

/// 返回父目录，根目录返回 ''。
String parentPath(String path) {
  final normalized = normalizePath(path);
  if (normalized.isEmpty) {
    return '';
  }
  final index = normalized.lastIndexOf('/');
  return index < 0 ? '' : normalized.substring(0, index);
}

/// 返回路径最后一段（文件名/文件夹名）。
String baseName(String path) {
  final normalized = normalizePath(path);
  if (normalized.isEmpty) {
    return normalized;
  }
  return normalized.substring(normalized.lastIndexOf('/') + 1);
}
