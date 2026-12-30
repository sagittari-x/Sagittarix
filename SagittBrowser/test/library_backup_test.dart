import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_browser/data/library_store.dart';
import 'package:sagitt_browser/models/post.dart';
import 'package:shared_preferences/shared_preferences.dart';

Post post(int id, {Set<String> general = const {}}) => Post(
  sourceId: 'rule34',
  id: id,
  previewUrl: 'p$id',
  sampleUrl: 's$id',
  fileUrl: 'f$id',
  width: 1,
  height: 1,
  rating: Rating.explicit,
  score: 0,
  tags: {if (general.isNotEmpty) TagCategory.general: general.toList()},
  fileExt: 'jpg',
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a library goes out and comes back in, adding only what is missing',
      () async {
    final source = await LibraryStore.load();
    source.toggleFavorite(post(1, general: {'latex'}));
    source.toggleFavorite(post(2));
    source.toggleFollow('milf', 'rule34');
    source.toggleBlacklist('scat');
    source.savePreset('Latex', 'latex');
    final file = source.exportLibrary();
    expect(file, isNot(contains('api_key')));

    SharedPreferences.setMockInitialValues({});
    final target = await LibraryStore.load();
    target.toggleFavorite(post(2));
    expect(target.importLibrary(file), 2); // post 1 and the followed tag
    expect(target.favorites, hasLength(2));
    expect(target.isFollowing('milf', 'rule34'), isTrue);
    expect(target.isBlacklisted('scat'), isTrue);
    expect(target.presets.single.name, 'Latex');
    expect(target.importLibrary(file), 0); // nothing twice
  });

  test('an imported file cannot smuggle minors in', () async {
    SharedPreferences.setMockInitialValues({});
    final store = await LibraryStore.load();
    final file = '''
{"format":"sagittbrowser-library","version":1,
 "favorites":[],
 "followed":[{"tag":"loli","sourceId":"rule34","addedAt":"2026-11-20T00:00:00.000Z"}],
 "presets":[{"name":"x","query":"shota","ratings":[]}]}''';
    expect(store.importLibrary(file), 0);
    expect(store.isFollowing('loli', 'rule34'), isFalse);
    expect(store.presets, isEmpty);
    expect(() => store.importLibrary('{"format":"other"}'), throwsFormatException);
  });
}
