import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sagitt_browser/api/booru_client.dart';
import 'package:sagitt_browser/data/folder_feed.dart';
import 'package:sagitt_browser/data/library_store.dart';
import 'package:sagitt_browser/models/booru_source.dart';
import 'package:sagitt_browser/models/post.dart';
import 'package:sagitt_browser/screens/settings_screen.dart';
import 'package:sagittarix_core/sagittarix_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _now = DateTime.utc(2026, 11, 18);
DateTime _ago(int days) => _now.subtract(Duration(days: days));
String _hash(int n) => n.toRadixString(16).padLeft(32, '0');

Post sitePost(String source, int id, {int? age, int? file, String url = ''}) =>
    Post(
      sourceId: source,
      id: id,
      previewUrl: '',
      sampleUrl: '',
      fileUrl: url,
      width: 1,
      height: 1,
      rating: Rating.general,
      score: 0,
      tags: const {},
      fileExt: 'jpg',
      createdAt: age == null ? null : _ago(age),
      md5: file == null ? null : _hash(file),
    );

TagPageLoader onePage(List<Post> posts) =>
    (page) async => page == 1 ? posts : [];

Future<List<String>> readAll(FolderFeed feed) async {
  while (feed.hasMore) {
    await feed.next(2);
  }
  return [for (final p in feed.posts) p.key];
}

