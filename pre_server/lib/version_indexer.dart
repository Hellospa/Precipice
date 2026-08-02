import 'dart:io';
import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

// TODO: BlobDatabase 会通过复制上一个版本的 blob 的数据库并审查来创建本版本的数据库
// 每一个blob都储存着文件的访问时path和实际path

class BlobDatabase {
  BlobDatabase(this.floderPath);

  final String floderPath;
  late Database _database;
  int _currentBlobId = 0;
  bool _opened = false;

  void open() {
    if (!_opened) {
      _database = sqlite3.open('$floderPath/blob/blob.db');
      _opened = true;
      _currentBlobId =
          _database
                  .select(
                    'SELECT blob_id FROM blobs ORDER BY blob_id DESC LIMIT 1',
                  )
                  .first['blob_id']
              as int? ??
          0;
    }
  }

  void init() {
    open();

    _database.execute('''
      CREATE TABLE IF NOT EXISTS blobs (
        target TEXT KEY,
        version TEXT KEY,
        blob_id INTEGER PRIMARY KEY AUTOINCREMENT,
      )
    ''');
  }

  void storeFile(String target, String version, Uint8List source) {
    open();
    _currentBlobId++;
    _database.execute(
      'INSERT INTO blobs (target, version, blob_id) VALUES (?, ?, ?)',
      [
        target,
        version,
        _currentBlobId,
      ],
    );
    File('$floderPath/blob/$_currentBlobId.blob').writeAsBytes(source);
  }

  File? getFile(String target, String version) {
    open();
    final blobId =
        _database.select(
              'SELECT blob_id FROM blobs WHERE target = ? AND version = ?',
              [target, version],
            ).first['blob_id']
            as int?;
    if (blobId != null) {
      final blob = File('$floderPath/blob/$blobId.blob');
      return blob;
    }
    return null;
  }

  void close() {
    if (_opened) {
      _database.close();
      _opened = false;
    }
  }
}

class IndexerDatabase {
  IndexerDatabase(this.floderPath);

  final String floderPath;
  late Database _database;
  bool _opened = false;

  void open() {
    if (!_opened) {
      _database = sqlite3.open('$floderPath/indexer/indexer.db');
      _opened = true;
    }
  }

  void init() {
    open();
    _database.execute('''
     CREATE TABLE IF NOT EXISTS files (
        path TEXT KEY,
    ''');

  }
}