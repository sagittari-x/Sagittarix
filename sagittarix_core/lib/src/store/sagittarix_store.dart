/// Sagittarix shared storage — one database for every app of the ecosystem.
///
/// Each app ("component", e.g. `puppy`) gets its own tables inside the shared
/// database, prefixed with its id. See README.md → "Sagittarix ecosystem".
///
/// Part of the `sagittarix_core` package; it has no dependency on any app.
library;

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../shared/shared_collection.dart';
import '../shared/shared_profile_card.dart';
import '../shared/sync_document.dart';
import 'sagittarix_store_web.dart'
    if (dart.library.io) 'sagittarix_store_native.dart'
    as impl;

/// Database file name (native platforms).
const sagittarixDbFile = 'sagittarix.db';

/// Folder that holds the database on desktop.
const sagittarixFolder = 'Sagittarix';

/// Schema version of the shared tables (`sagittarix_*`), not of components.
/// 2: `sagittarix_shared_collections`. 3: `sagittarix_sync_documents`.
const sagittarixSchemaVersion = 3;

/// Slot of the newest version of an app's sync document.
const syncCurrentSlot = 'current';

/// Key/value documents of one component, cached in memory so reads are
/// synchronous; writes go straight to the database.
abstract class SagittarixComponent {
  /// Component id: lowercase letters, digits and `_` (e.g. `puppy`).
  String get id;

  /// Where the data lives (a file path, or a description on the web).
  String get location;

  String? getString(String key);

  /// Returns false when the write did not succeed.
  Future<bool> setString(String key, String value);

  Future<bool> remove(String key);

  /// All keys this component has stored.
  Iterable<String> get keys;
}

/// Opens (creating when needed) the shared database and registers [id].
///
/// [legacy] is called once, when the component has no data yet: return the
/// documents to import (e.g. from SharedPreferences) or an empty map.
Future<SagittarixComponent> openSagittarixComponent(
  String id, {
  required String name,
  required int version,
  Future<Map<String, String>> Function()? legacy,
}) {
  if (!RegExp(r'^[a-z][a-z0-9_]{1,31}$').hasMatch(id)) {
    throw ArgumentError.value(id, 'id', 'Use lowercase letters, digits, _');
  }
  return impl.open(id, name: name, version: version, legacy: legacy);
}

/// Reads [key] of another component without opening (and so registering) it.
/// Returns null when the component or the key does not exist, and on the web.
Future<String?> readSagittarixDocument(String componentId, String key) {
  if (!RegExp(r'^[a-z][a-z0-9_]{1,31}$').hasMatch(componentId)) {
    throw ArgumentError.value(componentId, 'componentId');
  }
  return impl.readDocument(componentId, key);
}

/// The version [componentId] was last opened with, or null when it never was.
/// Read it before [openSagittarixComponent] to see what an update starts from.
Future<int?> sagittarixComponentVersion(String componentId) =>
    impl.componentVersion(componentId);

/// Changes whenever another process commits to the shared database; a cheap
/// way to know when to re-read. Always 0 on the web.
Future<int> sagittarixDataVersion() => impl.dataVersion();

/// Tests: point every Sagittarix call at a throwaway database file.
@visibleForTesting
void debugUseSagittarixDatabaseAt(String path) => impl.debugUseDatabaseAt(path);

/// Collections apps share with each other (see [SharedCollection]).
///
/// On desktop every app reads the same database. On Android each app has its
/// own, and collections travel through a ContentProvider that answers only
/// apps signed with the same key. Either way a published collection is visible
/// to the other apps at once.
abstract final class SharedCollections {
  /// Publishes (or replaces) the full snapshot of [c].
  static Future<void> publish(SharedCollection c) => impl.publishShared(c);

  /// Stops sharing; readers no longer see it.
  static Future<void> unpublish(String owner, String id) =>
      impl.unpublishShared(owner, id);

  /// Everything shared right now, from every app (or only [owner]'s).
  static Future<List<SharedCollection>> list({String? owner}) async => [
    for (final c in await impl.listShared(owner: owner))
      if (c.id != sharedProfileCardId) c,
  ];

  /// The collection behind a `sagittarix://owner/id` reference, or null when
  /// it is no longer shared.
  static Future<SharedCollection?> byRef(String ref) async {
    final parsed = parseSharedCollectionRef(ref);
    if (parsed == null) return null;
    final (owner, id) = parsed;
    for (final c in await list(owner: owner)) {
      if (c.id == id) return c;
    }
    return null;
  }
}

/// Profile cards apps offer each other (see [SharedProfileCard]).
abstract final class SharedProfiles {
  static Future<void> publish(SharedProfileCard card) =>
      impl.publishShared(card.toCollection());

  static Future<void> unpublish(String owner) =>
      impl.unpublishShared(owner, sharedProfileCardId);

