import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';
import 'package:test/test.dart';

Stream<List<int>> _chunks(Uint8List bytes, {int chunkSize = 64 * 1024}) async* {
  for (var offset = 0; offset < bytes.length; offset += chunkSize) {
    yield Uint8List.sublistView(
      bytes,
      offset,
      min(offset + chunkSize, bytes.length),
    );
  }
}

void main() {
  late Directory tempDir;
  late BlobStore store;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('blob_store_test');
    store = BlobStore(tempDir.path);
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('storeStream 流式写大内容，校验哈希/大小并原子入库', () async {
    final bytes = Uint8List.fromList(
      List.generate(512 * 1024, (i) => (i * 31 + 7) & 0xff),
    );
    final hash = sha256.convert(bytes).toString();

    final stored = await store.storeStream(
      _chunks(bytes),
      expectedHash: hash,
      expectedSize: bytes.length,
    );

    expect(stored.hash, hash);
    expect(stored.size, bytes.length);
    expect(stored.existed, isFalse);
    expect(store.getFile(hash)!.readAsBytesSync(), bytes);
    expect(Directory('${tempDir.path}/blob').listSync(), hasLength(1));
    expect(Directory('${tempDir.path}/.blob_tmp').listSync(), isEmpty);
  });

  test('哈希不一致时不留下最终 blob 或临时文件', () async {
    final wrongHash = sha256.convert([9, 9, 9]).toString();
    await expectLater(
      store.storeStream(
        Stream.value([1, 2, 3]),
        expectedHash: wrongHash,
        expectedSize: 3,
      ),
      throwsA(
        isA<BlobVerificationException>()
            .having((e) => e.code, 'code', WireError.hashMismatch)
            .having((e) => e.message, 'message', contains('mismatch')),
      ),
    );
    expect(Directory('${tempDir.path}/blob').listSync(), isEmpty);
    expect(Directory('${tempDir.path}/.blob_tmp').listSync(), isEmpty);
  });

  test('声明大小不一致（偏大或偏小）都会被拒绝', () async {
    final bytes = Uint8List.fromList([1, 2, 3, 4]);
    final hash = sha256.convert(bytes).toString();

    for (final declared in [bytes.length - 1, bytes.length + 1]) {
      await expectLater(
        store.storeStream(
          _chunks(bytes),
          expectedHash: hash,
          expectedSize: declared,
        ),
        throwsA(
          isA<BlobVerificationException>().having(
            (e) => e.code,
            'code',
            WireError.sizeMismatch,
          ),
        ),
      );
    }
    expect(Directory('${tempDir.path}/blob').listSync(), isEmpty);
    expect(Directory('${tempDir.path}/.blob_tmp').listSync(), isEmpty);
  });

  test('相同内容只保留一份；历史坏文件会被新写入修复', () async {
    final bytes = Uint8List.fromList(List.generate(1024, (i) => i & 0xff));
    final hash = sha256.convert(bytes).toString();
    final first = await store.storeStream(
      _chunks(bytes),
      expectedHash: hash,
      expectedSize: bytes.length,
    );
    final second = await store.storeStream(
      _chunks(bytes),
      expectedHash: hash,
      expectedSize: bytes.length,
    );
    expect(first.existed, isFalse);
    expect(second.existed, isTrue);
    expect(Directory('${tempDir.path}/blob').listSync(), hasLength(1));

    // 模拟旧版本非原子写入留下的半截 blob：同大小校验失败时替换。
    final file = store.getFile(hash)!;
    file.writeAsBytesSync([1, 2]);
    final repaired = await store.storeStream(
      _chunks(bytes),
      expectedHash: hash,
      expectedSize: bytes.length,
    );
    expect(repaired.existed, isTrue);
    expect(file.readAsBytesSync(), bytes);
  });

  test('storeLocalFile 用流读取本地文件并返回内容哈希', () async {
    final source = File('${tempDir.path}/source.bin')
      ..writeAsBytesSync(List.generate(70000, (i) => (i * 17) & 0xff));
    final hash = await store.storeLocalFile(source);

    expect(hash, sha256.convert(source.readAsBytesSync()).toString());
    expect(store.getFile(hash)!.readAsBytesSync(), source.readAsBytesSync());
  });
}
