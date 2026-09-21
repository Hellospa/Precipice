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
  late BlobStore store;
  late IndexerDatabase indexer;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('sync_test');
    minecraftDir = '${tempDir.path}/mc';
    storageRoot = '${tempDir.path}/base';
    config = {
      'minecraftDir': minecraftDir,
      'coveredDirs': ['mods'],
    };
    store = BlobStore(storageRoot);
    indexer = IndexerDatabase(storageRoot)..init();
  });

  tearDown(() {
    indexer.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('copyFrom 把文件存入 blob 并建立索引', () async {
    Directory('$minecraftDir/mods').createSync(recursive: true);
    File('$minecraftDir/mods/a.jar').writeAsBytesSync([1, 2, 3]);
    Directory('$minecraftDir/mods/sub').createSync(recursive: true);
    File('$minecraftDir/mods/sub/b.jar').writeAsBytesSync([4, 5]);

    await copyFrom(
      store: store,
      indexer: indexer,
      version: 'v1',
      config: config,
    );

    final files = indexer.listFiles('v1');
    expect(files.keys, containsAll(['mods/a.jar', 'mods/sub/b.jar']));
    expect(files['mods/a.jar'], isNotEmpty);
    expect(Directory('$storageRoot/blob').listSync().length, 2);
  });

  test('copyFrom 相同内容只存一个 blob', () async {
    Directory('$minecraftDir/mods').createSync(recursive: true);
    final data = Uint8List.fromList(List.generate(64, (i) => i));
    File('$minecraftDir/mods/a.jar').writeAsBytesSync(data);
    File('$minecraftDir/mods/b.jar').writeAsBytesSync(Uint8List.fromList(data));

    await copyFrom(
      store: store,
      indexer: indexer,
      version: 'v1',
      config: config,
    );

    expect(Directory('$storageRoot/blob').listSync().length, 1);
  });

  test('copyFrom 会清除快照里已消失的文件', () async {
    Directory('$minecraftDir/mods').createSync(recursive: true);
    File('$minecraftDir/mods/a.jar').writeAsBytesSync([1]);
    File('$minecraftDir/mods/b.jar').writeAsBytesSync([2]);

    await copyFrom(
      store: store,
      indexer: indexer,
      version: 'v1',
      config: config,
    );
    File('$minecraftDir/mods/b.jar').deleteSync();
    await copyFrom(
      store: store,
      indexer: indexer,
      version: 'v1',
      config: config,
    );

    expect(indexer.listFiles('v1').keys, ['mods/a.jar']);
  });

  test('copyFrom 内容没变时不创建新版本', () async {
    Directory('$minecraftDir/mods').createSync(recursive: true);
    File('$minecraftDir/mods/a.jar').writeAsBytesSync([1, 2, 3]);

    await copyFrom(
      store: store,
      indexer: indexer,
      version: 'v1',
      config: config,
    );
    final created = await copyFrom(
      store: store,
      indexer: indexer,
      version: 'v2',
      config: config,
    );

    expect(created, isFalse);
    expect(indexer.versions(), ['v1']);
    expect(indexer.versionData.length, 1);

    File('$minecraftDir/mods/a.jar').writeAsBytesSync([9, 9, 9]);
    final createdChanged = await copyFrom(
      store: store,
      indexer: indexer,
      version: 'v2',
      config: config,
    );

    expect(createdChanged, isTrue);
    expect(indexer.versions(), contains('v2'));
    final v2Files = indexer.listFiles('v2');
    expect(v2Files.keys, ['mods/a.jar']);
    expect(v2Files['mods/a.jar'], isNotEmpty);
  });

  test('copyFrom 同一版本重复执行且无变化时不重复追加版本记录', () async {
    Directory('$minecraftDir/mods').createSync(recursive: true);
    File('$minecraftDir/mods/a.jar').writeAsBytesSync([1]);

    await copyFrom(
      store: store,
      indexer: indexer,
      version: 'v1',
      config: config,
    );
    final created = await copyFrom(
      store: store,
      indexer: indexer,
      version: 'v1',
      config: config,
    );

    expect(created, isFalse);
    expect(indexer.versionData.length, 1);
  });

  test('copyTo 恢复快照，deleteMissing 时清理多余文件', () async {
    Directory('$minecraftDir/mods').createSync(recursive: true);
    File('$minecraftDir/mods/a.jar').writeAsBytesSync([1, 2, 3]);

    await copyFrom(
      store: store,
      indexer: indexer,
      version: 'v1',
      config: config,
    );

    // 修改源目录：删掉 a.jar，新增一个不属于版本的 extra.jar
    File('$minecraftDir/mods/a.jar').deleteSync();
    File('$minecraftDir/mods/extra.jar').writeAsBytesSync([9]);

    await copyTo(
      version: 'v1',
      store: store,
      indexer: indexer,
      config: config,
      deleteMissing: true,
    );

    expect(File('$minecraftDir/mods/a.jar').existsSync(), isTrue);
    expect(File('$minecraftDir/mods/a.jar').readAsBytesSync(), [1, 2, 3]);
    expect(File('$minecraftDir/mods/extra.jar').existsSync(), isFalse);
  });
}
