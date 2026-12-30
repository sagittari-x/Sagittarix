import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_browser/data/credential_sync.dart';
import 'package:sagitt_browser/data/library_store.dart';
import 'package:sagitt_browser/models/booru_source.dart';
import 'package:sagittarix_core/sagittarix_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'device_sync_test.dart' show FakeChannel;
import 'reliability_test.dart' show MemoryVault;

const _key = SourceCredentials(user: 'me', apiKey: 'TOP_SECRET');
const _other = SourceCredentials(user: 'you', apiKey: 'OTHER_SECRET');

/// One device: its app and its side of the sagitt.puppy connection.
class Device {
  Device(this.store, this.channel, this.vault);

  final LibraryStore store;
  final FakeChannel channel;
  final MemoryVault vault;

  /// What sagitt.puppy remembers about the other device.
  SyncDocument? pairBase;

  static Future<Device> start({
    MemoryVault? vault,
    FakeChannel? channel,
  }) async {
    final v = vault ?? MemoryVault();
    final c = channel ?? FakeChannel();
    return Device(await LibraryStore.load(sync: c, vault: v), c, v);
  }

  Future<void> sync() async {
    await store.syncDevices();
    await store.credentialsSettled;
  }

  String get everythingStored =>
      '${channel.current?.encode()} ${channel.base?.encode()}';
}

/// sagitt.puppy's merge between two devices.
void carry(Device a, Device b) {
  final da = a.channel.current, db = b.channel.current;
  if (da == null || db == null) {
    final doc = da ?? db;
    if (doc == null) return;
    a.channel.current = b.channel.current = doc;
    a.pairBase = b.pairBase = doc;
    return;
  }
  final merged = mergeSyncDocuments(
    base: a.pairBase,
    local: da,
    remote: db,
    now: DateTime.now().add(const Duration(seconds: 1)),
  );
  a.channel.current = b.channel.current = merged;
  a.pairBase = b.pairBase = merged;
}

