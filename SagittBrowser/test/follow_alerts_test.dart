import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sagitt_browser/api/booru_client.dart';
import 'package:sagitt_browser/data/follow_alerts.dart';
import 'package:sagitt_browser/data/library_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<int> ids;
  late List<(String, String)> shown;
  late LibraryStore store;
  late FollowAlerts alerts;
  late DateTime now;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    BooruClient.clearCache();
    ids = [5, 4];
    shown = [];
    now = DateTime(2026, 11, 20, 12);
    BooruClient.sharedClient = MockClient(
      (req) async => http.Response(
        jsonEncode([
          for (final id in ids) {'id': id, 'file_url': 'https://x/$id.jpg'},
        ]),
        200,
      ),
    );
    store = await LibraryStore.load();
    store.follow('chastity_cage', 'danbooru');
    store.markSeen(store.followOf('chastity_cage', 'danbooru')!, 3);
    alerts = FollowAlerts(
      store,
      sink: (t, b) async => shown.add((t, b)),
      clock: () => now,
    )..inFront = false;
  });

  tearDown(() => alerts.dispose());

  test('a refused permission turns the setting off again', () async {
    var asked = 0;
    final refusing = FollowAlerts(
      store,
      sink: (t, b) async {},
      ask: () async {
        asked++;
        return false;
      },
    );
    addTearDown(refusing.dispose);
    store.follow('cat', 'danbooru');
    store.newPostAlerts = true;
    refusing.start();
    await pumpEventQueue();
    expect(store.newPostAlerts, isFalse);
    expect(store.alertsRefused, isTrue);
    store.newPostAlerts = true;
    await pumpEventQueue();
    expect(asked, 2);
  });

  test('nothing is checked while the setting is off', () async {
    alerts.start();
    await alerts.check();
    expect(shown, isEmpty);
  });

  test('new posts are announced once, and again when more come', () async {
    store.newPostAlerts = true;
    alerts.start();
    await alerts.check();
    expect(shown, [('2 new posts', '2 in chastity_cage')]);

    BooruClient.clearCache();
    await alerts.check();
    expect(shown, hasLength(1));

    // Only what came since the last notification, once the gap has passed.
    ids = [7, 6, 5, 4];
    now = now.add(const Duration(minutes: 30));
    BooruClient.clearCache();
    await alerts.check();
    expect(shown.last, ('2 new posts', '2 in chastity_cage'));
  });

  test('no notification sooner than the chosen gap; the news waits', () async {
    store
      ..newPostAlerts = true
      ..alertMinutes = 60;
    alerts.start();
    await alerts.check();
    expect(shown, hasLength(1));

    ids = [6, 5, 4];
    now = now.add(const Duration(minutes: 20));
    BooruClient.clearCache();
    await alerts.check();
    expect(shown, hasLength(1));

    now = now.add(const Duration(minutes: 40));
    BooruClient.clearCache();
    await alerts.check();
    expect(shown.last, ('1 new post', '1 in chastity_cage'));
  });

  test('posts the user already opened are not announced', () async {
    store.newPostAlerts = true;
    store.markSeen(store.followOf('chastity_cage', 'danbooru')!, 5);
    alerts.start();
    await alerts.check();
    expect(shown, isEmpty);
  });

  test('nothing is shown while the app is in front', () async {
    store.newPostAlerts = true;
    alerts
      ..start()
      ..inFront = true;
    await alerts.check();
    expect(shown, isEmpty);
  });
}
