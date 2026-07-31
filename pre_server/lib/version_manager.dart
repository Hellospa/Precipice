import 'dart:io';
import 'package:share/file_task.dart';

class versionData {
  factory versionData.fromJson(Map<String, String> json) {
    return versionData(
      json['version']!,
      json['description']!,
      DateTime.parse(json['timeStamp']!),
      json['parentVersion']!.split(',').toList(),
    );
  }

  String version;
  String description;
  final DateTime timeStamp;
  List<String> childVersions = [];

  versionData(
    this.version,
    this.description,
    this.timeStamp,
    this.childVersions,
  );

  Map<String, dynamic> toJson() {
    return {
      'version': version,
      'description': description,
      'timeStamp': timeStamp.toIso8601String(),
      'parentVersion': childVersions.join(','),
    };
  }
}

class VersionManager {
  List<versionData> versions = [];
  String? currentVersion;
  List<FileTask> cachedTasks = [];
  
  void addVersion(versionData version) {
    versions.add(version);
  }

  void removeVersion(String version) {
    final toRemove = <String>{};

    versionData? findVersion(String ver) {
      for (final item in versions) {
        if (item.version == ver) {
          return item;
        }
      }
      return null;
    }

    void collectDescendants(String ver) {
      if (!toRemove.add(ver)) {
        return;
      }
      final node = findVersion(ver);
      if (node == null) {
        return;
      }
      for (final child in node.childVersions) {
        collectDescendants(child);
      }
    }

    collectDescendants(version);
    versions.removeWhere((item) => toRemove.contains(item.version));
    for (final item in versions) {
      item.childVersions.removeWhere(toRemove.contains);
    }
  }
}
