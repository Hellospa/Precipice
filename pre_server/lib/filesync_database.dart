import 'package:share/sync_manager.dart';
import 'package:sqlite3/sqlite3.dart';

class FileSyncDatabase {
  FileSyncDatabase(this._databasePath);

  final String _databasePath;
  late Database _database;
  bool _isOpen = false;

  void init(SyncMode defalutSyncMode) {
    open();
    _database
      ..execute('''
      CREATE TABLE IF NOT EXISTS sync_modes (
        path TEXT PRIMARY KEY,
        sync_mode TEXT NOT NULL DEFAULT 'must'
      )
    ''')
      ..execute(
        '''
      INSERT OR REPLACE INTO sync_modes (path, sync_mode) VALUES (?, ?)
    ''',
        ['defalutSyncMode', defalutSyncMode.toString()],
      );
    commits();
  }

  void open() {
    if (!_isOpen) {
      _database = sqlite3.open(_databasePath);
      _isOpen = true;
    }
  }

  void close() {
    if (_isOpen) {
      _database.close();
      _isOpen = false;
    }
  }

  void commits() {
    _database.commits.listen((_) {
      print('Database committed');
    });
  }

  void setSyncMode(String path, SyncMode syncMode) {
    _database.execute(
      '''
      INSERT INTO sync_modes (path, sync_mode) VALUES (?, ?)
      ON CONFLICT(path) DO UPDATE SET sync_mode = excluded.sync_mode
    ''',
      [syncMode.toString(), path],
    );
  }

  void setDefaultSyncMode(SyncMode defaultSyncMode) {
    setSyncMode('defalutSyncMode', defaultSyncMode);
  }

  SyncMode getSyncMode(String path) {
    final result = _database.select(
      'SELECT sync_mode FROM sync_modes WHERE path = ?',
      [path],
    );
    
    if (result.isNotEmpty) {
      final modeStr = result.first['sync_mode'] as String;
      return SyncMode.values.firstWhere(
        (mode) => mode.toString() == modeStr,
        orElse: () => SyncMode.ignore,
      );
    }

    return getSyncMode('defalutSyncMode');
  }
}
