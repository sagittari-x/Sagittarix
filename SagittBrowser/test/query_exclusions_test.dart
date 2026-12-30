import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sagitt_browser/api/booru_client.dart';
import 'package:sagitt_browser/api/gelbooru_client.dart';
import 'package:sagitt_browser/data/library_store.dart';
import 'package:sagitt_browser/models/booru_source.dart';
import 'package:sagitt_browser/models/post.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final rule34 = BooruSource.builtIns.firstWhere((s) => s.id == 'rule34');
  final danbooru = BooruSource.builtIns.firstWhere((s) => s.id == 'danbooru');

  test('excluded tags are added once, never against what was asked', () {
    final c = GelbooruClient(
      rule34,
      const SourceCredentials(),
      exclude: ['scat', 'gore', 'femboy'],
    );
    expect(
      c.withExclusions('femboy chastity_cage'),
      'femboy chastity_cage -scat -gore',
    );
    expect(c.withExclusions('  '), '-scat -gore -femboy');
    expect(c.withExclusions('-gore'), '-gore -scat -femboy');
  });

  test('the blacklist reaches the query on rule34, not on Danbooru', () async {
    SharedPreferences.setMockInitialValues({});
    final store = await LibraryStore.load();
    store.toggleBlacklist('scat');
    final gel = store.clientFor(rule34) as GelbooruClient;
    expect(gel.exclude, containsAll(['scat', 'loli', 'shota']));

    final asked = <Uri>[];
    BooruClient.sharedClient = MockClient((req) async {
      asked.add(req.url);
      return http.Response('[]', 200);
    });
    await store.clientFor(rule34).searchPage('anal');
    expect(asked.single.queryParameters['tags'], contains('-scat'));
    asked.clear();
    await store.clientFor(danbooru).searchPage('anal');
    expect(asked.single.queryParameters['tags'], 'anal');
  });

  test('a shared folder leaves out blacklisted posts', () async {
    SharedPreferences.setMockInitialValues({});
    final store = await LibraryStore.load();
    Post p(int id, String tag) => Post(
      sourceId: 'rule34',
      id: id,
      previewUrl: 'https://cdn.test/t$id.jpg',
      sampleUrl: '',
      fileUrl: 'https://cdn.test/$id.jpg',
      width: 1,
      height: 1,
      rating: Rating.explicit,
      score: 0,
      tags: {
        TagCategory.general: [tag],
      },
      fileExt: 'jpg',
    );
    final folder = store.createFavoriteFolder('Shared', '');
    store.saveFavorite(p(1, 'anal'), folder.id);
    store.saveFavorite(p(2, 'scat'), folder.id);
    store.toggleBlacklist('scat');
    final items = store.sharedSnapshot(folder).items;
    expect(items.map((i) => i.id), ['rule34:1']);
  });
}
