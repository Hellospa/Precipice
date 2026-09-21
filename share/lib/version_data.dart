class VersionData {
  String version = '';
  String description = '';
  List<String> childVersion = [];
  DateTime timestamp;

  VersionData({
    required this.version,
    required this.description,
    required this.childVersion,
    required this.timestamp,
  });

  static List<VersionData> fromJson(List<dynamic> json) {
    return json.map((e) {
      return VersionData(
        version: e['version'] as String,
        description: e['description'] as String,
        childVersion: (e['childVersion'] as List<dynamic>).cast<String>(),
        timestamp: DateTime.parse(e['timestamp'] as String),
      );
    }).toList();
  }

  Map<String, dynamic> toJson() {
    return {
      'version': version,
      'description': description,
      'childVersion': childVersion,
      'timestamp': timestamp.toIso8601String(),
    };
  }
}
