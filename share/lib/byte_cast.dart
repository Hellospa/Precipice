import 'dart:convert';
import 'dart:typed_data';

List<int> encodeVarint(int value) {
  final result = <int>[];
  do {
    int byte = value & 0x7F;
    value >>= 7;
    if (value > 0) byte |= 0x80;
    result.add(byte);
  } while (value > 0);
  return result;
}

(int, int) decodeVarint(Uint8List bytes, int offset) {
  int value = 0;
  int shift = 0;
  while (true) {
    final byte = bytes[offset++];
    value |= (byte & 0x7F) << shift;
    if ((byte & 0x80) == 0) break;
    shift += 7;
  }
  return (value, offset);
}

// communications

Uint8List encodeFileList(List<(String, bool)> data) {
  final result = <int>[];
  for (final (name, isDir) in data) {
    final encoded = Uint8List.fromList(
      List<int>.from(utf8.encode(name)) + [isDir ? 1 : 0],
    );
    result.addAll(encodeVarint(encoded.length));
    result.addAll(encoded);
  }
  return Uint8List.fromList(result);
}

List<(String, bool)> decodeFileList(Uint8List bytes, int offset) {
  final result = <(String, bool)>[];
  while (offset < bytes.length) {
    final (len, newOffset) = decodeVarint(bytes, offset);
    offset = newOffset;

    final encoded = bytes.sublist(offset, offset + len);
    offset += len;

    final isDir = encoded.last == 1;

    final nameCodeUnits = encoded.sublist(0, encoded.length - 1);
    final name = utf8.decode(nameCodeUnits);

    result.add((name, isDir));
  }
  return result;
}