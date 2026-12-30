import 'dart:convert';
import 'dart:io' show ContentType, HttpClient, HttpStatus, gzip;
import 'dart:math' as math;
import 'dart:math' show Random;

import 'package:cryptography/cryptography.dart';

// Device-to-device sync shared by the Sagittarix apps.
//
// Model: a "remote" is a dumb versioned store with two calls, pull() and
// push(state, ifVersion). The client does all merging (three-way, against
// the last state both sides agreed on), so the same code works for a computer
// on the local network today and a cloud account server later (implement
// [SyncRemote] and add a kind in [SyncRemoteInfo.remote]).
// LAN traffic is encrypted with AES-GCM. Pairing derives a temporary key from
// a one-time code shown on the hub; the hub then hands out a random 256-bit
// key used for every later request.

/// How an app's synced state is merged: which keys stay on the device, how
/// list records are identified, and which fields merge in special ways.
class SyncRules {
  const SyncRules({
    this.localOnlyKeys = const {},
    this.listIds = const {},
    this.listTimeFields = const {},
    this.setKeys = const {},
    this.groups = const [],
    this.counterDayKey,
    this.dailyCounters = const [],
    this.additiveKeys = const [],
  });

  /// Settings that belong to one device (paths, hardware, window behaviour).
  final Set<String> localOnlyKeys;

  /// Identity of a record inside each synced list.
  final Map<String, String Function(Map<String, dynamic>)> listIds;

  /// Lists sorted by this field after merging.
  final Map<String, String> listTimeFields;

  /// String lists merged as sets (never shrink).
  final Set<String> setKeys;

  /// Fields that only make sense together.
  final List<List<String>> groups;

  /// The day [dailyCounters] count for: a newer day replaces, the same day
  /// adds up both devices' counts.
  final String? counterDayKey;
  final List<String> dailyCounters;

  /// Totals earned on both devices: both sides' changes since the base add up.
  final List<String> additiveKeys;
}

bool syncEquals(Object? a, Object? b) => jsonEncode(a) == jsonEncode(b);

/// Three-way pick: the side that changed since [base] wins; if both
/// changed, the more recently edited device wins.
Object? syncPick(
  bool hasBase,
  Object? base,
  Object? local,
  Object? remote,
  bool localNewer,
) {
  if (syncEquals(local, remote)) return local;
  if (hasBase) {
    if (syncEquals(local, base)) return remote;
    if (syncEquals(remote, base)) return local;
  }
  return localNewer ? local : remote;
}

List<dynamic> _syncMergeList(
  SyncRules rules,
  String key,
  bool hasBase,
  List<dynamic>? base,
  List<dynamic> local,
  List<dynamic> remote,
  bool localNewer,
) {
  final idOf = rules.listIds[key]!;
  Map<String, dynamic> index(List<dynamic>? list) => {
    for (final item in list ?? const [])
      idOf(Map<String, dynamic>.from(item as Map)): item,
  };
  final b = index(base), l = index(local), r = index(remote);
  final out = <dynamic>[];
  final seen = <String>{};
  for (final id in [...l.keys, ...r.keys]) {
    if (!seen.add(id)) continue;
    final inL = l.containsKey(id), inR = r.containsKey(id);
    // Present in the common base but gone on one side = deleted there.
    if (hasBase && b.containsKey(id) && (!inL || !inR)) continue;
    if (inL && inR) {
      out.add(syncPick(hasBase, b[id], l[id], r[id], localNewer));
    } else {
      out.add(inL ? l[id] : r[id]);
    }
  }
  final timeField = rules.listTimeFields[key];
  if (timeField != null && out.length > 1) {
    String at(dynamic item) => '${(item as Map)[timeField]}';
    final descending =
        local.length > 1 && at(local.first).compareTo(at(local.last)) > 0;
    out.sort(
      (a, b) => descending ? at(b).compareTo(at(a)) : at(a).compareTo(at(b)),
    );
  }
  return out;
}

