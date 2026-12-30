import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import 'dart:convert';

import '../shared/shared_collection.dart';
import '../shared/sync_document.dart';
import 'android_shared_bridge.dart';
import 'sagittarix_store.dart';

/// Desktop: one file per user, shared by every Sagittarix app.
/// Mobile: each app is sandboxed by the OS, so the file sits in the app's own
/// support folder (same schema; data meets through sync, not the file).
Future<File> sagittarixDatabaseFile() async {
  final sep = Platform.pathSeparator;
  String dir;
  if (Platform.isWindows) {
    final appData =
        Platform.environment['APPDATA'] ??
        (await getApplicationSupportDirectory()).parent.path;
    dir = '$appData$sep$sagittarixFolder';
  } else if (Platform.isMacOS) {
    final home = Platform.environment['HOME'] ?? '';
    dir = '$home/Library/Application Support/$sagittarixFolder';
  } else if (Platform.isLinux) {
    final xdg = Platform.environment['XDG_DATA_HOME'];
    final home = Platform.environment['HOME'] ?? '';
    dir = '${xdg ?? '$home/.local/share'}/$sagittarixFolder';
  } else {
    dir =
        '${(await getApplicationSupportDirectory()).path}$sep$sagittarixFolder';
  }
  await Directory(dir).create(recursive: true);
  return File('$dir$sep$sagittarixDbFile');
}

Database? _shared;

Database _openDatabase(String path) {
  final db = sqlite3.open(path);
  // Several apps may have the file open at once.
  db.execute('PRAGMA busy_timeout = 5000;');
  db.execute('PRAGMA journal_mode = WAL;');
  db.execute('PRAGMA synchronous = NORMAL;');
  db.execute('''
    CREATE TABLE IF NOT EXISTS sagittarix_meta (
      key TEXT PRIMARY KEY,
      value TEXT NOT NULL
    );
  ''');
  db.execute('''
    CREATE TABLE IF NOT EXISTS sagittarix_components (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      version INTEGER NOT NULL,
      first_seen TEXT NOT NULL,
      last_opened TEXT NOT NULL
    );
  ''');
  // v2: collections shared between apps (see shared_collection.dart).
  db.execute('''
    CREATE TABLE IF NOT EXISTS sagittarix_shared_collections (
      owner TEXT NOT NULL,
      id TEXT NOT NULL,
      data TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      PRIMARY KEY (owner, id)
    );
  ''');
  // v3: documents other apps send through the sync (see sync_document.dart).
  db.execute('''
    CREATE TABLE IF NOT EXISTS sagittarix_sync_documents (
      owner TEXT NOT NULL,
      slot TEXT NOT NULL,
      data TEXT NOT NULL,
      modified_at TEXT NOT NULL,
      PRIMARY KEY (owner, slot)
    );
  ''');
  db.execute(
    "INSERT INTO sagittarix_meta (key, value) "
    "VALUES ('schema_version', '$sagittarixSchemaVersion') "
    "ON CONFLICT(key) DO UPDATE SET value = excluded.value "
    "WHERE CAST(value AS INTEGER) < CAST(excluded.value AS INTEGER);",
  );
  return db;
}

String? _overridePath;

/// Tests: use a database at [path] instead of the user's real one.
void debugUseDatabaseAt(String path) {
  _shared?.close();
  _shared = null;
  _overridePath = path;
}

Future<Database> _database() async => _shared ??= _openDatabase(
  _overridePath ?? (await sagittarixDatabaseFile()).path,
);

Future<String?> readDocument(String id, String key) async {
  final db = await _database();
  final table = '${id}_kv'; // id is validated by the caller
  final exists = db.select(
    "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?",
    [table],
  );
  if (exists.isEmpty) return null;
  final rows = db.select('SELECT value FROM $table WHERE key = ?', [key]);
  return rows.isEmpty ? null : rows.first['value'] as String;
}

Future<int?> componentVersion(String id) async {
  final rows = (await _database()).select(
    'SELECT version FROM sagittarix_components WHERE id = ?',
    [id],
  );
  return rows.isEmpty ? null : rows.first['version'] as int;
}

Future<int> dataVersion() async =>
    (await _database()).select('PRAGMA data_version').first.values.first
        as int;

Future<void> publishShared(SharedCollection c) async {
  final db = await _database();
  final json = jsonEncode(c.toJson());
  db.execute(
    'INSERT INTO sagittarix_shared_collections (owner, id, data, updated_at) '
    'VALUES (?, ?, ?, ?) ON CONFLICT(owner, id) DO UPDATE SET '
    'data = excluded.data, updated_at = excluded.updated_at;',
    [c.owner, c.id, json, c.updatedAt.toUtc().toIso8601String()],
  );
  if (AndroidSharedBridge.active) {
    await AndroidSharedBridge.publish(c.owner, c.id, json);
  }
}

Future<void> unpublishShared(String owner, String id) async {
  final db = await _database();
  db.execute(
    'DELETE FROM sagittarix_shared_collections WHERE owner = ? AND id = ?;',
    [owner, id],
  );
  if (AndroidSharedBridge.active) {
    await AndroidSharedBridge.unpublish(owner, id);
  }
}

Future<List<SharedCollection>> listShared({String? owner}) async {
  final db = await _database();
  final rows = owner == null
      ? db.select('SELECT data FROM sagittarix_shared_collections;')
      : db.select(
          'SELECT data FROM sagittarix_shared_collections WHERE owner = ?;',
          [owner],
        );
  final local = [for (final row in rows) ?_decode(row['data'] as String)];
  if (!AndroidSharedBridge.active) return local;
  // Android: the other apps' collections come through their providers.
  List<String> others;
  try {
    others = await AndroidSharedBridge.readOthers();
  } catch (_) {
    return local;
  }
  final seen = {for (final c in local) c.ref};
  return [
    ...local,
    for (final data in others)
      if (_decode(data) case final c?)
        if ((owner == null || c.owner == owner) && seen.add(c.ref)) c,
  ];
}

