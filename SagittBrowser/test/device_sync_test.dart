import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_browser/data/library_store.dart';
import 'package:sagitt_browser/models/booru_source.dart';
import 'package:sagitt_browser/models/post.dart';
import 'package:sagittarix_core/sagittarix_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The rendezvous with sagitt.puppy on one device.
class FakeChannel implements LibrarySyncChannel {
  SyncDocument? current;
  SyncDocument? base;
  int writes = 0;

  @override
  Future<SyncDocument?> read() async => current;

  @override
  Future<void> write(SyncDocument doc) async {
    current = doc;
    writes++;
  }

  @override
  Future<SyncDocument?> readBase() async => base;

  @override
  Future<void> writeBase(SyncDocument doc) async => base = doc;

  @override
  Future<String?> stamp() async => current?.modifiedAt.toIso8601String();
}

Post post(int id) => Post(
  sourceId: 'rule34',
  id: id,
  previewUrl: 'p$id',
  sampleUrl: 's$id',
  fileUrl: 'f$id',
  width: 1,
  height: 1,
  rating: Rating.general,
  score: 0,
  tags: const {},
  fileExt: 'jpg',
);

void main() {
  late FakeChannel channel;
  late LibraryStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    channel = FakeChannel();
    store = await LibraryStore.load(sync: channel);
  });

  /// Changes as if sagitt.puppy had brought them from the other device.
  void receive(void Function(Map<String, Map<String, Object?>>) edit) {
    final c = {
      for (final e in channel.current!.collections.entries) e.key: {...e.value},
    };
    edit(c);
    channel.current = SyncDocument(
      owner: 'browser',
      collections: c,
      modifiedAt: DateTime.now().add(const Duration(seconds: 1)),
    );
  }

  test('local changes are offered to the sync', () async {
    final folder = store.createFavoriteFolder('best', 'd');
    store.saveFavorite(post(1), folder.id);
    store.follow('tag', 'rule34');
    store.toggleBlacklist('bad');
    await store.syncDevices();

    final c = channel.current!.collections;
    expect(c['favorites']!.keys, ['rule34:1']);
    expect(c['favoriteFolders']!.keys, [folder.id]);
    expect(c['followed']!.keys, ['rule34:tag']);
    expect(c['blacklist']!.keys, ['bad']);
  });

  test('what arrives is merged into the library', () async {
    store.saveFavorite(post(1), null);
    await store.syncDevices();
    final other = await LibraryStore.load();
    other.saveFavorite(post(2), null);
    other.follow('remote_tag', 'rule34');
    final incoming = other.syncDocument();

    receive((c) {
      c['favorites']!.addAll(incoming.collections['favorites']!);
      c['followed']!.addAll(incoming.collections['followed']!);
    });
    await store.syncDevices();

    expect(store.favorites.map((f) => f.post.id), containsAll([1, 2]));
    expect(store.isFollowing('remote_tag', 'rule34'), isTrue);
  });

  test('a deletion on the other device removes the record here', () async {
    store.saveFavorite(post(1), null);
    store.saveFavorite(post(2), null);
    await store.syncDevices();
    receive((c) => c['favorites']!.remove('rule34:1'));
    await store.syncDevices();
    expect(store.favorites.single.post.id, 2);
  });

  test('a change made here survives an incoming update', () async {
    store.saveFavorite(post(1), null);
    await store.syncDevices();
    store.saveFavorite(post(3), null);
    receive((c) => c['blacklist']!['remote'] = true);
    await store.syncDevices();
    expect(store.isFavorite(post(3)), isTrue);
    expect(store.isBlacklisted('remote'), isTrue);
    expect(
      channel.current!.collections['favorites']!.keys,
      contains('rule34:3'),
    );
  });

  test('nothing is written again when nothing changed', () async {
    store.saveFavorite(post(1), null);
    await store.syncDevices();
    final writes = channel.writes;
    await store.syncDevices();
    expect(channel.writes, writes);
  });

  test('without a safe place for keys, none enter the sync', () async {
    store.setCredentials(
      'rule34',
      const SourceCredentials(user: 'me', apiKey: 'secret'),
    );
    await store.syncDevices();
    expect(channel.current!.encode(), isNot(contains('secret')));
    expect(store.credentialsFor('rule34').apiKey, 'secret');
  });

  test('settings stay on the device', () async {
    store.tileWidth = 300;
    await store.syncDevices();
    expect(channel.current!.encode(), isNot(contains('tileWidth')));
  });
}
