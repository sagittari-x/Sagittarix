import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_browser/data/post_sort.dart';
import 'package:sagitt_browser/models/booru_source.dart';

void main() {
  test('each site gets its own sort tag', () {
    expect(sortedQuery('anal', PostSort.newest, BooruEngine.gelbooru), 'anal');
    expect(
      sortedQuery('anal', PostSort.score, BooruEngine.gelbooru),
      'anal sort:score:desc',
    );
    expect(
      sortedQuery('anal', PostSort.score, BooruEngine.danbooru),
      'anal order:score',
    );
    expect(
      sortedQuery('', PostSort.random, BooruEngine.gelbooru),
      'sort:random',
    );
    expect(
      sortedQuery(' ', PostSort.random, BooruEngine.danbooru),
      'order:random',
    );
  });

  test('an order written in the query wins', () {
    expect(
      sortedQuery('anal order:favcount', PostSort.random, BooruEngine.danbooru),
      'anal order:favcount',
    );
    expect(
      sortedQuery('sort:id:asc', PostSort.score, BooruEngine.gelbooru),
      'sort:id:asc',
    );
  });
}
