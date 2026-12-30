import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../shared/shared_collection.dart';
import '../shared/sync_document.dart';

import 'sagittarix_store.dart';

/// Web: browsers give each site (origin) its own storage, so apps share data
/// only when they are served from the same origin. Keys are namespaced
/// `sagittarix.<component>.<key>` in localStorage so they never collide.
Future<SagittarixComponent> open(
  String id, {
  required String name,
  required int version,
  Future<Map<String, String>> Function()? legacy,
}) async {
  final prefs = await SharedPreferences.getInstance();
  final prefix = 'sagittarix.$id.';
  await prefs.setString(
    'sagittarix.components.$id',
    '{"name":"$name","version":$version,'
        '"last_opened":"${DateTime.now().toUtc().toIso8601String()}"}',
  );
  final component = _WebComponent(id, prefix, prefs);
  if (component.keys.isEmpty && legacy != null) {
    for (final entry in (await legacy()).entries) {
      await component.setString(entry.key, entry.value);
    }
  }
  return component;
}

class _WebComponent implements SagittarixComponent {
  _WebComponent(this.id, this._prefix, this._prefs);

  @override
  final String id;
  final String _prefix;
  final SharedPreferences _prefs;

  @override
  String get location => 'browser localStorage ($_prefix*)';

  @override
  String? getString(String key) => _prefs.getString('$_prefix$key');

  @override
  Future<bool> setString(String key, String value) =>
      _prefs.setString('$_prefix$key', value);

  @override
  Future<bool> remove(String key) => _prefs.remove('$_prefix$key');

  @override
  Iterable<String> get keys => [
    for (final key in _prefs.getKeys())
      if (key.startsWith(_prefix)) key.substring(_prefix.length),
  ];
}

// Shared collections: `sagittarix.shared.<owner>.<id>` in localStorage.

const _sharedPrefix = 'sagittarix.shared.';

Future<void> publishShared(SharedCollection c) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(
    '$_sharedPrefix${c.owner}.${c.id}',
    jsonEncode(c.toJson()),
  );
}

Future<void> unpublishShared(String owner, String id) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.remove('$_sharedPrefix$owner.$id');
}

Future<List<SharedCollection>> listShared({String? owner}) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final prefix = owner == null ? _sharedPrefix : '$_sharedPrefix$owner.';
  final out = <SharedCollection>[];
  for (final key in prefs.getKeys()) {
    if (!key.startsWith(prefix)) continue;
    try {
      final c = SharedCollection.fromJson(
        jsonDecode(prefs.getString(key)!) as Map<String, dynamic>,
      );
      if (c != null) out.add(c);
    } catch (_) {
      // skip broken snapshots
    }
  }
  return out;
}

/// Tests only (native); the web has no database file.
void debugUseDatabaseAt(String path) {}

Future<String?> readDocument(String id, String key) async => null;

Future<int?> componentVersion(String id) async => null;

Future<int> dataVersion() async => 0;

// Sync documents: `sagittarix.sync.<slot>.<owner>` in localStorage.

String _syncKey(String owner, String slot) => 'sagittarix.sync.$slot.$owner';

Future<void> writeSyncSlot(String slot, SyncDocument doc) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_syncKey(doc.owner, slot), doc.encode());
}

Future<SyncDocument?> readSyncSlot(String owner, String slot) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final text = prefs.getString(_syncKey(owner, slot));
  return text == null ? null : SyncDocument.decode(text);
}

Future<Set<String>> syncOwners() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final prefix = 'sagittarix.sync.$syncCurrentSlot.';
  return {
    for (final key in prefs.getKeys())
      if (key.startsWith(prefix)) key.substring(prefix.length),
  };
}

Future<String?> syncStamp(String owner) async => (await readSyncSlot(
  owner,
  syncCurrentSlot,
))?.modifiedAt.toUtc().toIso8601String();
