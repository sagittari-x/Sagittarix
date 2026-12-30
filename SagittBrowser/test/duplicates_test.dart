import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_browser/data/library_store.dart';
import 'package:sagitt_browser/models/post.dart';
import 'package:shared_preferences/shared_preferences.dart';

Post copy(String source, int id, {String? md5, int size = 100}) => Post(
  sourceId: source,
  id: id,
  previewUrl: '',
  sampleUrl: '',
  fileUrl: md5 == null ? '' : 'https://img.test/$md5.jpg',
  width: size,
  height: size,
  rating: Rating.explicit,
  score: 0,
  tags: const {},
  fileExt: 'jpg',
);

void main() {
  late LibraryStore store;
  final hash = 'c' * 32;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = await LibraryStore.load();
  });

  test('the same file from two sites is found by its MD5', () {
    final folder = store.createFavoriteFolder('Holes', '');
    store.saveFavorite(copy('rule34', 1, md5: hash, size: 800), null);
    store.saveFavorite(copy('gelbooru', 2, md5: hash, size: 1200), folder.id);
    store.saveFavorite(copy('danbooru', 3), null); // no hash: never a match
    expect(
      store.sameFileFavorite(copy('danbooru', 9, md5: hash))?.post.id,
      isNotNull,
    );
    final groups = store.duplicateFavorites;
    expect(groups, hasLength(1));
    expect(groups.single.first.post.id, 2, reason: 'bigger file first');
  });

  test('merging keeps the best copy and a folder one copy was in', () {
    final folder = store.createFavoriteFolder('Holes', '');
    store.saveFavorite(copy('rule34', 1, md5: hash, size: 1200), null);
    store.saveFavorite(copy('gelbooru', 2, md5: hash, size: 600), folder.id);
    expect(store.mergeAllDuplicates(), 1);
    expect(store.favorites.single.post.id, 1);
    expect(store.favorites.single.folderId, folder.id);
    expect(store.duplicateFavorites, isEmpty);
  });

  test('a chosen copy is kept', () {
    store.saveFavorite(copy('rule34', 1, md5: hash, size: 1200), null);
    store.saveFavorite(copy('gelbooru', 2, md5: hash, size: 600), null);
    final group = store.duplicateFavorites.single;
    store.keepOneOf(group, group.last);
    expect(store.favorites.single.post.id, 2);
  });
}
