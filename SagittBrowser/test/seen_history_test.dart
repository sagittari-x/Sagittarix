import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_browser/data/library_storage.dart';
import 'package:sagitt_browser/data/seen_history.dart';
import 'package:sagitt_browser/models/post.dart';
import 'package:shared_preferences/shared_preferences.dart';

Post post(
  int id, {
  String source = 'rule34',
  String? md5,
  List<String>? tags,
}) => Post(
  sourceId: source,
  id: id,
  previewUrl: '',
  sampleUrl: '',
  fileUrl: '',
  width: 1,
  height: 1,
  rating: Rating.explicit,
  score: 0,
  tags: {TagCategory.general: tags ?? const []},
  fileExt: 'jpg',
  md5: md5,
);

void main() {
  late LibraryStorage storage;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = PrefsLibraryStorage(await SharedPreferences.getInstance());
  });

  test('viewed posts are recent first, once each, and survive a restart', () {
    final seen = SeenHistory(storage);
    seen
      ..mark(post(1))
      ..mark(post(2))
      ..mark(post(1));
    expect(seen.recent.map((p) => p.id), [1, 2]);
    expect(seen.contains(post(2)), isTrue);
    seen.flush();
    final again = SeenHistory(storage);
    expect(again.recent.map((p) => p.id), [1, 2]);
    expect(again.count, 2);
  });

  test('the same file on another site counts as seen', () {
    final seen = SeenHistory(storage)..mark(post(1, md5: 'a' * 32));
    expect(seen.contains(post(99, source: 'gelbooru', md5: 'a' * 32)), isTrue);
  });

  test('hide seen leaves seen posts out', () {
    final seen = SeenHistory(storage)..mark(post(1));
    expect(seen.shows(post(1)), isTrue);
    seen.hideSeen = true;
    expect(seen.shows(post(1)), isFalse);
    expect(seen.shows(post(2)), isTrue);
    expect(SeenHistory(storage).hideSeen, isTrue);
  });

  test('blocked posts are never kept, clear empties it', () {
    final seen = SeenHistory(storage)
      ..mark(post(1, tags: ['loli']))
      ..mark(post(2));
    expect(seen.recent.map((p) => p.id), [2]);
    seen.clear();
    expect(seen.count, 0);
    expect(SeenHistory(storage).recent, isEmpty);
  });

  test('the recent list is capped', () {
    final seen = SeenHistory(storage);
    for (var i = 0; i < SeenHistory.maxRecent + 20; i++) {
      seen.mark(post(i));
    }
    expect(seen.recent, hasLength(SeenHistory.maxRecent));
    expect(seen.count, SeenHistory.maxRecent + 20);
    seen.dispose();
  });
}
