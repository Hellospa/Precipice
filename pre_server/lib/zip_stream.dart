import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart' show getCrc32;

/// 一个按原始内容直接流进 zip 的 blob 文件。
class ZipStreamEntry {
  const ZipStreamEntry({
    required this.name,
    required this.file,
    this.modified,
  });

  /// zip 内的条目名（用 `/` 分隔）。
  final String name;
  final File file;
  final DateTime? modified;

  int get length => file.lengthSync();
}

/// zip 超出经典（非 ZIP64）格式能表示的范围。
class ZipStreamLimitException implements Exception {
  const ZipStreamLimitException(this.message);

  final String message;

  @override
  String toString() => 'ZipStreamLimitException($message)';
}

const int _maxU16 = 0xffff;
const int _maxU32 = 0xffffffff;
const int _localHeaderFixed = 30;
const int _centralHeaderFixed = 46;
const int _dataDescriptorSize = 16;
const int _eocdSize = 22;

/// 事先算出流式 zip 的总字节数（用于 Content-Length 与下载进度）。
///
/// 使用 stored（不压缩）条目 + data descriptor：blob 大多本身已是压缩过的
/// jar/zip，省掉 CPU 和 1MB 级内存缓冲；CRC/大小由流式写出的 data descriptor
/// 附带，不需要先读完整文件。
int zipStreamLength(Iterable<ZipStreamEntry> entries) {
  var total = _eocdSize;
  var count = 0;
  for (final entry in entries) {
    count++;
    if (count > _maxU16) {
      throw const ZipStreamLimitException(
        'Too many entries for a classic zip.',
      );
    }
    final nameLength = utf8.encode(_normalizeName(entry.name)).length;
    if (nameLength > _maxU16) {
      throw const ZipStreamLimitException('An entry name is too long.');
    }
    final size = entry.length;
    if (size < 0 || size > _maxU32) {
      throw const ZipStreamLimitException(
        'A file is too large for a classic zip (4 GiB limit).',
      );
    }
    total += _localHeaderFixed + nameLength + size + _dataDescriptorSize;
    total += _centralHeaderFixed + nameLength;
    if (total > _maxU32) {
      throw const ZipStreamLimitException(
        'Archive is too large for a classic zip (4 GiB limit).',
      );
    }
  }
  return total;
}

/// 按需生成 stored zip：每读一块 blob 就立刻 yield，中央目录在最后写出。
///
/// 不会把整个压缩包写入临时文件，也不会把压缩包整体留在内存。
Stream<List<int>> streamStoredZip(Iterable<ZipStreamEntry> entries) async* {
  final items = entries.toList(growable: false);
  final expectedLength = zipStreamLength(items);
  final records = <_CentralRecord>[];
  var offset = 0;

  for (final entry in items) {
    final name = _normalizeName(entry.name);
    final nameBytes = utf8.encode(name);
    final stamp = _DosStamp.fromDateTime(entry.modified ?? DateTime.now());
    final localHeader = <int>[
      ..._localHeader(nameBytes.length, stamp),
      ...nameBytes,
    ];
    final localOffset = offset;
    yield localHeader;
    offset += localHeader.length;

    final expectedSize = entry.length;
    var actualSize = 0;
    var crc = 0;
    await for (final chunk in entry.file.openRead()) {
      actualSize += chunk.length;
      if (actualSize > expectedSize) {
        throw StateError('${entry.file.path} grew while being streamed.');
      }
      crc = getCrc32(chunk, crc);
      offset += chunk.length;
      yield chunk;
    }
    if (actualSize != expectedSize) {
      throw StateError('${entry.file.path} shrank while being streamed.');
    }

    final descriptor = _dataDescriptor(crc, actualSize);
    yield descriptor;
    offset += descriptor.length;
    records.add(
      _CentralRecord(
        nameBytes: nameBytes,
        stamp: stamp,
        crc: crc,
        size: actualSize,
        localOffset: localOffset,
      ),
    );
  }

  final centralStart = offset;
  final central = BytesBuilder(copy: false);
  for (final record in records) {
    final header = _centralHeader(record);
    central.add(header);
    offset += header.length;
  }
  final centralBytes = central.takeBytes();
  yield centralBytes;

  final eocd = _endOfCentralDirectory(
    entryCount: records.length,
    centralSize: offset - centralStart,
    centralOffset: centralStart,
  );
  yield eocd;
  offset += eocd.length;

  if (offset != expectedLength) {
    throw StateError(
      'ZIP length calculation drifted: expected $expectedLength, wrote $offset.',
    );
  }
}

