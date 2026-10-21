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
  });

  final String name;
  final SyncMode syncMode;
  final bool isDirectory;

  factory ElementData.fromJson(Map<String, dynamic> json) {
    return ElementData(
      name: json[WireKey.name] as String,
      syncMode: SyncMode.values.byName(json[WireKey.syncMode] as String),
      isDirectory: json[WireKey.isDirectory] as bool,
    );
  }

  ElementData copyWith({String? name, SyncMode? syncMode}) {
    return ElementData(
      name: name ?? this.name,
      syncMode: syncMode ?? this.syncMode,
      isDirectory: isDirectory,
    );
  }
}
