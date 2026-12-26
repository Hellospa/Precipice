import 'dart:io';

import 'package:pre_server/covered_dirs.dart';
import 'package:share/share.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempDir;
  late Directory minecraftDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('covered_dirs_test');
    minecraftDir = Directory('${tempDir.path}/mc')..createSync();
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('只扫一层目录：认识的算 must，其他存在的目录算 optional', () {
    for (final name in [
      'mods',
      'config',
      'kubejs',
      'resourcepacks',
      'shaderpacks',
    ]) {
      Directory('${minecraftDir.path}/$name').createSync();
    }
    File('${minecraftDir.path}/options.txt').writeAsStringSync('fov:90');

    final result = scanPossibleCoveredDirs(minecraftDir.path);

    expect(result, {
      'config': SyncMode.must,
      'kubejs': SyncMode.must,
      'mods': SyncMode.must,
      'resourcepacks': SyncMode.optional,
      'shaderpacks': SyncMode.optional,
    });
    // 结果按名字排序，UI 里不会每次扫描都换位置。
    expect(result.keys.toList(), [...result.keys]..sort());
  });

  test('跳过运行时目录、隐藏目录和文件', () {
    for (final name in ['mods', 'logs', 'crash-reports', 'saves', 'debug']) {
      Directory('${minecraftDir.path}/$name').createSync();
    }
    Directory('${minecraftDir.path}/.hidden').createSync();
    File('${minecraftDir.path}/mods.jar').writeAsBytesSync([1, 2, 3]);

    expect(scanPossibleCoveredDirs(minecraftDir.path).keys, ['mods']);
  });

  test('目录名大小写不敏感地匹配 must 名单', () {
    Directory('${minecraftDir.path}/Mods').createSync();
    Directory('${minecraftDir.path}/Config').createSync();

    expect(scanPossibleCoveredDirs(minecraftDir.path), {
      'Config': SyncMode.must,
      'Mods': SyncMode.must,
    });
  });

  test('空目录返回空表；目录不存在抛 FormatException', () {
    expect(scanPossibleCoveredDirs(minecraftDir.path), isEmpty);
    expect(
      () => scanPossibleCoveredDirs('${tempDir.path}/missing'),
      throwsFormatException,
    );
  });
}
