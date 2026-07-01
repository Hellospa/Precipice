import 'dart:io';
import 'package:pre_server/server_context.dart';
import 'package:path/path.dart' as p;

/// copy files from minecraft files to sync directory
void copyFrom() {
  const syncDir = 'base';
  final config = loadConfig();
  final minecraftDir = config['minecraftDir'] as String;
  final coveredDirs = (config['coveredDirs'] as List).cast<String>();
  final minecraftDirs = Directory(minecraftDir)
      .listSync(recursive: true)
      .whereType<Directory>()
      .where((dir) {
        final relativePath = p.relative(dir.path, from: minecraftDir);
        return coveredDirs.any(relativePath.startsWith);
      })
      .toList();
  for (final dir in minecraftDirs) {
    copyDirectories('$syncDir/${p.relative(dir.path, from: minecraftDir)}', dir.path);
  }
}

/// copy files from sync directory to minecraft files
void copyTo() {
  const syncDir = 'base';
  final config = loadConfig();
  final minecraftDir = config['minecraftDir'] as String;
  final coveredDirs = (config['coveredDirs'] as List).cast<String>();
  final syncDirs = Directory(syncDir)
      .listSync(recursive: true)
      .whereType<Directory>()
      .where((dir) {
        final relativePath = p.relative(dir.path, from: syncDir);
        return coveredDirs.any(relativePath.startsWith);
      })
      .toList();
  for (final dir in syncDirs) {
    copyDirectories(minecraftDir, dir.path);
  }
}

void copyDirectories(String dest, String src, {String? rootSrc}) {
  rootSrc ??= src;
  final dir = Directory(src);
  if (!dir.existsSync()) {
    return;
  }
  final destDir = Directory(dest);
  if (!destDir.existsSync()) {
    destDir.createSync(recursive: true);
  }
  for (final file in dir.listSync(recursive: false)) {
    if (file is File) {
      final relativePath = p.relative(file.path, from: rootSrc);
      final destFile = File(p.join(dest, relativePath));
      destFile.parent.createSync(recursive: true);
      destFile.writeAsBytesSync(file.readAsBytesSync());
    } else if (file is Directory) {
      copyDirectories(dest, file.path, rootSrc: rootSrc);
    }
  }
}
