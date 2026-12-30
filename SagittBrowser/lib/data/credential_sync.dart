/// End-to-end encryption of API keys in the device sync.
///
/// Sync documents are stored unencrypted in the shared Sagittarix database and
/// are carried by sagitt.puppy, which merges their records without reading
/// them. So API keys only ever enter a document sealed:
///
/// * every device has an X25519 key pair; the private part stays in the
///   system's protected storage and the public part is published,
/// * API keys are sealed with a random group key (AES-256-GCM),
/// * a device holding a group key wraps it for every device it sees.
///
/// Sealing is deterministic, so two devices with the same key produce the same
/// record and the merge sees no conflict. Devices that created group keys
/// independently end up holding all of them and seal with the smallest id.
library;

import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../models/booru_source.dart';

/// Source id → sealed API key.
const sealedCredentialsCollection = 'sealedCredentials';

/// Device id → public key.
const credentialDevicesCollection = 'credentialDevices';

/// `keyId:deviceId` → group key wrapped for that device.
const credentialWrapsCollection = 'credentialKeyWraps';

/// Unencrypted keys written by earlier versions of the app.
const legacyCredentialsCollection = 'credentials';

/// Everything that travels for API keys; never part of the plain library.
const credentialCollections = {
  sealedCredentialsCollection,
  credentialDevicesCollection,
  credentialWrapsCollection,
  legacyCredentialsCollection,
};

typedef CredentialMap = Map<String, SourceCredentials>;
typedef SyncCollections = Map<String, Map<String, Object?>>;

/// This device's secrets; kept only in the protected storage.
class CredentialSyncState {
  CredentialSyncState({
    this.seed,
    Map<String, String>? keys,
    Set<String>? applied,
    Set<String>? freshKeys,
  }) : keys = keys ?? {},
       applied = applied ?? {},
       freshKeys = freshKeys ?? {};

  /// Private key of this device (base64).
  String? seed;

  /// Group key id → key (base64).
  final Map<String, String> keys;

  /// Sources whose sealed record has been taken into this device's keys.
  Set<String> applied;

  /// Group keys received but not yet used to read what was carried unread.
  Set<String> freshKeys;

  Map<String, Object?> toJson() => {
    'seed': seed,
    'keys': keys,
    'applied': applied.toList()..sort(),
    'freshKeys': freshKeys.toList()..sort(),
  };

  factory CredentialSyncState.fromJson(Map j) => CredentialSyncState(
    seed: j['seed'] as String?,
    keys: {
      for (final e in (j['keys'] as Map? ?? const {}).entries)
        '${e.key}': '${e.value}',
    },
    applied: {for (final s in j['applied'] as List? ?? const []) '$s'},
    freshKeys: {for (final s in j['freshKeys'] as List? ?? const []) '$s'},
  );
}

class CredentialSync {
  CredentialSync(this.state);

  final CredentialSyncState state;

  static final _aes = AesGcm.with256bits();
  static final _x25519 = X25519();
  static final _hmac = Hmac.sha256();

  static List<int> _random(int length) {
    final rnd = Random.secure();
    return List.generate(length, (_) => rnd.nextInt(256));
  }

  static String _hex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  static Map<String, Object?> _records(SyncDocument? doc, String name) =>
      doc?.collections[name] ?? const {};

  Future<SimpleKeyPair> _keyPair() {
    final seed = state.seed ??= base64Encode(_random(32));
    return _x25519.newKeyPairFromSeed(base64Decode(seed));
  }

  static Future<String> _deviceId(List<int> publicKey) async =>
      _hex((await Sha256().hash(publicKey)).bytes).substring(0, 16);

  // ---------- sealing API keys ----------

  /// The nonce depends on the content, so equal keys seal to equal records
  /// and a nonce is only ever repeated for an identical message.
  static Future<Map<String, Object?>> _seal(
    String keyId,
    List<int> key,
    String sourceId,
    SourceCredentials value,
  ) async {
    final clear = utf8.encode(jsonEncode(value.toJson()));
    final mac = await _hmac.calculateMac([
      ...utf8.encode('nonce\u0000$sourceId\u0000'),
      ...clear,
    ], secretKey: SecretKey(key));
    final box = await _aes.encrypt(
      clear,
      secretKey: SecretKey(key),
      nonce: mac.bytes.sublist(0, 12),
      aad: utf8.encode(sourceId),
    );
    return {
      'k': keyId,
      'n': base64Encode(box.nonce),
      'c': base64Encode([...box.cipherText, ...box.mac.bytes]),
    };
  }