Future<void> writeSyncSlot(String slot, SyncDocument doc) async {
  final db = await _database();
  final json = doc.encode();
  db.execute(
    'INSERT INTO sagittarix_sync_documents (owner, slot, data, modified_at) '
    'VALUES (?, ?, ?, ?) ON CONFLICT(owner, slot) DO UPDATE SET '
    'data = excluded.data, modified_at = excluded.modified_at;',
    [doc.owner, slot, json, doc.modifiedAt.toUtc().toIso8601String()],
  );
  if (slot == syncCurrentSlot && AndroidSharedBridge.active) {
    await AndroidSharedBridge.publishDocument(doc.owner, json);
  }
}

Future<SyncDocument?> readSyncSlot(String owner, String slot) async {
  final db = await _database();
  final rows = db.select(
    'SELECT data FROM sagittarix_sync_documents '
    'WHERE owner = ? AND slot = ?;',
    [owner, slot],
  );
  SyncDocument? best = rows.isEmpty
      ? null
      : SyncDocument.decode(rows.first['data'] as String);
  if (slot != syncCurrentSlot) return best;
  for (final other in await _otherDocuments()) {
    if (other.owner != owner) continue;
    if (best == null || other.modifiedAt.isAfter(best.modifiedAt)) best = other;
  }
  return best;
}

Future<List<SyncDocument>> _otherDocuments() async {
  if (!AndroidSharedBridge.active) return const [];
  try {
    return [
      for (final text in await AndroidSharedBridge.readOtherDocuments())
        ?SyncDocument.decode(text),
    ];
  } catch (_) {
    return const [];
  }
}

Future<Set<String>> syncOwners() async {
  final db = await _database();
  return {
    for (final row in db.select(
      'SELECT owner FROM sagittarix_sync_documents WHERE slot = ?;',
      [syncCurrentSlot],
    ))
      row['owner'] as String,
    for (final doc in await _otherDocuments()) doc.owner,
  };
}

/// Cheap change marker of the current document.
Future<String?> syncStamp(String owner) async {
  if (AndroidSharedBridge.active) {
    return (await readSyncSlot(
      owner,
      syncCurrentSlot,
    ))?.modifiedAt.toUtc().toIso8601String();
  }
  final db = await _database();
  final rows = db.select(
    'SELECT modified_at FROM sagittarix_sync_documents '
    'WHERE owner = ? AND slot = ?;',
    [owner, syncCurrentSlot],
  );
  return rows.isEmpty ? null : rows.first['modified_at'] as String;
}

SharedCollection? _decode(String data) {
  try {
    return SharedCollection.fromJson(jsonDecode(data) as Map<String, dynamic>);
  } catch (_) {
    return null; // a broken snapshot must not break the reader
  }
}

Future<SagittarixComponent> open(
  String id, {
  required String name,
  required int version,
  Future<Map<String, String>> Function()? legacy,
}) async {
  final db = await _database();
  final location = _overridePath ?? (await sagittarixDatabaseFile()).path;
  final now = DateTime.now().toUtc().toIso8601String();
  db.execute(
    'INSERT INTO sagittarix_components (id, name, version, first_seen, '
    'last_opened) VALUES (?, ?, ?, ?, ?) '
    'ON CONFLICT(id) DO UPDATE SET name = excluded.name, '
    'version = excluded.version, last_opened = excluded.last_opened;',
    [id, name, version, now, now],
  );
  final table = '${id}_kv';
  db.execute('''
    CREATE TABLE IF NOT EXISTS $table (
      key TEXT PRIMARY KEY,
      value TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );
  ''');
  final cache = <String, String>{
    for (final row in db.select('SELECT key, value FROM $table'))
      row['key'] as String: row['value'] as String,
  };
  final component = _NativeComponent(id, location, db, table, cache);
  if (cache.isEmpty && legacy != null) {
    final imported = await legacy();
    if (imported.isNotEmpty) {
      db.execute('BEGIN IMMEDIATE;');
      try {
        for (final entry in imported.entries) {
          component._write(entry.key, entry.value);
        }
        db.execute('COMMIT;');
      } catch (_) {
        db.execute('ROLLBACK;');
        rethrow;
      }
    }
  }
  return component;
}

class _NativeComponent implements SagittarixComponent {
  _NativeComponent(this.id, this.location, this._db, this._table, this._cache);

  @override
  final String id;
  @override
  final String location;
  final Database _db;
  final String _table;
  final Map<String, String> _cache;

  void _write(String key, String value) {
    _db.execute(
      'INSERT INTO $_table (key, value, updated_at) VALUES (?, ?, ?) '
      'ON CONFLICT(key) DO UPDATE SET value = excluded.value, '
      'updated_at = excluded.updated_at;',
      [key, value, DateTime.now().toUtc().toIso8601String()],
    );
    _cache[key] = value;
  }

  @override
  String? getString(String key) => _cache[key];

  @override
  Future<bool> setString(String key, String value) async {
    try {
      _write(key, value);
      return true;
    } on SqliteException {
      return false;
    }
  }

  @override
  Future<bool> remove(String key) async {
    try {
      _db.execute('DELETE FROM $_table WHERE key = ?', [key]);
      _cache.remove(key);
      return true;
    } on SqliteException {
      return false;
    }
  }

  @override
  Iterable<String> get keys => _cache.keys;
}
