import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_browser/data/library_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('video settings default to the old behaviour and are kept', () async {
    SharedPreferences.setMockInitialValues({});
    final store = await LibraryStore.load();
    expect(store.videoAutoplay, isFalse);
    expect(store.videoMuted, isFalse);
    expect(store.videoLoop, isTrue);
    expect(store.videoSpeed, 1);

    store
      ..videoAutoplay = true
      ..videoMuted = true
      ..videoLoop = false
      ..videoSpeed = 1.5;
    final again = await LibraryStore.load();
    expect(again.videoAutoplay, isTrue);
    expect(again.videoMuted, isTrue);
    expect(again.videoLoop, isFalse);
    expect(again.videoSpeed, 1.5);
  });
}
