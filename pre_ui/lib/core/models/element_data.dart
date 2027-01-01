import 'package:share/share.dart';

/// 文件/目录列表中的一项。
///
/// 字段名与通信协议里的 `elements[]` 元素完全一致（[WireKey.name] /
/// [WireKey.isDirectory] / [WireKey.syncMode]），不需要再做一次改名映射。
class ElementData {
  const ElementData({
    required this.name,
    required this.syncMode,
    required this.isDirectory,
    this.path,
  });

  final String name;
  final SyncMode syncMode;
  final bool isDirectory;

  /// 版本内的完整虚拟路径（如 `mods/jei-1.21.1.jar`）。
  ///
  /// 普通 `list` 只描述当前目录，按需由 [name] 和当前目录拼出来，所以这里是
  /// null；`search` 的结果可能来自其他目录，服务端会在每个元素上带上完整
  /// 路径，界面据此显示「来自 …」并让右键操作落到正确的文件。
  final String? path;

  factory ElementData.fromJson(Map<String, dynamic> json) {
    return ElementData(
      name: json[WireKey.name] as String,
      syncMode: SyncMode.values.byName(json[WireKey.syncMode] as String),
      isDirectory: json[WireKey.isDirectory] as bool,
      path: json[WireKey.path] as String?,
    );
  }

  ElementData copyWith({String? name, SyncMode? syncMode, String? path}) {
    return ElementData(
      name: name ?? this.name,
      syncMode: syncMode ?? this.syncMode,
      isDirectory: isDirectory,
      path: path ?? this.path,
    );
  }
}