/// Runs both apps and the connection until everything has spread.
Future<void> settle(Device a, Device b) async {
  for (var i = 0; i < 4; i++) {
    await a.sync();
    carry(a, b);
    await b.sync();
    carry(a, b);
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a key reaches the other device and is never stored in clear', () async {
    final a = await Device.start();
    final b = await Device.start();
    a.store.setCredentials('rule34', _key);

    await settle(a, b);

    expect(b.store.credentialsFor('rule34').apiKey, 'TOP_SECRET');
    for (final d in [a, b]) {
      expect(d.everythingStored, isNot(contains('TOP_SECRET')));
      expect(d.everythingStored, isNot(contains('"me"')));
      expect(d.everythingStored, contains(sealedCredentialsCollection));
    }
  });

  test('a device without the group key can not read the record', () async {
    final a = await Device.start();
    a.store.setCredentials('rule34', _key);
    await a.sync();

    final stranger = await Device.start(
      channel: FakeChannel()..current = a.channel.current,
    );
    await stranger.sync();
    expect(stranger.store.credentialsFor('rule34').isSet, isFalse);
    expect(
      stranger.channel.current!.collections[sealedCredentialsCollection],
      contains('rule34'),
    );
  });

  test('changes and removals travel both ways', () async {
    final a = await Device.start();
    final b = await Device.start();
    a.store.setCredentials('rule34', _key);
    await settle(a, b);

    b.store.setCredentials('gelbooru', _other);
    await settle(a, b);
    expect(a.store.credentialsFor('gelbooru').apiKey, 'OTHER_SECRET');

    b.store.setCredentials('rule34', _other);
    await settle(a, b);
    expect(a.store.credentialsFor('rule34').apiKey, 'OTHER_SECRET');

    a.store.setCredentials('rule34', const SourceCredentials());
    await settle(a, b);
    expect(b.store.credentialsFor('rule34').isSet, isFalse);
    expect(b.store.credentialsFor('gelbooru').apiKey, 'OTHER_SECRET');
  });

  test('devices that each started with own keys end up with all', () async {
    final a = await Device.start();
    final b = await Device.start();
    a.store.setCredentials('rule34', _key);
    b.store.setCredentials('gelbooru', _other);
    await a.sync();
    await b.sync();

    await settle(a, b);
    await settle(a, b);

    for (final d in [a, b]) {
      expect(d.store.credentialsFor('rule34').apiKey, 'TOP_SECRET');
      expect(d.store.credentialsFor('gelbooru').apiKey, 'OTHER_SECRET');
    }
    expect(
      a.channel.current!.collections[sealedCredentialsCollection],
      b.channel.current!.collections[sealedCredentialsCollection],
    );
  });

  test('nothing is written again when nothing changed', () async {
    final a = await Device.start();
    a.store.setCredentials('rule34', _key);
    await a.sync();
    final writes = a.channel.writes;
    await a.sync();
    expect(a.channel.writes, writes);
  });

  test('a restart keeps keys, identity and records', () async {
    final a = await Device.start();
    a.store.setCredentials('rule34', _key);
    await a.sync();
    final records = a.channel.current!.collections;

    final again = await Device.start(vault: a.vault, channel: a.channel);
    await again.sync();

    expect(again.store.credentialsFor('rule34').apiKey, 'TOP_SECRET');
    expect(
      again.channel.current!.collections[sealedCredentialsCollection],
      records[sealedCredentialsCollection],
    );
    expect(
      again.channel.current!.collections[credentialDevicesCollection]!.keys,
      records[credentialDevicesCollection]!.keys,
    );
  });

  test('plain keys from an older version are taken in and removed', () async {
    final plain = SyncDocument(
      owner: 'browser',
      collections: {
        legacyCredentialsCollection: {'rule34': _key.toJson()},
      },
      modifiedAt: DateTime.now(),
    );
    final channel = FakeChannel()
      ..current = plain
      ..base = plain;
    final a = await Device.start(channel: channel);
    await a.sync();

    expect(a.store.credentialsFor('rule34').apiKey, 'TOP_SECRET');
    expect(a.everythingStored, isNot(contains('TOP_SECRET')));
  });

  test('an older version dropping the records deletes nothing', () async {
    final a = await Device.start();
    a.store.setCredentials('rule34', _key);
    await a.sync();

    a.channel.current = SyncDocument(
      owner: 'browser',
      collections: {
        'blacklist': {'x': true},
      },
      modifiedAt: DateTime.now().add(const Duration(seconds: 1)),
    );
    await a.sync();

    expect(a.store.credentialsFor('rule34').apiKey, 'TOP_SECRET');
    expect(
      a.channel.current!.collections[sealedCredentialsCollection],
      contains('rule34'),
    );
  });

  test('losing the vault is not taken for removing the keys', () async {
    final a = await Device.start();
    final b = await Device.start();
    a.store.setCredentials('rule34', _key);
    await settle(a, b);

    // The same device after its protected storage became unreadable.
    final broken = MemoryVault(b.vault.value)..failReads = true;
    final restarted = await Device.start(vault: broken, channel: b.channel)
      ..pairBase = b.pairBase;
    broken.failReads = false;
    await settle(a, restarted);
    await settle(a, restarted);

    expect(a.store.credentialsFor('rule34').apiKey, 'TOP_SECRET');
    expect(restarted.store.credentialsFor('rule34').apiKey, 'TOP_SECRET');
  });

  test('a tampered record is ignored', () async {
    final a = await Device.start();
    final b = await Device.start();
    a.store.setCredentials('rule34', _key);
    await settle(a, b);

    final doc = a.channel.current!;
    final sealed = Map<String, Object?>.of(
      doc.collections[sealedCredentialsCollection]!,
    );
    // A record moved to another source must not open there.
    sealed['gelbooru'] = sealed['rule34'];
    a.channel.current = b.channel.current = SyncDocument(
      owner: doc.owner,
      collections: {...doc.collections, sealedCredentialsCollection: sealed},
      modifiedAt: DateTime.now().add(const Duration(seconds: 1)),
    );
    await b.sync();
    expect(b.store.credentialsFor('gelbooru').isSet, isFalse);
    expect(b.store.credentialsFor('rule34').apiKey, 'TOP_SECRET');
  });
}