  static SecretBox _box(Map record) {
    final data = base64Decode(record['c'] as String);
    return SecretBox(
      data.sublist(0, data.length - 16),
      nonce: base64Decode(record['n'] as String),
      mac: Mac(data.sublist(data.length - 16)),
    );
  }

  /// The API key in [record]; null when this device can't read it (yet).
  Future<SourceCredentials?> _open(String sourceId, Object? record) async {
    if (record is! Map) return null;
    final key = state.keys['${record['k']}'];
    if (key == null) return null;
    try {
      final clear = await _aes.decrypt(
        _box(record),
        secretKey: SecretKey(base64Decode(key)),
        aad: utf8.encode(sourceId),
      );
      return SourceCredentials.fromJson(
        Map<String, dynamic>.from(jsonDecode(utf8.decode(clear)) as Map),
      );
    } catch (_) {
      return null;
    }
  }

  // ---------- passing group keys between devices ----------

  static Future<SecretKey> _wrapKey(
    SimpleKeyPair mine,
    List<int> theirPublicKey,
    String keyId,
    String recipientId,
  ) async {
    final shared = await _x25519.sharedSecretKey(
      keyPair: mine,
      remotePublicKey: SimplePublicKey(
        theirPublicKey,
        type: KeyPairType.x25519,
      ),
    );
    return Hkdf(hmac: _hmac, outputLength: 32).deriveKey(
      secretKey: shared,
      nonce: utf8.encode('sagitt.browser/key-wrap/v1'),
      info: utf8.encode('$keyId:$recipientId'),
    );
  }

  Future<void> _unwrapKeys(
    String deviceId,
    Iterable<SyncDocument?> documents,
  ) async {
    final pair = await _keyPair();
    for (final doc in documents) {
      for (final e in _records(doc, credentialWrapsCollection).entries) {
        final wrap = e.value;
        final separator = e.key.lastIndexOf(':');
        if (wrap is! Map || separator < 0) continue;
        final keyId = e.key.substring(0, separator);
        if (e.key.substring(separator + 1) != deviceId) continue;
        if (state.keys.containsKey(keyId)) continue;
        try {
          final clear = await _aes.decrypt(
            _box(wrap),
            secretKey: await _wrapKey(
              pair,
              base64Decode(wrap['from'] as String),
              keyId,
              deviceId,
            ),
            aad: utf8.encode(e.key),
          );
          state.keys[keyId] = base64Encode(clear);
          state.freshKeys.add(keyId);
        } catch (_) {
          // Damaged or not meant for this key pair: another may follow.
        }
      }
    }
  }

  Future<Map<String, Object?>> _wrap(
    SimpleKeyPair pair,
    List<int> publicKey,
    String keyId,
    List<int> groupKey,
    String recipientId,
    List<int> recipientKey,
  ) async {
    final id = '$keyId:$recipientId';
    final box = await _aes.encrypt(
      groupKey,
      secretKey: await _wrapKey(pair, recipientKey, keyId, recipientId),
      aad: utf8.encode(id),
    );
    return {
      'from': base64Encode(publicKey),
      'n': base64Encode(box.nonce),
      'c': base64Encode([...box.cipherText, ...box.mac.bytes]),
    };
  }

  // ---------- one exchange ----------