  /// The card [owner] currently shares, or null.
  static Future<SharedProfileCard?> read(String owner) async {
    for (final c in await impl.listShared(owner: owner)) {
      if (SharedProfileCard.fromCollection(c) case final card?) return card;
    }
    return null;
  }
}

/// Documents waiting for, or received from, the Sagittarix sync.
abstract final class SyncDocuments {
  /// The newest version on this device, from any app that holds one.
  static Future<SyncDocument?> read(String owner) =>
      impl.readSyncSlot(owner, syncCurrentSlot);

  static Future<void> write(SyncDocument doc) =>
      impl.writeSyncSlot(syncCurrentSlot, doc);

  /// A remembered version, e.g. the state last agreed with a device.
  static Future<SyncDocument?> readBase(String owner, String key) =>
      impl.readSyncSlot(owner, 'base:$key');

  static Future<void> writeBase(String key, SyncDocument doc) =>
      impl.writeSyncSlot('base:$key', doc);

  static Future<Set<String>> owners() => impl.syncOwners();

  /// Changes whenever the current document changes.
  static Future<String?> stamp(String owner) => impl.syncStamp(owner);
}

enum CompanionSyncMode { merge, takeRemote, sendLocal }

/// What one sync run does with the other apps' documents. The device running
/// the connection (the client) plans and merges; the hub only serves and
/// stores, rejecting a push if its copy changed in the meantime.
class CompanionSyncPlan {
  CompanionSyncPlan._(this._remoteKey, this._items, this.stamps);

  final String _remoteKey;
  final List<_CompanionItem> _items;

  /// Versions of the hub's documents this plan was made from.
  final Map<String, String> stamps;

  /// Merged documents the hub has to store.
  Map<String, Object?> get toPush => {
    for (final i in _items)
      if (!i.merged.sameContent(i.remote)) i.merged.owner: i.merged.toJson(),
  };

  bool get needsPush => toPush.isNotEmpty;

  /// Saves the outcome on this device once the hub has accepted it.
  Future<void> commit() async {
    for (final i in _items) {
      if (!i.merged.sameContent(i.local)) await SyncDocuments.write(i.merged);
      await SyncDocuments.writeBase(_remoteKey, i.merged);
    }
  }
}

class _CompanionItem {
  _CompanionItem(this.local, this.remote, this.merged);

  final SyncDocument? local;
  final SyncDocument? remote;
  final SyncDocument merged;
}

abstract final class CompanionSync {
  /// The hub's answer to a pull.
  static Future<Map<String, Object?>> hubPayload() async {
    final docs = <String, Object?>{};
    final stamps = <String, String>{};
    for (final owner in await SyncDocuments.owners()) {
      final doc = await SyncDocuments.read(owner);
      if (doc == null) continue;
      docs[owner] = doc.toJson();
      stamps[owner] = doc.modifiedAt.toUtc().toIso8601String();
    }
    return {'docs': docs, 'stamps': stamps};
  }

  /// True when no document in [docs] changed since the client read it.
  static Future<bool> hubCanAccept(Map docs, Map stamps) async {
    for (final owner in docs.keys) {
      final current = await SyncDocuments.read('$owner');
      final seen = stamps['$owner'];
      final now = current?.modifiedAt.toUtc().toIso8601String();
      if (now != seen) return false;
    }
    return true;
  }

  /// Stores what the client pushed.
  static Future<void> hubStore(Map docs) async {
    for (final value in docs.values) {
      final doc = SyncDocument.fromJson(value);
      if (doc != null) await SyncDocuments.write(doc.at(DateTime.now()));
    }
  }

  static Future<CompanionSyncPlan> plan({
    required String remoteKey,
    required Map payload,
    CompanionSyncMode mode = CompanionSyncMode.merge,
  }) async {
    final docs = payload['docs'] is Map ? payload['docs'] as Map : const {};
    final stamps = payload['stamps'] is Map
        ? payload['stamps'] as Map
        : const {};
    final items = <_CompanionItem>[];
    final owners = {
      ...await SyncDocuments.owners(),
      ...docs.keys.map((k) => '$k'),
    };
    final now = DateTime.now();
    for (final owner in owners) {
      final remote = SyncDocument.fromJson(docs[owner]);
      final local = await SyncDocuments.read(owner);
      final SyncDocument merged;
      if (remote == null) {
        if (local == null) continue;
        merged = local;
      } else if (local == null || mode == CompanionSyncMode.takeRemote) {
        merged = remote;
      } else if (mode == CompanionSyncMode.sendLocal) {
        merged = local;
      } else {
        merged = mergeSyncDocuments(
          base: await SyncDocuments.readBase(owner, remoteKey),
          local: local,
          remote: remote,
          now: now,
        );
      }
      items.add(_CompanionItem(local, remote, merged));
    }
    return CompanionSyncPlan._(remoteKey, items, {
      for (final e in stamps.entries) '${e.key}': '${e.value}',
    });
  }
}
