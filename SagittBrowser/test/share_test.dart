import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_browser/data/library_store.dart';
import 'package:sagitt_browser/models/post.dart';
import 'package:sagittarix_core/sagittarix_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakePublisher implements SharePublisher {
  final live = <String, SharedCollection>{};
  final log = <String>[];

  @override
  Future<void> publish(SharedCollection c) async {
    live[c.id] = c;
    log.add('publish ${c.id}');
  }

  @override
  Future<void> unpublish(String id) async {
    live.remove(id);
    log.add('unpublish $id');
  }

  @override
  Future<List<String>> published() async => [...live.keys];
}

Post post(int id, {String ext = 'jpg'}) => Post(
  sourceId: 'rule34',
  id: id,
  previewUrl: 'https://img.test/p/$id.jpg',
  sampleUrl: 'https://img.test/s/$id.jpg',
  fileUrl: 'https://img.test/o/$id.$ext',
  width: 10,
  height: 20,
  rating: Rating.general,
  score: 0,
  tags: const {},
  fileExt: ext,
);

void main() {
  late FakePublisher publisher;
  late LibraryStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    publisher = FakePublisher();
    store = await LibraryStore.load(publisher: publisher);
  });

  LibraryFolder share(LibraryFolder f) {
    final shared = f.copyWith(shared: true);
    store.updateFavoriteFolder(shared);
    return shared;
  }

  test('sharing a folder publishes its posts for other apps', () async {
    final folder = store.createFavoriteFolder('wallpapers', 'calm');
    store.saveFavorite(post(1), folder.id);
    store.saveFavorite(post(2, ext: 'mp4'), folder.id);
    store.saveFavorite(post(3), null); // not in the folder
    await store.sharingSettled;
    expect(publisher.live, isEmpty);

    share(folder);
    await store.sharingSettled;
    final c = publisher.live[folder.id]!;
    expect(c.owner, 'browser');
    expect(c.ref, 'sagittarix://browser/${folder.id}');
    expect(c.name, 'wallpapers');
    expect(c.description, 'calm');
    expect(
      {for (final i in c.items) i.url: i.isVideo},
      {'https://img.test/o/2.mp4': true, 'https://img.test/o/1.jpg': false},
    );
    expect(c.coverUrl, isNotNull);
  });

  test('changes are republished, unchanged folders are not', () async {
    final folder = share(store.createFavoriteFolder('f', ''));
    await store.sharingSettled;
    publisher.log.clear();

    store.saveFavorite(post(1), folder.id);
    await store.sharingSettled;
    expect(publisher.live[folder.id]!.items, hasLength(1));
    expect(publisher.log, ['publish ${folder.id}']);

    // A change elsewhere does not rewrite the shared snapshot.
    store.saveFavorite(post(9), null);
    await store.sharingSettled;
    expect(publisher.log, ['publish ${folder.id}']);
  });

  test('unsharing or deleting a folder withdraws it', () async {
    final a = share(store.createFavoriteFolder('a', ''));
    final b = share(store.createFavoriteFolder('b', ''));
    await store.sharingSettled;
    expect(publisher.live.keys, unorderedEquals([a.id, b.id]));

    store.updateFavoriteFolder(a.copyWith(shared: false));
    store.deleteFavoriteFolder(b.id);
    await store.sharingSettled;
    expect(publisher.live, isEmpty);
  });

  test('ugoira zips are left out (neither picture nor video)', () async {
    final folder = share(store.createFavoriteFolder('f', ''));
    store.saveFavorite(post(1, ext: 'zip'), folder.id);
    store.saveFavorite(post(2), folder.id);
    await store.sharingSettled;
    expect(publisher.live[folder.id]!.items.single.id, 'rule34:2');
  });

  test('start-up withdraws folders that are no longer shared', () async {
    publisher.live['stale'] = SharedCollection(
      owner: 'browser',
      ownerName: 'sagitt.browser',
      id: 'stale',
      name: 'old',
      items: const [],
      updatedAt: DateTime(2026),
    );
    final folder = store.createFavoriteFolder('kept', '');
    store.updateFavoriteFolder(folder.copyWith(shared: true));
    await store.sharingSettled;

    await store.startSharing();
    expect(publisher.live.keys, [folder.id]);
  });

  test('the shared flag is saved', () async {
    final folder = share(store.createFavoriteFolder('f', ''));
    final prefs = await SharedPreferences.getInstance();
    SharedPreferences.setMockInitialValues({
      'sagitt_browser_state_v1': prefs.getString('sagitt_browser_state_v1')!,
    });
    final again = await LibraryStore.load();
    expect(again.favoriteFolder(folder.id)!.shared, isTrue);
  });
}
