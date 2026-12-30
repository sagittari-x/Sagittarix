import '../models/post.dart';
import 'booru_client.dart';

/// API Danbooru: https://danbooru.donmai.us/wiki_pages/help:api
class DanbooruClient extends BooruClient {
  DanbooruClient(super.source, super.credentials, {super.client});

  Map<String, String> get _auth => credentials.isSet
      ? {'login': credentials.user, 'api_key': credentials.apiKey}
      : const {};

  @override
  Future<SearchPage> searchPage(
    String tags, {
    int page = 1,
    int limit = 40,
    CancelToken? cancel,
    bool background = false,
  }) async {
    final uri = Uri.parse('${source.api}/posts.json').replace(
      queryParameters: {
        'tags': tags.trim(),
        'page': '$page',
        'limit': '$limit',
        ..._auth,
      },
    );
    final data = await getJson(uri, cancel: cancel, background: background);
    if (data is Map) {
      throw BooruException(
        '${source.name}: ${data['message'] ?? 'search failed'}',
      );
    }
    if (data is! List) return const SearchPage([], 0);
    return SearchPage([
      for (final raw in data)
        if (raw is Map<String, dynamic>) ?_parse(raw),
    ], data.length);
  }

  Post? _parse(Map<String, dynamic> j) {
    final file = j['file_url'] as String?;
    if (file == null || file.isEmpty) return null; // deleted / restricted
    final ext = (j['file_ext'] as String?) ?? '';
    final large = (j['large_file_url'] as String?) ?? file;
    return Post(
      sourceId: source.id,
      id: (j['id'] as num).toInt(),
      previewUrl: _bestThumb(j) ?? (j['preview_file_url'] as String? ?? large),
      // For videos "large" may be the video itself – previews use the thumbnail.
      sampleUrl: large,
      fileUrl: file,
      width: (j['image_width'] as num?)?.toInt() ?? 0,
      height: (j['image_height'] as num?)?.toInt() ?? 0,
      rating: switch (j['rating']) {
        'g' => Rating.general,
        's' => Rating.sensitive,
        'q' => Rating.questionable,
        _ => Rating.explicit,
      },
      score: (j['score'] as num?)?.toInt() ?? 0,
      fileExt: ext,
      sourceLink: (j['source'] as String?)?.isNotEmpty == true
          ? j['source'] as String
          : null,
      createdAt: DateTime.tryParse(j['created_at'] as String? ?? ''),
      md5: j['md5'] as String?,
      tags: {
        TagCategory.artist: splitTags(j['tag_string_artist'] as String?),
        TagCategory.copyright: splitTags(j['tag_string_copyright'] as String?),
        TagCategory.character: splitTags(j['tag_string_character'] as String?),
        TagCategory.general: splitTags(j['tag_string_general'] as String?),
        TagCategory.meta: splitTags(j['tag_string_meta'] as String?),
      },
    );
  }

  /// 360px thumbnail (sharper in the grid than the default 180px).
  String? _bestThumb(Map<String, dynamic> j) {
    final variants = (j['media_asset'] as Map?)?['variants'];
    if (variants is! List) return null;
    String? pick(String type) {
      for (final v in variants) {
        if (v is Map && v['type'] == type) return v['url'] as String?;
      }
      return null;
    }

    return pick('360x360') ?? pick('720x720') ?? pick('180x180');
  }

  @override
  bool get hasPools => true;

  @override
  Future<List<BooruPool>> pools({
    String name = '',
    int? postId,
    int page = 1,
    CancelToken? cancel,
  }) async {
    final words = name.trim().replaceAll(RegExp(r'\s+'), '_');
    final uri = Uri.parse('${source.api}/pools.json').replace(
      queryParameters: {
        if (words.isNotEmpty) 'search[name_matches]': '*$words*',
        if (postId != null) 'search[post_ids_include_all]': '$postId',
        'search[order]': 'post_count',
        'search[is_deleted]': 'false',
        'page': '$page',
        'limit': '40',
        ..._auth,
      },
    );
    final data = await getJson(uri, cancel: cancel);
    if (data is Map) {
      throw BooruException(
        '${source.name}: ${data['message'] ?? 'pool search failed'}',
      );
    }
    if (data is! List) return const [];
    return [
      for (final j in data)
        if (j is Map && j['id'] is num)
          BooruPool(
            id: (j['id'] as num).toInt(),
            name: '${j['name'] ?? 'Pool'}'.replaceAll('_', ' '),
            postCount: (j['post_count'] as num?)?.toInt() ?? 0,
            isSeries: j['category'] == 'series',
            description: '${j['description'] ?? ''}',
          ),
    ];
  }

  @override
  Future<int?> count(String tags, {CancelToken? cancel}) async {
    try {
      final uri = Uri.parse('${source.api}/counts/posts.json')
          .replace(queryParameters: {'tags': tags.trim(), ..._auth});
      final data = await getJson(uri, cancel: cancel);
      final n = (data is Map ? data['counts'] : null)?['posts'];
      return n is num ? n.toInt() : null;
    } on BooruException {
      return null;
    }
  }

  @override
  Future<List<TagSuggestion>> autocomplete(String query) async {
    if (query.isEmpty) return const [];
    final uri = Uri.parse('${source.api}/autocomplete.json').replace(
      queryParameters: {
        'search[query]': query,
        'search[type]': 'tag_query',
        'limit': '10',
      },
    );
    final data = await getJson(uri);
    if (data is! List) return const [];
    return [
      for (final s in data)
        if (s is Map && s['value'] is String)
          TagSuggestion(
            s['value'] as String,
            count: (s['post_count'] as num?)?.toInt(),
            category: TagCategory.fromDanbooru(
              (s['category'] as num?)?.toInt(),
            ),
          ),
    ];
  }
}
