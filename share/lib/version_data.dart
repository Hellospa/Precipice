import 'wire.dart';

/// 版本树里的一个版本记录。
///
/// 序列化键名全部来自 [WireKey]（与 `share/lib/wire.dart` 同一张表），
/// 服务端与 UI 因此不必各自硬编码一套字符串。
class VersionData {
  VersionData({
    required this.version,
    required this.description,
    required this.childVersions,
    required this.timestamp,
  });

  String version;
  String description;
  List<String> childVersions;
  DateTime timestamp;

  /// 把版本数组解析成 [VersionData] 列表。
  static List<VersionData> fromJson(List<dynamic> json) {
    return json.map((e) {
      final map = e as Map<String, dynamic>;
      return VersionData(
        version: map[WireKey.version] as String,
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
      WireKey.description: description,
      WireKey.childVersions: childVersions,
      WireKey.timestamp: timestamp.toIso8601String(),
    };
  }
}