/// Merges the synced parts of two devices. [base] is the last state both
/// agreed on (null on the first sync: then nothing counts as deleted).
Map<String, dynamic> syncMerge(
  SyncRules rules,
  Map<String, dynamic>? base,
  Map<String, dynamic> local,
  Map<String, dynamic> remote, {
  required bool localNewer,
}) {
  final hasBase = base != null;
  final b = base ?? const <String, dynamic>{};
  final out = <String, dynamic>{};
  final handled = <String>{};

  for (final group in rules.groups) {
    handled.addAll(group);
    final pick = syncPick(
      hasBase,
      [for (final k in group) b[k]],
      [for (final k in group) local[k]],
      [for (final k in group) remote[k]],
      localNewer,
    ) as List;
    for (var i = 0; i < group.length; i++) {
      out[group[i]] = pick[i];
    }
  }

  // Daily counters: a newer service day replaces, the same day adds up.
  final dayKey = rules.counterDayKey;
  if (dayKey != null) {
    final counters = rules.dailyCounters;
    handled.addAll([dayKey, ...counters]);
    final lDay = '${local[dayKey] ?? ''}';
    final rDay = '${remote[dayKey] ?? ''}';
    if (lDay != rDay) {
      final winner = lDay.compareTo(rDay) > 0 ? local : remote;
      for (final k in [dayKey, ...counters]) {
        out[k] = winner[k];
      }
    } else {
      out[dayKey] = lDay;
      final sameBaseDay = hasBase && '${b[dayKey]}' == lDay;
      for (final k in counters) {
        final l = (local[k] as num? ?? 0).toInt();
        final r = (remote[k] as num? ?? 0).toInt();
        out[k] = !hasBase
            ? math.max(l, r)
            : sameBaseDay
            ? math.max(0, l + r - (b[k] as num? ?? 0).toInt())
            : l + r;
      }
    }
  }

  // Earned on both devices: add both sides' changes since the base.
  for (final key in rules.additiveKeys) {
    handled.add(key);
    final l = (local[key] as num? ?? 0).toInt();
    final r = (remote[key] as num? ?? 0).toInt();
    out[key] = hasBase
        ? math.max(0, l + r - (b[key] as num? ?? 0).toInt())
        : math.max(l, r);
  }

  for (final key in {...local.keys, ...remote.keys}) {
    if (handled.contains(key) || rules.localOnlyKeys.contains(key)) continue;
    final l = local[key], r = remote[key];
    if (rules.listIds.containsKey(key) && (l is List || r is List)) {
      out[key] = _syncMergeList(
        rules,
        key,
        hasBase && b[key] is List,
        b[key] as List?,
        (l as List?) ?? const [],
        (r as List?) ?? const [],
        localNewer,
      );
    } else if (rules.setKeys.contains(key)) {
      out[key] = <dynamic>{...?(l as List?), ...?(r as List?)}.toList();
    } else if (!local.containsKey(key)) {
      out[key] = r;
    } else if (!remote.containsKey(key)) {
      out[key] = l;
    } else {
      out[key] = syncPick(hasBase, b[key], l, r, localNewer);
    }
  }
  return out;
}

// ---- Crypto ---------------------------------------------------------------

final _syncAes = AesGcm.with256bits();

List<int> randomSyncBytes(int length) {
  final rnd = Random.secure();
  return List<int>.generate(length, (_) => rnd.nextInt(256));
}

Future<String> syncSeal(List<int> key, Object? payload) async {
  final clear = gzip.encode(utf8.encode(jsonEncode(payload)));
  final box = await _syncAes.encrypt(clear, secretKey: SecretKey(key));
  return base64Encode(box.concatenation());
}

Future<dynamic> syncOpen(List<int> key, String sealed) async {
  final box = SecretBox.fromConcatenation(
    base64Decode(sealed),
    nonceLength: 12,
    macLength: 16,
  );
  final clear = await _syncAes.decrypt(box, secretKey: SecretKey(key));
  return jsonDecode(utf8.decode(gzip.decode(clear)));
}

String normalizePairingCode(String code) =>
    code.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');

Future<List<int>> pairingKey(String code, List<int> salt) async {
  final key = await Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 20000,
    bits: 256,
  ).deriveKeyFromPassword(password: normalizePairingCode(code), nonce: salt);
  return key.extractBytes();
}

String newPairingCode() {
  const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final rnd = Random.secure();
  final raw = List.generate(10, (_) => alphabet[rnd.nextInt(alphabet.length)]);
  return '${raw.sublist(0, 5).join()}-${raw.sublist(5).join()}';
}

bool isFreshSyncTimestamp(Object? value) {
  final at = DateTime.tryParse('$value');
  return at != null &&
      DateTime.now().difference(at).abs() < const Duration(minutes: 10);
}

// ---- Remotes --------------------------------------------------------------

class RemoteSnapshot {
  const RemoteSnapshot(
    this.state,
    this.version,
    this.modifiedAt,
    this.name, {
    this.companions,
  });

  final Map<String, dynamic> state;
  final int version;
  final DateTime modifiedAt;
  final String name;

  /// Other Sagittarix apps' documents; null from hubs that predate them.
  final Map<String, dynamic>? companions;
}

class SyncConflict implements Exception {}

/// A place the app can sync with. LAN hubs today; a cloud account later.
abstract class SyncRemote {
  Future<RemoteSnapshot> pull();

