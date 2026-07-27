import 'dart:io';
import 'package:pre_server/server_context.dart';
import 'package:path/path.dart' as p;

/// copy files orientated from/to
enum CopyOrientation { from, to, whatever }

/// copy files from minecraft files to sync directory
Future<void> copyFrom() async {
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
    await copyDirectories(
      '$syncDir/${p.relative(dir.path, from: minecraftDir)}',
      dir.path,
      copyOrientation: CopyOrientation.from,
    );
  }
}

/// copy files from sync directory to minecraft files
Future<void> copyTo() async {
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
    await copyDirectories(
      minecraftDir,
      dir.path,
      copyOrientation: CopyOrientation.to,
    );
  }
}

Future<void> copyDirectories(
  String dest,
  String src, {
  String? rootSrc,
  CopyOrientation copyOrientation = CopyOrientation.whatever,
  int maxCopyThreads = 4,
}) async {
  rootSrc ??= src;
  final dir = Directory(src);
  if (!dir.existsSync()) {
    return;
  }
  final destDir = Directory(dest);
  if (!destDir.existsSync()) {
    destDir.createSync(recursive: true);
  }

  final entries = dir.listSync();
  final files = entries.whereType<File>().toList();
  final directories = entries.whereType<Directory>().toList();

  if (maxCopyThreads <= 0) {
    maxCopyThreads = 1;
  }

  final chunks = List<List<File>>.generate(maxCopyThreads, (_) => <File>[]);
  for (var i = 0; i < files.length; i++) {
    chunks[i % maxCopyThreads].add(files[i]);
  }

  final tasks = <Future<void>>[];
  for (final chunk in chunks) {
    if (chunk.isEmpty) continue;
    tasks.add(
      Future.wait(
        chunk.map((file) {
          final destPath = p.join(dest, p.basename(file.path));
          return _copyFile(file.path, destPath);
        }),
      ),
    );
  }
  await Future.wait(tasks);

  for (final subdir in directories) {
    final childDest = p.join(dest, p.basename(subdir.path));
    await copyDirectories(
      childDest,
      subdir.path,
      rootSrc: rootSrc,
      copyOrientation: copyOrientation,
      maxCopyThreads: maxCopyThreads,
    );
  }

  if (copyOrientation == CopyOrientation.from ||
      copyOrientation == CopyOrientation.whatever) {
    final destMFFile = File(p.join(dest, 'manifest.json'));
    if (!destMFFile.existsSync()) {
      destMFFile
        ..createSync(recursive: true)
        ..writeAsStringSync('{"defalutMode": 0, "specifications": []}');
      return;
    }
  }
}

Future<void> _copyFile(
  String src,
  String dest, {
  CopyOrientation copyOrientation = CopyOrientation.whatever,
}) async {
  final file = File(src);
  if (!file.existsSync()) {
    return;
  }
  if ((copyOrientation == CopyOrientation.to ||
          copyOrientation == CopyOrientation.whatever) &&
      src.endsWith('manifest.json')) {
    return;
  }
  final destFile = File(dest);
  destFile.parent.createSync(recursive: true);
  await file.copy(dest);
}
