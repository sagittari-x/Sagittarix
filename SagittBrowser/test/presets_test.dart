import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_browser/data/library_store.dart';
import 'package:sagitt_browser/models/post.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a saved search keeps its tags and ratings and survives a restart',
      () async {
    final store = await LibraryStore.load();
    store.toggleRating(Rating.general);
    expect(store.savePreset('Latex milfs', 'latex milf'), isTrue);
    expect(store.savePreset('', 'anything'), isFalse);
    expect(store.savePreset('Nope', 'blonde loli'), isFalse);

    final again = await LibraryStore.load();
    final preset = again.presets.single;
    expect(preset.name, 'Latex milfs');
    expect(preset.query, 'latex milf');
    expect(preset.ratings.contains(Rating.general), isFalse);

    for (final r in Rating.values) {
      if (!again.ratings.contains(r)) again.toggleRating(r);
    }
    expect(again.applyPreset(preset), 'latex milf');
    expect(again.ratings, preset.ratings);
    again.removePreset('Latex milfs');
    expect(again.presets, isEmpty);
  });
}
