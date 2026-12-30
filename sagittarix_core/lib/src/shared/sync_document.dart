/// Data an app hands to the Sagittarix sync.
///
/// sagitt.puppy owns the one connection between devices. Any other app
/// describes what should travel as a [SyncDocument]: named collections of
/// records. The sync merges documents record by record without knowing what
/// the records mean, so an app can be updated on a phone when only
/// sagitt.puppy was synced.
library;

import 'dart:convert';

const syncDocumentVersion = 1;

/// Deep equality of JSON-like values (map key order does not matter).
bool sameJson(Object? a, Object? b) {
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (!b.containsKey(e.key) || !sameJson(e.value, b[e.key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!sameJson(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

class SyncDocument {
  const SyncDocument({
    required this.owner,
    required this.collections,
    required this.modifiedAt,
  });

  /// Component id of the app the data belongs to (e.g. `browser`).
  final String owner;

  /// Collection name → record id → JSON record.
  final Map<String, Map<String, Object?>> collections;
  final DateTime modifiedAt;

  bool sameContent(SyncDocument? other) =>
      other != null && _sameCollections(collections, other.collections);

  SyncDocument at(DateTime time) =>
      SyncDocument(owner: owner, collections: collections, modifiedAt: time);

  Map<String, dynamic> toJson() => {
    'version': syncDocumentVersion,
    'owner': owner,
    'modifiedAt': modifiedAt.toUtc().toIso8601String(),
    'collections': collections,
  };

  String encode() => jsonEncode(toJson());

  /// Null for damaged documents or ones from a newer, unknown format.
  static SyncDocument? fromJson(Object? value) {
    if (value is! Map) return null;
    final version = value['version'];
    if (version is! num || version > syncDocumentVersion) return null;
    final owner = value['owner'];
    final raw = value['collections'];
    if (owner is! String || raw is! Map) return null;
    return SyncDocument(
      owner: owner,
      modifiedAt:
          DateTime.tryParse('${value['modifiedAt']}') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      collections: {
        for (final c in raw.entries)
          if (c.value is Map)
            '${c.key}': {
              for (final r in (c.value as Map).entries) '${r.key}': r.value,
            },
      },
    );
  }

  static SyncDocument? decode(String text) {
    try {
      return fromJson(jsonDecode(text));
    } catch (_) {
      return null;
    }
  }
}

bool _sameCollections(
  Map<String, Map<String, Object?>> a,
  Map<String, Map<String, Object?>> b,
) {
  for (final name in {...a.keys, ...b.keys}) {
    if (!sameJson(a[name] ?? const {}, b[name] ?? const {})) return false;
  }
  return true;
}

/// Three-way merge, record by record.
///
/// A change made on one side wins over an unchanged record, deletions
/// included. When both sides changed a record, the newer document wins. With
/// no [base] (first sync) nothing counts as deleted: records are combined.
SyncDocument mergeSyncDocuments({
  required SyncDocument? base,
  required SyncDocument local,
  required SyncDocument remote,
  required DateTime now,
}) {
  final localWins = local.modifiedAt.isAfter(remote.modifiedAt);
  final out = <String, Map<String, Object?>>{};
  final names = {...local.collections.keys, ...remote.collections.keys};
  for (final name in names) {
    final l = local.collections[name] ?? const <String, Object?>{};
    final r = remote.collections[name] ?? const <String, Object?>{};
    final b = base?.collections[name] ?? const <String, Object?>{};
    final merged = <String, Object?>{};
    for (final id in {...l.keys, ...r.keys}) {
      final inL = l.containsKey(id), inR = r.containsKey(id);
      final inB = b.containsKey(id);
      bool unchanged(bool present, Object? value) =>
          present == inB && (!present || sameJson(value, b[id]));
      final Object? value;
      final bool keep;
      if (inL && inR && sameJson(l[id], r[id])) {
        (value, keep) = (l[id], true);
      } else if (base != null && unchanged(inL, l[id])) {
        (value, keep) = (r[id], inR);
      } else if (base != null && unchanged(inR, r[id])) {
        (value, keep) = (l[id], inL);
      } else if (!inL || !inR) {
        // Changed on one side, deleted on the other (or first sync): keep it.
        (value, keep) = (inL ? l[id] : r[id], true);
      } else {
        (value, keep) = (localWins ? l[id] : r[id], true);
      }
      if (keep) merged[id] = value;
    }
    out[name] = merged;
  }
  return SyncDocument(owner: local.owner, collections: out, modifiedAt: now);
}
