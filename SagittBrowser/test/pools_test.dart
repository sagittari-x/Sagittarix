import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sagitt_browser/api/booru_client.dart';
import 'package:sagitt_browser/data/post_sort.dart';
import 'package:sagitt_browser/models/booru_source.dart';

void main() {
  final danbooru = BooruSource.builtIns.firstWhere((s) => s.id == 'danbooru');
  final rule34 = BooruSource.builtIns.firstWhere((s) => s.id == 'rule34');

  setUp(BooruClient.clearCache);

  test('Danbooru lists pools by name or by post', () async {
    final asked = <Uri>[];
    BooruClient.sharedClient = MockClient((req) async {
      asked.add(req.url);
      return http.Response(
        jsonEncode([
          {
            'id': 7,
            'name': 'sissy_training_comic',
            'post_count': 24,
            'category': 'series',
          },
          {'id': 8, 'name': 'cages', 'post_count': 3, 'category': 'collection'},
        ]),
        200,
      );
    });
    final client = BooruClient.of(danbooru, const SourceCredentials());
    expect(client.hasPools, isTrue);
    final pools = await client.pools(name: 'sissy training');
    expect(pools.first.name, 'sissy training comic');
    expect(pools.first.isSeries, isTrue);
    expect(pools.last.isSeries, isFalse);
    expect(
      asked.single.queryParameters['search[name_matches]'],
      '*sissy_training*',
    );
    expect(client.poolQuery(pools.first), 'ordpool:7');

    asked.clear();
    await client.pools(postId: 123);
    expect(asked.single.queryParameters['search[post_ids_include_all]'], '123');
  });

  test('Gelbooru sites have no pool API', () async {
    final client = BooruClient.of(rule34, const SourceCredentials());
    expect(client.hasPools, isFalse);
    expect(await client.pools(name: 'x'), isEmpty);
  });

  test('a pool keeps its own order', () {
    expect(
      sortedQuery('ordpool:7', PostSort.random, BooruEngine.danbooru),
      'ordpool:7',
    );
  });
}
