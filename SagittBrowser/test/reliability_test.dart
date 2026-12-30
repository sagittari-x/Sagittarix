import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sagitt_browser/api/booru_client.dart';
import 'package:sagitt_browser/data/folder_feed.dart';
import 'package:sagitt_browser/data/library_store.dart';
import 'package:sagitt_browser/models/booru_source.dart';
import 'package:sagitt_browser/models/post.dart';
import 'package:sagitt_browser/screens/post_viewer.dart';
import 'package:sagittarix_core/sagittarix_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'folders_test.dart' show post;

class MemoryVault implements CredentialVault {
  MemoryVault([this.value]);

  String? value;
  bool failReads = false;
  bool failWrites = false;

  @override
  Future<String?> read() async {
    if (failReads) throw StateError('locked');
    return value;
  }

  @override
  Future<void> write(String v) async {
    if (failWrites) throw StateError('locked');
    value = v;
  }

  @override
  Future<void> clear() async => value = null;
}

const _danbooru = BooruSource(
  id: 'danbooru',
  name: 'Danbooru',
  engine: BooruEngine.danbooru,
  baseUrl: 'https://reliability.test',
);

http.Response _posts(Iterable<Map<String, Object?>> posts) =>
    http.Response(jsonEncode(posts.toList()), 200);

Map<String, Object?> _usable(int id) => {
  'id': id,
  'file_url': 'https://x/$id.jpg',
};

Map<String, dynamic>? _savedState() {
  final raw = SharedPreferencesRaw.state;
  return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
}

