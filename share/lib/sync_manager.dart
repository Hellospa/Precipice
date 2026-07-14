import 'dart:convert';
import 'dart:io';

enum SyncMode { must, optional, ignore }

class Specification {
  final String name;
  final SyncMode syncMode;

  Specification(this.name, this.syncMode);
}

class SyncModeManager {
  SyncMode defaultMode = SyncMode.must;
  List<Specification> specifications = [];

  SyncModeManager();

  void fromSMFile(String filePath) {
    final fileContent = File(filePath).readAsStringSync();
    fromJson(fileContent);
  }

  void fromJson(String json) {
    final Map<String, dynamic> jsonMap = jsonDecode(json);
    defaultMode = SyncMode.values[jsonMap['defaultMode'] as int];
    specifications = (jsonMap['specifications'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(
          (spec) => Specification(
            spec['name'] as String,
            SyncMode.values[spec['syncMode'] as int],
          ),
        )
        .toList();
  }

  Map<String, dynamic> toJson() {
    return {
      'defaultMode': defaultMode.index,
      'specifications': specifications.map((spec) {
        return {'name': spec.name, 'syncMode': spec.syncMode.index};
      }).toList(),
    };
  }

  void addSpecification(String name, SyncMode syncMode) {
    specifications.add(Specification(name, syncMode));
  }

  void removeSpecification(String name) {
    specifications.removeWhere((spec) => spec.name == name);
  }

  void setDefaultMode(SyncMode mode) {
    defaultMode = mode;
  }

  SyncMode getSyncMode(String fileName) {
    for (final spec in specifications) {
      if (fileName.contains(spec.name)) {
        return spec.syncMode;
      }
    }
    return defaultMode;
  }
}
