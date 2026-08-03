import 'dart:io';
import 'dart:typed_data';

import 'package:pre_server/sync.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempDir;
  late String minecraftDir;
  late String storageRoot;
  late Map<String, dynamic> config;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('sync_test');
    minecraftDir = '${tempDir.path}/mc';
    storageRoot = '${tempDir.path}/base';
    config = {
      'minecraftDir': minecraftDir,
      'coveredDirs': ['mods'],
    };
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('copyFrom 把文件存入 blob 并建立索引', () async {
    Directory('$minecraftDir/mods').createSync(recursive: true);
    File('$minecraftDir/mods/a.jar').writeAsBytesSync([1, 2, 3]);
    Directory('$minecraftDir/mods/sub').createSync(recursive: true);
    File('$minecraftDir/mods/sub/b.jar').writeAsBytesSync([4, 5]);

    await copyFrom(version: 'v1', config: config, storageRoot: storageRoot);

    final indexer = IndexerDatabase(storageRoot)..init();
    final files = indexer.listFiles('v1');
    expect(files.keys, containsAll(['mods/a.jar', 'mods/sub/b.jar']));
    expect(files['mods/a.jar'], isNotEmpty);
    expect(Directory('$storageRoot/blob').listSync().length, 2);
    indexer.close();
  });

  test('copyFrom 相同内容只存一个 blob', () async {
    Directory('$minecraftDir/mods').createSync(recursive: true);
    final data = Uint8List.fromList(List.generate(64, (i) => i));
    File('$minecraftDir/mods/a.jar').writeAsBytesSync(data);
    File('$minecraftDir/mods/b.jar').writeAsBytesSync(Uint8List.fromList(data));

    await copyFrom(version: 'v1', config: config, storageRoot: storageRoot);

    expect(Directory('$storageRoot/blob').listSync().length, 1);
  });

  test('copyFrom 会清除快照里已消失的文件', () async {
    Directory('$minecraftDir/mods').createSync(recursive: true);
    File('$minecraftDir/mods/a.jar').writeAsBytesSync([1]);
    File('$minecraftDir/mods/b.jar').writeAsBytesSync([2]);

    await copyFrom(version: 'v1', config: config, storageRoot: storageRoot);
    File('$minecraftDir/mods/b.jar').deleteSync();
    await copyFrom(version: 'v1', config: config, storageRoot: storageRoot);

    final indexer = IndexerDatabase(storageRoot)..init();
    expect(indexer.listFiles('v1').keys, ['mods/a.jar']);
    indexer.close();
  });

  test('copyTo 恢复快照，deleteMissing 时清理多余文件', () async {
    Directory('$minecraftDir/mods').createSync(recursive: true);
    File('$minecraftDir/mods/a.jar').writeAsBytesSync([1, 2, 3]);

    await copyFrom(version: 'v1', config: config, storageRoot: storageRoot);

    // 修改源目录：删掉 a.jar，新增一个不属于版本的 extra.jar
    File('$minecraftDir/mods/a.jar').deleteSync();
    File('$minecraftDir/mods/extra.jar').writeAsBytesSync([9]);

    await copyTo(
      version: 'v1',
      config: config,
      storageRoot: storageRoot,
      deleteMissing: true,
    );

    expect(File('$minecraftDir/mods/a.jar').existsSync(), isTrue);
    expect(File('$minecraftDir/mods/a.jar').readAsBytesSync(), [1, 2, 3]);
    expect(File('$minecraftDir/mods/extra.jar').existsSync(), isFalse);
  });
}