  /// Stores [state] if the remote is still at [ifVersion]; returns the new
  /// version or throws [SyncConflict].
  Future<int> push(
    Map<String, dynamic> state,
    int ifVersion, {
    Map<String, Object?>? companions,
    Map<String, String>? companionStamps,
  });
}

class LanRemote implements SyncRemote {
  LanRemote(this.address, this.secret, this.deviceId);

  final String address;
  final List<int> secret;
  final String deviceId;

  Future<dynamic> _call(String path, Object? payload) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final request = await client.postUrl(Uri.parse('http://$address$path'));
      request.headers.contentType = ContentType.json;
      request.write(
        jsonEncode({
          'device': deviceId,
          'box': await syncSeal(secret, payload),
        }),
      );
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode == HttpStatus.conflict) throw SyncConflict();
      final json = jsonDecode(body) as Map<String, dynamic>;
      if (response.statusCode != 200) {
        throw StateError('${json['error'] ?? 'HTTP ${response.statusCode}'}');
      }
      return await syncOpen(secret, json['box'] as String);
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<RemoteSnapshot> pull() async {
    final reply = await _call('/pull', {
      'ts': DateTime.now().toIso8601String(),
    }) as Map<String, dynamic>;
    return RemoteSnapshot(
      Map<String, dynamic>.from(reply['state'] as Map),
      (reply['version'] as num).toInt(),
      DateTime.parse(reply['modified_at'] as String),
      reply['name'] as String? ?? 'Computer',
      companions: reply['companions'] == null
          ? null
          : Map<String, dynamic>.from(reply['companions'] as Map),
    );
  }

  @override
  Future<int> push(
    Map<String, dynamic> state,
    int ifVersion, {
    Map<String, Object?>? companions,
    Map<String, String>? companionStamps,
  }) async {
    final reply = await _call('/push', {
      'ts': DateTime.now().toIso8601String(),
      'state': state,
      'if_version': ifVersion,
      if (companions != null && companions.isNotEmpty) ...{
        'companions': companions,
        'companion_stamps': companionStamps ?? const <String, String>{},
      },
    }) as Map<String, dynamic>;
    return (reply['version'] as num).toInt();
  }
}

// ---- Stored sync settings -------------------------------------------------

class SyncRemoteInfo {
  SyncRemoteInfo({
    required this.id,
    required this.name,
    required this.kind,
    required this.address,
    required this.secret,
    this.base,
    this.lastSyncAt,
    this.lastError,
  });

  final String id;
  String name;

  /// 'lan' today; 'cloud' is reserved for a future account server.
  final String kind;
  String address;
  final String secret;

  /// Synced state both sides agreed on at the last successful sync.
  Map<String, dynamic>? base;
  DateTime? lastSyncAt;
  String? lastError;

  SyncRemote remote(String deviceId) => switch (kind) {
    _ => LanRemote(address, base64Decode(secret), deviceId),
  };

  factory SyncRemoteInfo.fromJson(Map<String, dynamic> json) => SyncRemoteInfo(
    id: json['id'] as String,
    name: json['name'] as String? ?? 'Computer',
    kind: json['kind'] as String? ?? 'lan',
    address: json['address'] as String? ?? '',
    secret: json['secret'] as String,
    base: json['base'] == null
        ? null
        : Map<String, dynamic>.from(json['base'] as Map),
    lastSyncAt: DateTime.tryParse('${json['last_sync_at']}'),
    lastError: json['last_error'] as String?,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'kind': kind,
    'address': address,
    'secret': secret,
    'base': base,
    'last_sync_at': lastSyncAt?.toIso8601String(),
    'last_error': lastError,
  };
}

class PairedDevice {
  PairedDevice(
    this.id,
    this.name,
    this.secret, {
    this.lastSeenAt,
    this.role = syncRole,
  });

  /// A device that syncs the full app state.
  static const syncRole = 'sync';

  /// A Sagitt.Dom: reads the status and sends commands, never the state.
  static const domRole = 'dom';

  final String id;
  String name;
  final String secret;
  DateTime? lastSeenAt;
  final String role;

  bool get isDom => role == domRole;

  factory PairedDevice.fromJson(Map<String, dynamic> json) => PairedDevice(
    json['id'] as String,
    json['name'] as String? ?? 'Device',
    json['secret'] as String,
    lastSeenAt: DateTime.tryParse('${json['last_seen_at']}'),
    role: json['role'] as String? ?? syncRole,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'secret': secret,
    'last_seen_at': lastSeenAt?.toIso8601String(),
    'role': role,
  };
}

class DiscoveredHub {
  const DiscoveredHub(this.name, this.address);

  final String name;
  final String address;
}

enum FirstSync { merge, takeRemote, sendLocal }
