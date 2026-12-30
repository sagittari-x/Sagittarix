import '../models/booru_source.dart';

/// The order search results come in.
enum PostSort {
  newest('Newest'),
  score('Top rated'),
  random('Random');

  const PostSort(this.label);
  final String label;

  /// The sort metatag for [engine]; null for the sites' own order (newest).
  String? tagFor(BooruEngine engine) => switch ((this, engine)) {
    (PostSort.newest, _) => null,
    (PostSort.score, BooruEngine.danbooru) => 'order:score',
    (PostSort.score, BooruEngine.gelbooru) => 'sort:score:desc',
    (PostSort.random, BooruEngine.danbooru) => 'order:random',
    (PostSort.random, BooruEngine.gelbooru) => 'sort:random',
  };
}

/// [query] with the sort of [sort] added, unless the query already asks for
/// an order itself (`order:…` / `sort:…`).
String sortedQuery(String query, PostSort sort, BooruEngine engine) {
  final q = query.trim();
  final tag = sort.tagFor(engine);
  if (tag == null) return q;
  final hasOwn = q
      .split(RegExp(r'\s+'))
      .any(
        (t) =>
            t.startsWith('order:') ||
            t.startsWith('sort:') ||
            // A pool keeps its own order.
            t.startsWith('ordpool:'),
      );
  if (hasOwn) return q;
  return q.isEmpty ? tag : '$q $tag';
}
