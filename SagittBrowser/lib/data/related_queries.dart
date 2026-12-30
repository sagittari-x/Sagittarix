import '../models/booru_source.dart';
import '../models/post.dart';
import 'content_block.dart';

/// One "more like this" search for a post.
class RelatedQuery {
  const RelatedQuery(this.label, this.query, this.category);

  final String label;
  final String query;

  /// What the search is built from (for the icon and colour).
  final TagCategory category;
}

/// General tags that say nothing about what is in the picture.
const _noise = {
  'highres',
  'absurdres',
  'tagme',
  'commentary',
  'commentary_request',
  'english_commentary',
  'translated',
  'translation_request',
  'artist_request',
  'source_request',
  'watermark',
  'signature',
  'web_address',
  'patreon_username',
  'sound',
  'video',
  'animated',
  'tall_image',
  'wide_image',
};

/// Searches for posts like [p]: by each artist, with its characters, from
/// its series, and with its main general tags. Danbooru without an account
/// takes 2 tags per search, so "similar" stays at 2 tags there.
List<RelatedQuery> relatedQueries(Post p, BooruEngine engine) {
  bool ok(String t) => t.isNotEmpty && !isHardBlockedTag(t);
  final out = <RelatedQuery>[];
  for (final a in p.tagsOf(TagCategory.artist).where(ok).take(3)) {
    out.add(RelatedQuery('More by $a', a, TagCategory.artist));
  }
  final characters = p.tagsOf(TagCategory.character).where(ok).toList();
  for (final c in characters.take(3)) {
    out.add(RelatedQuery('With $c', c, TagCategory.character));
  }
  if (characters.length >= 2) {
    final pair = characters.take(2).join(' ');
    out.add(RelatedQuery('Together: $pair', pair, TagCategory.character));
  }
  for (final s in p.tagsOf(TagCategory.copyright).where(ok).take(2)) {
    out.add(RelatedQuery('From $s', s, TagCategory.copyright));
  }
  final general = [
    for (final t in p.tagsOf(TagCategory.general))
      if (ok(t) && !_noise.contains(t)) t,
  ];
  final size = engine == BooruEngine.danbooru ? 2 : 4;
  if (general.length >= 2) {
    final q = general.take(size).join(' ');
    out.add(RelatedQuery('Similar: $q', q, TagCategory.general));
  }
  return out;
}
