import 'dart:convert';
import 'dart:typed_data';

import 'package:pre_server/text_file.dart';
import 'package:test/test.dart';

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

void main() {
  test('纯文本按 UTF-8 解码', () {
    final probe = probeTextFile(_bytes('hello\n世界'));

    expect(probe.text, 'hello\n世界');
    expect(probe.isBinary, isFalse);
    expect(probe.tooLarge, isFalse);
  });

  test('含 NUL 的内容视为二进制', () {
    final probe = probeTextFile(
      Uint8List.fromList([0x61, 0x00, 0x62]),
    );

    expect(probe.text, isNull);
    expect(probe.isBinary, isTrue);
    expect(probe.tooLarge, isFalse);
  });

  test('不是合法 UTF-8 的内容视为二进制', () {
    final probe = probeTextFile(Uint8List.fromList([0xC3, 0x28]));

    expect(probe.text, isNull);
    expect(probe.isBinary, isTrue);
  });

  test('超过大小上限时不解码内容', () {
    final probe = probeTextFile(
      Uint8List(maxEditableFileBytes + 1)
        ..fillRange(0, maxEditableFileBytes + 1, 0x61),
    );

    expect(probe.text, isNull);
    expect(probe.isBinary, isFalse);
    expect(probe.tooLarge, isTrue);
  });

  test('恰好等于大小上限仍可编辑', () {
    final probe = probeTextFile(
      Uint8List(maxEditableFileBytes)..fillRange(0, maxEditableFileBytes, 0x61),
    );

    expect(probe.text, hasLength(maxEditableFileBytes));
    expect(probe.tooLarge, isFalse);
    expect(probe.isBinary, isFalse);
  });
}