abstract final class SharedPreferencesRaw {
  static SharedPreferences? prefs;
  static String? get state => prefs!.getString('sagitt_browser_state_v1');
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    SharedPreferencesRaw.prefs = await SharedPreferences.getInstance();
    BooruClient.clearCache();
    RequestThrottle.reset();
  });

  group('account details', () {
    test('never appear in a connection error', () async {
      final client = BooruClient.of(
        _danbooru,
        const SourceCredentials(user: 'me', apiKey: 'SECRET'),
        client: MockClient(
          (r) async => throw http.ClientException('refused', r.url),
        ),
      );
      await expectLater(
        client.search('a'),
        throwsA(
          isA<BooruException>().having(
            (e) => '$e',
            'text',
            allOf(contains('refused'), isNot(contains('SECRET'))),
          ),
        ),
      );
    });

    test('are masked in any text', () {
      expect(
        redactCredentials('x?login=me&api_key=SECRET&user_id=1&tags=a'),
        'x?login=***&api_key=***&user_id=***&tags=a',
      );
    });
  });

  group('API key vault', () {
    const keys = SourceCredentials(user: 'me', apiKey: 'SECRET');

    test('moves saved keys out of the plain data', () async {
      final before = await LibraryStore.load();
      before.setCredentials('danbooru', keys);
      expect(SharedPreferencesRaw.state, contains('SECRET'));

      final vault = MemoryVault();
      final store = await LibraryStore.load(vault: vault);

      expect(store.credentialsFor('danbooru').apiKey, 'SECRET');
      expect(vault.value, contains('SECRET'));
      expect(SharedPreferencesRaw.state, isNot(contains('SECRET')));
    });

    test('new keys go to the vault and come back', () async {
      final vault = MemoryVault();
      final store = await LibraryStore.load(vault: vault);
      store.setCredentials('danbooru', keys);
      await store.credentialsSettled;

      expect(SharedPreferencesRaw.state, isNot(contains('SECRET')));
      final again = await LibraryStore.load(vault: vault);
      expect(again.credentialsFor('danbooru').apiKey, 'SECRET');
    });

    test('keys stay in plain data when the vault refuses them', () async {
      final vault = MemoryVault()..failWrites = true;
      final store = await LibraryStore.load(vault: vault);
      store.setCredentials('danbooru', keys);
      await store.credentialsSettled;

      expect(_savedState()!['credentials'], isNotNull);
      expect(SharedPreferencesRaw.state, contains('SECRET'));
    });

    test('plain keys survive a vault that can not be written', () async {
      final before = await LibraryStore.load();
      before.setCredentials('danbooru', keys);

      await LibraryStore.load(vault: MemoryVault()..failWrites = true);
      expect(SharedPreferencesRaw.state, contains('SECRET'));
    });
  });

  group('following', () {
    late LibraryStore store;

    setUp(() async => store = await LibraryStore.load());
    tearDown(() => BooruClient.sharedClient = http.Client());

    test('a failed refresh keeps the last known posts', () async {
      store.follow('t', 'danbooru');
      var fail = false;
      BooruClient.sharedClient = MockClient(
        (_) async => fail ? http.Response('', 500) : _posts([_usable(5)]),
      );
      await store.refreshFollowed();
      expect(store.followedPreview['danbooru:t'], hasLength(1));

      fail = true;
      BooruClient.clearCache();
      await store.refreshFollowed();
      expect(store.followedPreview['danbooru:t'], hasLength(1));
    });

    test('every tag of a long list gets refreshed', () async {
      const count = 45;
      for (var i = 0; i < count; i++) {
        store.follow('tag$i', 'danbooru');
      }
      BooruClient.sharedClient = MockClient(
        (_) async => _posts([_usable(5)]),
      );
      await store.refreshFollowed();
      expect(
        store.followedPreview.values.where((p) => p.isNotEmpty),
        hasLength(count),
      );
    }, timeout: const Timeout(Duration(minutes: 1)));

    test('hidden posts do not count as new', () {
      final folder = store.createFollowFolder('f', '');
      store.follow('t', 'danbooru', folderId: folder.id);
      final tag = store.followOf('t', 'danbooru')!;
      store.markSeen(tag, 1);
      final hidden = post(3).withTags(const {
        TagCategory.general: ['blocked'],
      });
      store.followedPreview[tag.key] = [post(2), hidden];
      store.toggleBlacklist('blocked');

      expect(store.newCount(store.followOf('t', 'danbooru')!), 1);
      expect(store.folderNewCount(folder.id), 1);
    });
  });

  test('pages without usable files do not end a tag', () async {
    final client = BooruClient.of(
      _danbooru,
      const SourceCredentials(),
      client: MockClient((r) async {
        final page = int.parse(r.url.queryParameters['page']!);
        return switch (page) {
          1 => _posts([_usable(9)]),
          2 => _posts([
            {'id': 8},
          ]),
          3 => _posts([_usable(7)]),
          _ => _posts([]),
        };
      }),
    );
    final feed = FolderFeed({'danbooru:t': tagPageLoader(client, 't')});
    final ids = <int>[];
    while (feed.hasMore) {
      ids.addAll((await feed.next(5)).map((p) => p.id));
    }
    expect(ids, [9, 7]);
  });

  test('videos the app can play are recognized', () {
    Post video(String ext, String file, [String sample = '']) => Post(
      sourceId: 's',
      id: 1,
      previewUrl: '',
      sampleUrl: sample,
      fileUrl: file,
      width: 1,
      height: 1,
      rating: Rating.general,
      score: 0,
      tags: const {},
      fileExt: ext,
    );
    expect(video('mp4', 'https://x/a.mp4?1').playableVideoUrl, isNotNull);
    expect(
      video('zip', 'https://x/a.zip', 'https://x/a.webm').playableVideoUrl,
      'https://x/a.webm',
    );
    expect(video('zip', 'https://x/a.zip').playableVideoUrl, isNull);
    expect(video('jpg', 'https://x/a.jpg').playableVideoUrl, isNull);
  });

  testWidgets('the viewer continues into the next posts', (tester) async {
    final store = await LibraryStore.load();
    store.animations = false;
    final batches = [
      [post(3), post(4)],
      <Post>[],
    ];
    var loads = 0;
    final shown = <int>[];
    await tester.pumpWidget(
      LibraryScope(
        store: store,
        child: MaterialApp(
          theme: buildSagittarixTheme(store.accent),
          home: PostViewer(
            posts: [post(1), post(2)],
            initialIndex: 0,
            source: null,
            loadMore: () async => batches[loads++],
            onPostShown: (p) => shown.add(p.id),
          ),
        ),
      ),
    );
    Future<void> frames() async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    await frames();
    expect(find.textContaining('1 of 4+'), findsOneWidget);

    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }
    await frames();

    expect(shown, [2, 3, 4]);
    expect(find.textContaining('4 of 4 ·'), findsOneWidget);
    expect(loads, 2);
    expect(tester.takeException(), isNull);
  });
}