String _normalizeName(String name) => name.replaceAll('\\', '/');

class _DosStamp {
  const _DosStamp(this.time, this.date);

  factory _DosStamp.fromDateTime(DateTime value) {
    final year = value.year.clamp(1980, 2107).toInt();
    final time =
        ((value.hour & 0x1f) << 11) |
        ((value.minute & 0x3f) << 5) |
        ((value.second ~/ 2) & 0x1f);
    final date =
        ((year - 1980) << 9) | ((value.month & 0x0f) << 5) | (value.day & 0x1f);
    return _DosStamp(time, date);
  }

  final int time;
  final int date;
}

class _CentralRecord {
  const _CentralRecord({
    required this.nameBytes,
    required this.stamp,
    required this.crc,
    required this.size,
    required this.localOffset,
  });

  final List<int> nameBytes;
  final _DosStamp stamp;
  final int crc;
  final int size;
  final int localOffset;
}

const int _flags = 0x0808; // bit 3: data descriptor；bit 11: UTF-8 文件名
const int _methodStored = 0;
const int _versionNeeded = 20;

List<int> _localHeader(int nameLength, _DosStamp stamp) {
  final data = ByteData(_localHeaderFixed);
  data.setUint32(0, 0x04034b50, Endian.little);
  data.setUint16(4, _versionNeeded, Endian.little);
  data.setUint16(6, _flags, Endian.little);
  data.setUint16(8, _methodStored, Endian.little);
  data.setUint16(10, stamp.time, Endian.little);
  data.setUint16(12, stamp.date, Endian.little);
  data.setUint32(14, 0, Endian.little); // CRC 在 data descriptor 里
  data.setUint32(18, 0, Endian.little);
  data.setUint32(22, 0, Endian.little);
  data.setUint16(26, nameLength, Endian.little);
  data.setUint16(28, 0, Endian.little);
  return data.buffer.asUint8List();
}

List<int> _dataDescriptor(int crc, int size) {
  final data = ByteData(_dataDescriptorSize);
  data.setUint32(0, 0x08074b50, Endian.little);
  data.setUint32(4, crc & _maxU32, Endian.little);
  data.setUint32(8, size, Endian.little);
  data.setUint32(12, size, Endian.little);
  return data.buffer.asUint8List();
}

List<int> _centralHeader(_CentralRecord record) {
  final data = ByteData(_centralHeaderFixed);
  data.setUint32(0, 0x02014b50, Endian.little);
  data.setUint16(4, _versionNeeded, Endian.little); // version made by
  data.setUint16(6, _versionNeeded, Endian.little);
  data.setUint16(8, _flags, Endian.little);
  data.setUint16(10, _methodStored, Endian.little);
  data.setUint16(12, record.stamp.time, Endian.little);
  data.setUint16(14, record.stamp.date, Endian.little);
  data.setUint32(16, record.crc & _maxU32, Endian.little);
  data.setUint32(20, record.size, Endian.little);
  data.setUint32(24, record.size, Endian.little);
  data.setUint16(28, record.nameBytes.length, Endian.little);
  data.setUint16(30, 0, Endian.little); // extra
  data.setUint16(32, 0, Endian.little); // comment
  data.setUint16(34, 0, Endian.little); // disk number start
  data.setUint16(36, 0, Endian.little); // internal attributes
  data.setUint32(38, 0, Endian.little); // external attributes
  data.setUint32(42, record.localOffset, Endian.little);
  return [...data.buffer.asUint8List(), ...record.nameBytes];
}

List<int> _endOfCentralDirectory({
  required int entryCount,
  required int centralSize,
  required int centralOffset,
}) {
  final data = ByteData(_eocdSize);
  data.setUint32(0, 0x06054b50, Endian.little);
  data.setUint16(4, 0, Endian.little); // number of this disk
  data.setUint16(6, 0, Endian.little); // disk with central directory
  data.setUint16(8, entryCount, Endian.little);
  data.setUint16(10, entryCount, Endian.little);
  data.setUint32(12, centralSize, Endian.little);
  data.setUint32(16, centralOffset, Endian.little);
  data.setUint16(20, 0, Endian.little); // comment length
  return data.buffer.asUint8List();
}