  /// This device's keys plus what the documents hold that it has not taken
  /// in yet. Nothing is recorded as applied until [commit].
  Future<CredentialMap> absorb(
    CredentialMap local,
    SyncDocument? base,
    SyncDocument? stored,
  ) async {
    final pair = await _keyPair();
    final publicKey = (await pair.extractPublicKey()).bytes;
    await _unwrapKeys(await _deviceId(publicKey), [stored, base]);

    final out = {
      for (final e in local.entries)
        if (!_blank(e.value)) e.key: e.value,
    };
    // A record carried unread while its key was missing is newer than what
    // this device still has.
    for (final e in _records(base, sealedCredentialsCollection).entries) {
      final record = e.value;
      if (record is! Map || !state.freshKeys.contains('${record['k']}')) {
        continue;
      }
      final value = await _open(e.key, record);
      if (value != null) out[e.key] = value;
    }
    for (final doc in [stored, base]) {
      for (final e in _records(doc, sealedCredentialsCollection).entries) {
        if (out.containsKey(e.key) || state.applied.contains(e.key)) continue;
        final value = await _open(e.key, e.value);
        if (value != null && !_blank(value)) out[e.key] = value;
      }
      for (final e in _records(doc, legacyCredentialsCollection).entries) {
        if (out.containsKey(e.key) || state.applied.contains(e.key)) continue;
        if (e.value is! Map) continue;
        final value = SourceCredentials.fromJson(
          Map<String, dynamic>.from(e.value as Map),
        );
        if (!_blank(value)) out[e.key] = value;
      }
    }
    return out;
  }

  /// The records this device offers for [credentials].
  Future<SyncCollections> collections(
    CredentialMap credentials,
    SyncDocument? base,
    SyncDocument? stored,
  ) async {
    final pair = await _keyPair();
    final publicKey = (await pair.extractPublicKey()).bytes;
    final deviceId = await _deviceId(publicKey);
    if (state.keys.isEmpty && credentials.isNotEmpty) {
      state.keys[_hex(_random(8))] = base64Encode(_random(32));
    }

    final sealed = <String, Object?>{};
    // Records this device can't read stay as they are.
    for (final e in _records(base, sealedCredentialsCollection).entries) {
      if (await _open(e.key, e.value) == null) sealed[e.key] = e.value;
    }
    if (credentials.isNotEmpty) {
      final keyId = (state.keys.keys.toList()..sort()).first;
      final key = base64Decode(state.keys[keyId]!);
      for (final e in credentials.entries) {
        if (sealed.containsKey(e.key)) continue;
        sealed[e.key] = await _seal(keyId, key, e.key, e.value);
      }
    }

    final devices = <String, Object?>{
      ..._records(base, credentialDevicesCollection),
      deviceId: {'key': base64Encode(publicKey)},
    };
    final wraps = <String, Object?>{
      ..._records(base, credentialWrapsCollection),
    };
    final known = _records(stored, credentialWrapsCollection);
    final everyDevice = {
      ..._records(stored, credentialDevicesCollection),
      ...devices,
    };
    for (final device in everyDevice.entries) {
      final info = device.value;
      if (device.key == deviceId || info is! Map) continue;
      for (final key in state.keys.entries) {
        final id = '${key.key}:${device.key}';
        if (wraps.containsKey(id) || known.containsKey(id)) continue;
        try {
          wraps[id] = await _wrap(
            pair,
            publicKey,
            key.key,
            base64Decode(key.value),
            device.key,
            base64Decode(info['key'] as String),
          );
        } catch (_) {
          // A damaged device record must not stop the sync.
        }
      }
    }
    return {
      sealedCredentialsCollection: sealed,
      credentialDevicesCollection: devices,
      credentialWrapsCollection: wraps,
    };
  }

  /// The API keys [result] leaves this device with, and the sources read.
  Future<(CredentialMap, Set<String>)> open(
    SyncDocument result,
    CredentialMap working,
  ) async {
    final sealed = _records(result, sealedCredentialsCollection);
    final out = <String, SourceCredentials>{};
    final applied = <String>{};
    for (final e in sealed.entries) {
      final value = await _open(e.key, e.value);
      if (value != null) {
        applied.add(e.key);
        if (!_blank(value)) out[e.key] = value;
      } else if (working[e.key] case final current?) {
        // Unreadable for now: keep what this device has until the key comes.
        out[e.key] = current;
      }
    }
    return (out, applied);
  }

  void commit(Set<String> applied) {
    state
      ..applied = applied
      ..freshKeys = {};
  }

  static bool _blank(SourceCredentials c) => c.user.isEmpty && c.apiKey.isEmpty;
}