void main() {
  group('FolderFeed with several sources', () {
    test('shows a file once and keeps unrelated posts', () async {
      final feed = FolderFeed({
        'danbooru:t': onePage([
          sitePost('danbooru', 20, age: 1, file: 1),
          sitePost('danbooru', 19, age: 3, file: 2),
        ]),
        'safebooru:t': onePage([sitePost('safebooru', 7, age: 2, file: 1)]),
      });
      expect(await readAll(feed), ['danbooru:20', 'danbooru:19']);
    });

    test('the same number on two sites is not a duplicate', () async {
      final feed = FolderFeed({
        'a:t': onePage([sitePost('a', 5, age: 1, file: 1)]),
        'b:t': onePage([sitePost('b', 5, age: 2, file: 2)]),
      });
      expect(await readAll(feed), ['a:5', 'b:5']);
    });

    test('the main source replaces a copy already shown, in place', () async {
      final feed = FolderFeed({
        'danbooru:t': onePage([
          sitePost('danbooru', 20, age: 1, file: 1),
          sitePost('danbooru', 19, age: 3, file: 2),
        ]),
        'rule34:t': onePage([sitePost('rule34', 9, age: 2, file: 1)]),
      }, preferredSourceId: 'rule34');
      expect(await readAll(feed), ['rule34:9', 'danbooru:19']);
    });

    test('the main source keeps its copy when another comes later', () async {
      final feed = FolderFeed({
        'rule34:t': onePage([sitePost('rule34', 9, age: 1, file: 1)]),
        'danbooru:t': onePage([sitePost('danbooru', 20, age: 2, file: 1)]),
      }, preferredSourceId: 'rule34');
      expect(await readAll(feed), ['rule34:9']);
    });

    test('a source without dates alternates instead of going first', () async {
      final feed = FolderFeed({
        'undated:t': onePage([
          for (var i = 0; i < 3; i++) sitePost('undated', 900 - i),
        ]),
        'dated:t': onePage([
          for (var i = 0; i < 3; i++) sitePost('dated', 10 - i, age: i),
        ]),
      });
      expect(await readAll(feed), [
        'dated:10',
        'undated:900',
        'dated:9',
        'undated:899',
        'dated:8',
        'undated:898',
      ]);
    });
  });

  group('Post', () {
    test('finds the file hash in the report or the file name', () {
      expect(sitePost('a', 1, file: 255).contentHash, _hash(255));
      final name = 'ABCDEF${'0' * 26}';
      expect(
        sitePost('a', 1, url: 'https://x/images/12/$name.jpg?1').contentHash,
        name.toLowerCase(),
      );
      expect(sitePost('a', 1, url: 'https://x/1.jpg').contentHash, isNull);
      expect(sitePost('a', 1, url: 'https://x/1.jpg').contentKey, 'a:1');
    });

    test('keeps the hash when saved and when tags change', () {
      final post = sitePost('a', 1, file: 7);
      expect(Post.fromJson(post.toJson()).md5, _hash(7));
      expect(post.withTags(const {}).md5, _hash(7));
    });
  });

  group('Gelbooru-style responses', () {
    const source = BooruSource(
      id: 'site',
      name: 'Site',
      engine: BooruEngine.gelbooru,
      baseUrl: 'https://multi-source.test',
    );

    Future<Post> parse(Map<String, Object?> fields) async {
      BooruClient.clearCache();
      final client = BooruClient.of(
        source,
        const SourceCredentials(),
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'post': [
                {'id': 1, 'file_url': 'https://x/a.jpg', ...fields},
              ],
            }),
            200,
          ),
        ),
      );
      return (await client.search('a')).single;
    }

    test('reads the long date format, in UTC', () async {
      final post = await parse({
        'created_at': 'Tue Nov 17 12:34:56 -0600 2026',
        'change': 1,
      });
      expect(post.createdAt, DateTime.utc(2026, 11, 17, 18, 34, 56));
    });

    test('falls back to the last change and reads the hash', () async {
      final post = await parse({'change': '1795011052', 'hash': _hash(3)});
      expect(
        post.createdAt,
        DateTime.fromMillisecondsSinceEpoch(1795011052000, isUtc: true),
      );
      expect(post.contentHash, _hash(3));
    });
  });

  group('LibraryStore sources', () {
    late LibraryStore store;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      store = await LibraryStore.load();
    });

    const custom = BooruSource(
      id: 'custom_1',
      name: 'My site',
      engine: BooruEngine.gelbooru,
      baseUrl: 'https://www.mysite.test',
    );

    test('the main service is Rule34 and is remembered', () async {
      expect(store.primarySource.id, 'rule34');
      store.primarySource = store.sourceById('danbooru');
      final again = await LibraryStore.load();
      expect(again.primarySource.id, 'danbooru');
    });

    test('a removed main service falls back to Rule34', () {
      store.addCustomSource(custom);
      store.primarySource = custom;
      store.removeCustomSource(custom.id);
      expect(store.primarySource.id, 'rule34');
    });

    test('recognizes a site that is already configured', () {
      store.addCustomSource(custom);
      expect(store.sourceAtAddress('https://mysite.test')?.id, custom.id);
      expect(store.sourceAtAddress('https://RULE34.xxx')?.id, 'rule34');
      expect(
        store.sourceAtAddress('https://new.test', 'https://api.rule34.xxx')?.id,
        'rule34',
      );
      expect(store.sourceAtAddress('https://new.test'), isNull);
    });

    test('a removed source is never replaced by another site', () async {
      store.addCustomSource(custom);
      store.removeCustomSource(custom.id);
      final source = store.sourceById(custom.id);
      expect(source.available, isFalse);
      expect(source.name, 'Removed source');
      await expectLater(
        store.clientFor(source).search('tag'),
        throwsA(isA<BooruException>()),
      );
    });

    test('the folder preview is newest first, each file once', () {
      final folder = store.createFollowFolder('mix', '');
      store.follow('t', 'danbooru', folderId: folder.id);
      store.follow('t', 'rule34', folderId: folder.id);
      store.followedPreview['danbooru:t'] = [
        sitePost('danbooru', 1000, age: 5, file: 1),
        sitePost('danbooru', 999, age: 9, file: 2),
      ];
      store.followedPreview['rule34:t'] = [
        sitePost('rule34', 10, age: 1, file: 3),
        sitePost('rule34', 9, age: 7, file: 1),
      ];
      expect(store.folderPreview(folder.id).map((p) => p.key), [
        'rule34:10',
        'rule34:9',
        'danbooru:999',
      ]);
    });
  });

  testWidgets('Settings change the main service', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = await LibraryStore.load();
    store.animations = false;
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      LibraryScope(
        store: store,
        child: MaterialApp(
          theme: buildSagittarixTheme(store.accent),
          home: const Scaffold(body: SettingsScreen()),
        ),
      ),
    );
    Future<void> frames() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    await frames();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await frames();
    await tester.tap(find.text('Danbooru').last);
    await frames();
    expect(store.primarySource.id, 'danbooru');
    expect(tester.takeException(), isNull);
  });
}
