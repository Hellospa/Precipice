import 'package:share/share.dart';

/// 文件/目录列表中的一项。
class ElementData {
  const ElementData({
    required this.fileName,
    required this.syncMode,
    required this.isDirectory,
  });

  final String fileName;
  final SyncMode syncMode;
  final bool isDirectory;

  factory ElementData.fromJson(Map<String, dynamic> json) {
    return ElementData(
      fileName: json['name'] as String,
      syncMode: SyncMode.values.byName(json['syncMode'] as String),
      isDirectory: json['isDirectory'] as bool,
    );
  }

  ElementData copyWith({String? fileName, SyncMode? syncMode}) {
    return ElementData(
      fileName: fileName ?? this.fileName,
      syncMode: syncMode ?? this.syncMode,
      isDirectory: isDirectory,
    );
  }
}
