import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_browser/data/folder_feed.dart';
import 'package:sagitt_browser/data/library_store.dart';
import 'package:sagitt_browser/models/post.dart';
import 'package:shared_preferences/shared_preferences.dart';

Post post(int id, {String source = 'danbooru'}) => Post(
  sourceId: source,
  id: id,
  previewUrl: '',
  sampleUrl: '',
  fileUrl: '',
  width: 1,
  height: 1,
  rating: Rating.general,
  score: 0,
  tags: const {},
  fileExt: 'jpg',
);

/// A tag whose posts are [ids] (newest first), served [perPage] at a time.
TagPageLoader pages(List<int> ids, {int perPage = 3, List<int>? calls}) =>
    (page) async {
      calls?.add(page);
      final start = (page - 1) * perPage;
      if (start >= ids.length) return [];
      return [for (final id in ids.skip(start).take(perPage)) post(id)];
    };

void main() {
  group('FolderFeed', () {
    test('merges tags newest first and shows shared posts once', () async {
      final feed = FolderFeed({
        'femboy': pages([20, 15, 12, 9, 4]),
        'chastity_cage': pages([18, 15, 10, 4, 1]),
      });
      final out = <int>[];
      while (feed.hasMore) {
        out.addAll((await feed.next(4)).map((p) => p.id));
      }
      expect(out, [20, 18, 15, 12, 10, 9, 4, 1]);
    });

    test('pages through every tag only as far as needed', () async {
      final calls = <int>[];
      final feed = FolderFeed({
        'a': pages([30, 29, 28, 27, 26, 25], calls: calls),
        'b': pages([5, 4, 3], calls: calls),
      });
      final first = await feed.next(3);
      expect(first.map((p) => p.id), [30, 29, 28]);
      // b's single page was enough to know 30..28 come first.
      expect(calls, [1, 1]);
    });

    test('a failing tag does not stop the others', () async {
      final feed = FolderFeed({
        'ok': pages([3, 2, 1]),
        'broken': (_) async => throw Exception('rate limited'),
      });
      final out = await feed.next(10);
      expect(out.map((p) => p.id), [3, 2, 1]);
      expect(feed.errors.keys, ['broken']);
      expect(feed.hasMore, isFalse);
    });

    test('keeps the first page of each tag for "mark as seen"', () async {
      final feed = FolderFeed({
        'a': pages([9, 8, 7, 6]),
        'b': pages([5]),
      });
      await feed.next(2);
      expect(feed.firstPages['a']!.map((p) => p.id), [9, 8, 7]);
      expect(feed.firstPages['b']!.map((p) => p.id), [5]);
    });
  });

  group('LibraryStore folders', () {
    late LibraryStore store;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      store = await LibraryStore.load();
    });

    test('follow folders hold tags; unfiled tags stay in Following', () {
      final folder = store.createFollowFolder('femboy', 'my feed');
      store.follow('femboy', 'danbooru', folderId: folder.id);
      store.follow('malesub', 'danbooru', folderId: folder.id);
      store.follow('some_artist', 'danbooru');

      expect(store.followedIn(folder.id).map((f) => f.tag), [
        'femboy',
        'malesub',
      ]);
      expect(store.unfiledFollowed.map((f) => f.tag), ['some_artist']);

      // An artist can be added to a folder later and stays followed.
      final artist = store.followOf('some_artist', 'danbooru')!;
      store.follow(artist.tag, artist.sourceId, folderId: folder.id);
      expect(store.unfiledFollowed, isEmpty);

      store.removeFromFollowFolder(
        store.followOf('malesub', 'danbooru')!,
        folder.id,
      );
      expect(store.unfiledFollowed.map((f) => f.tag), ['malesub']);
    });

    test('deleting a follow folder keeps its tags followed', () {
      final a = store.createFollowFolder('a', '');
      final b = store.createFollowFolder('b', '');
      store.follow('x', 'danbooru', folderId: a.id);
      store.follow('y', 'danbooru', folderId: a.id);
      store.follow('y', 'danbooru', folderId: b.id);

      store.deleteFollowFolder(a.id);
      expect(store.followFolders.map((f) => f.name), ['b']);
      expect(store.isFollowing('x', 'danbooru'), isTrue);
      expect(store.unfiledFollowed.map((f) => f.tag), ['x']);
      expect(store.followedIn(b.id).map((f) => f.tag), ['y']);
    });

    test('favorites go into folders, move, and survive folder deletion', () {
      final folder = store.createFavoriteFolder('wallpapers', '');
      store.saveFavorite(post(1), folder.id);
      store.saveFavorite(post(2), null);
      expect(store.favoritesIn(folder.id).map((f) => f.post.id), [1]);
      expect(store.favoritesIn(null).map((f) => f.post.id), [2]);

      store.saveFavorite(post(2), folder.id);
      expect(store.favoritesIn(folder.id).length, 2);

      store.deleteFavoriteFolder(folder.id);
      expect(store.favorites.length, 2);
      expect(store.favoritesIn(null).length, 2);
    });

    test('deleting a favorites folder can remove its posts too', () {
      final folder = store.createFavoriteFolder('wallpapers', '');
      final other = store.createFavoriteFolder('other', '');
      store.saveFavorite(post(1), folder.id);
      store.saveFavorite(post(2), other.id);
      store.saveFavorite(post(3), null);

      store.deleteFavoriteFolder(folder.id, removePosts: true);

      expect(store.favoriteFolder(folder.id), isNull);
      expect(store.isFavorite(post(1)), isFalse);
      expect(store.favoritesIn(other.id).map((f) => f.post.id), [2]);
      expect(store.favoritesIn(null).map((f) => f.post.id), [3]);
    });

    test('cover is the chosen post, else the newest in the folder', () async {
      final folder = store.createFavoriteFolder('f', '');
      store.saveFavorite(post(1), folder.id);
      await Future<void>.delayed(const Duration(milliseconds: 2));
      store.saveFavorite(post(2), folder.id);
      expect(store.favoriteCover(store.favoriteFolder(folder.id)!)!.id, 2);

      store.updateFavoriteFolder(
        store.favoriteFolder(folder.id)!.copyWith(coverKey: () => post(1).key),
      );
      expect(store.favoriteCover(store.favoriteFolder(folder.id)!)!.id, 1);

      // A cover that left the folder falls back to the newest post.
      store.saveFavorite(post(1), null);
      expect(store.favoriteCover(store.favoriteFolder(folder.id)!)!.id, 2);
    });

    test('folders are saved and read back', () async {
      final ff = store.createFollowFolder('feed', 'desc');
      store.follow('femboy', 'danbooru', folderId: ff.id);
      final fav = store.createFavoriteFolder('best', '');
      store.saveFavorite(post(7), fav.id);

      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('sagitt_browser_state_v1')!;
      SharedPreferences.setMockInitialValues({
        'sagitt_browser_state_v1': saved,
      });
      final again = await LibraryStore.load();

      expect(again.followFolders.single.description, 'desc');
      expect(again.followedIn(ff.id).single.tag, 'femboy');
      expect(again.favoritesIn(fav.id).single.post.id, 7);
      expect(jsonDecode(saved)['version'], 1);
    });

    test('a following folder keeps its chosen cover post', () async {
      final folder = store.createFollowFolder('feed', '');
      store.updateFollowFolder(folder.copyWith(coverPost: () => post(42)));

      final prefs = await SharedPreferences.getInstance();
      SharedPreferences.setMockInitialValues({
        'sagitt_browser_state_v1': prefs.getString('sagitt_browser_state_v1')!,
      });
      final again = await LibraryStore.load();
      expect(again.followFolder(folder.id)!.coverPost!.id, 42);

      again.updateFollowFolder(
        again.followFolder(folder.id)!.copyWith(coverPost: () => null),
      );
      expect(again.followFolder(folder.id)!.coverPost, isNull);
    });

    test('old saves without folders still load', () async {
      SharedPreferences.setMockInitialValues({
        'sagitt_browser_state_v1': jsonEncode({
          'version': 1,
          'favorites': [
            {'post': post(3).toJson(), 'addedAt': '2026-01-01T00:00:00Z'},
          ],
          'followed': [
            {'tag': 'old', 'sourceId': 'danbooru', 'lastSeenId': 5},
          ],
        }),
      });
      final old = await LibraryStore.load();
      expect(old.favoritesIn(null).single.post.id, 3);
      expect(old.unfiledFollowed.single.tag, 'old');
      expect(old.followFolders, isEmpty);
    });
  });
}
