import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_browser/data/related_queries.dart';
import 'package:sagitt_browser/models/booru_source.dart';
import 'package:sagitt_browser/models/post.dart';

Post tagged(Map<TagCategory, List<String>> tags) => Post(
  sourceId: 'rule34',
  id: 1,
  previewUrl: '',
  sampleUrl: '',
  fileUrl: '',
  width: 1,
  height: 1,
  rating: Rating.explicit,
  score: 0,
  tags: tags,
  fileExt: 'jpg',
);

void main() {
  final p = tagged({
    TagCategory.artist: ['zonkpunch'],
    TagCategory.character: ['astolfo', 'felix_argyle'],
    TagCategory.copyright: ['fate/grand_order'],
    TagCategory.general: [
      'absurdres',
      'anal',
      'chastity_cage',
      'femboy',
      'thighhighs',
      'trap',
    ],
  });

  test('artist, characters, series and main tags', () {
    final q = relatedQueries(p, BooruEngine.gelbooru);
    expect(q.map((r) => r.query), [
      'zonkpunch',
      'astolfo',
      'felix_argyle',
      'astolfo felix_argyle',
      'fate/grand_order',
      'anal chastity_cage femboy thighhighs',
    ]);
    expect(q.first.label, 'More by zonkpunch');
  });

  test('Danbooru gets two tags for similar posts', () {
    final q = relatedQueries(p, BooruEngine.danbooru);
    expect(q.last.query, 'anal chastity_cage');
  });

  test('blocked tags never become a search', () {
    final q = relatedQueries(
      tagged({
        TagCategory.general: ['loli', 'anal', 'solo'],
      }),
      BooruEngine.gelbooru,
    );
    expect(q.single.query, 'anal solo');
  });
}
