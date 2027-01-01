import 'wire.dart';

/// 版本树里的一个版本记录。
///
/// 序列化键名全部来自 [WireKey]（与 `share/lib/wire.dart` 同一张表），
/// 服务端与 UI 因此不必各自硬编码一套字符串。
///
/// [version] 是**不可变的版本 ID**（线上沿用 `version` 字段名，所有接口、
/// 索引行、缓冲区、任务参数、客户端缓存的 `currentVersion` 引用的都是它）；
/// [name] 是给人看的显示名，可以随时改名，不影响任何引用。
class VersionData {
  VersionData({
    required this.version,
    required this.description,
    required this.childVersions,
    required this.timestamp,
    String? name,
  }) : name = name ?? version;

  /// 不可变版本 ID；改名的只有 [name]。
  String version;

  /// 可变的显示名；缺省等于 ID（兼容旧数据/旧服务端）。
  String name;
  String description;

  /// 子版本 ID 列表。
  List<String> childVersions;
  DateTime timestamp;

  /// 把版本数组解析成 [VersionData] 列表。
  static List<VersionData> fromJson(List<dynamic> json) {
    return json.map((e) {
      final map = e as Map<String, dynamic>;
      return VersionData(
        version: map[WireKey.version] as String,
        name: (map[WireKey.name] as String?) ?? map[WireKey.version] as String,
        description: map[WireKey.description] as String,
        childVersions: (map[WireKey.childVersions] as List<dynamic>)
            .cast<String>(),
        timestamp: DateTime.parse(map[WireKey.timestamp] as String),
      );
    }).toList();
  }

  Map<String, dynamic> toJson() {
    return {
      WireKey.version: version,
      WireKey.name: name,
      WireKey.description: description,
      WireKey.childVersions: childVersions,
      WireKey.timestamp: timestamp.toIso8601String(),
    };
  }
}
