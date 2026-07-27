import 'dart:typed_data';
import 'dart:convert';

class Pair<T, U> {
  Pair(this.first, this.second);
  final T first;
  final U second;

  get other => Pair(second, first);
}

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

Pair<int, int> decodeVarint(Uint8List bytes, int offset) {
  int value = 0;
  int shift = 0;
  while (true) {
    final byte = bytes[offset++];
    value |= (byte & 0x7F) << shift;
    if ((byte & 0x80) == 0) break;
    shift += 7;
  }
  return Pair(value, offset);
}

// communications

// const int SPICER = 0x0a;

// Uint8List encodeFileList(List<(String, bool)> files) {
//   List<int> result = <int>[];
//   for (var (file, isDir) in files) {
//     result.add(SPICER);
//     result.addAll(utf8.encode(file));
//     result.add(SPICER);
//     result.add(isDir ? 1 : 0);
//   }
//   return Uint8List.fromList(result);
// }

// List<(String, bool)> decodeFileList(Uint8List bytes, int offset) {
//   List<(String, bool)> files = <(String, bool)>[];
//   while (offset < bytes.length) {
    
//   }
//   return files;
// }