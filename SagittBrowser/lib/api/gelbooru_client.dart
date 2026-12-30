import '../models/post.dart';
import 'booru_client.dart';

/// Gelbooru 0.2 API (index.php?page=dapi) – used by rule34.xxx,
/// gelbooru.com, safebooru.org and many other sites.
class GelbooruClient extends BooruClient {
  GelbooruClient(
    super.source,
    super.credentials, {
    super.client,
    this.exclude = const [],
  });

  /// Tags left out by the site itself (the blacklist), so a page comes back
  /// full instead of being thinned out after download. Gelbooru-type sites
  /// have no practical limit on the number of tags.
  final List<String> exclude;

  static const maxExcluded = 40;

  /// [tags] with `-tag` for every excluded tag it does not name itself.
  String withExclusions(String tags) {
    final query = tags.trim();
    final named = {
      for (final t in query.split(RegExp(r'\s+')))
        t.startsWith('-') ? t.substring(1) : t,
    };
    final extra = [
      for (final t in exclude.take(maxExcluded))
        if (t.isNotEmpty && !named.contains(t)) '-$t',
    ];
    return [if (query.isNotEmpty) query, ...extra].join(' ');
  }

  bool get _isGelbooruCom =>
      Uri.parse(source.api).host.endsWith('gelbooru.com');

  Map<String, String> get _auth => credentials.isSet
      ? {'user_id': credentials.user, 'api_key': credentials.apiKey}
      : const {};

  @override
  Future<SearchPage> searchPage(
    String tags, {
    int page = 1,
    int limit = 40,
    CancelToken? cancel,
    bool background = false,
  }) async {
    final uri = Uri.parse('${source.api}/index.php').replace(
      queryParameters: {
        'page': 'dapi',
        's': 'post',
        'q': 'index',
        'json': '1',
        'tags': withExclusions(tags),
        'pid': '${page - 1}',
        'limit': '$limit',
        ..._auth,
      },
    );
    final data = await getJson(uri, cancel: cancel, background: background);

    // Errors arrive as a plain JSON string, e.g. "Missing authentication".
    if (data is String) {
      final needsAuth = data.toLowerCase().contains('auth');
      throw BooruException(
        needsAuth
            ? '${source.name} requires API credentials (user_id and api_key). '
                  'Add them in Settings → Sources.'
            : '${source.name}: $data',
        needsCredentials: needsAuth,
      );
    }
    final list = switch (data) {
      List l => l,
      Map m when m['post'] is List => m['post'] as List,
      _ => const [],
    };
    return SearchPage([
      for (final raw in list)
        if (raw is Map<String, dynamic>) ?_parse(raw),
    ], list.length);
  }

  Post? _parse(Map<String, dynamic> j) {
    final file = (j['file_url'] as String?) ?? '';
    if (file.isEmpty) return null;
    final sample = (j['sample_url'] as String?)?.isNotEmpty == true
        ? j['sample_url'] as String
        : file;
    final ext = file.split('?').first.split('.').last.toLowerCase();
    final source = (j['source'] as String?) ?? '';
    final hash = j['md5'] ?? j['hash'];
    return Post(
      sourceId: this.source.id,
      id: _int(j['id']),
      previewUrl: (j['preview_url'] as String?)?.isNotEmpty == true
          ? j['preview_url'] as String
          : sample,
      sampleUrl: sample,
      fileUrl: file,
      width: _int(j['width']),
      height: _int(j['height']),
      rating: switch ((j['rating'] as String? ?? '').toLowerCase()) {
        'general' || 'safe' || 's' || 'g' => Rating.general,
        'sensitive' => Rating.sensitive,
        'questionable' || 'q' => Rating.questionable,
        _ => Rating.explicit,
      },
      score: _int(j['score']),
      fileExt: ext,
      sourceLink: source.isNotEmpty ? source : null,
      // Not every site reports the upload date; "change" is the last edit.
      createdAt: _date(j['created_at']) ?? _date(j['change']),
      md5: hash is String ? hash : null,
      // API 0.2 has no tag categories – everything goes under "general".
      tags: {TagCategory.general: splitTags(_unescape(j['tags'] as String?))},
    );
  }

  /// API 0.2 has no bulk lookup that works everywhere (`names=` is ignored by
  /// rule34.xxx), so each tag is asked for with `name=`. These are background
  /// requests: they yield to searches and stop at the first 429.
  @override
  Future<Map<String, TagCategory>> tagTypes(Iterable<String> tags) async {
    final out = <String, TagCategory>{};
    final queue = tags.toSet().toList();
    final tagRe = RegExp(r'<tag\s([^>]*)/?>');
    final typeRe = RegExp(r'\btype="(\d+)"');
    final nameRe = RegExp(r'\bname="([^"]*)"');

    Future<void> worker() async {
      while (queue.isNotEmpty) {
        final tag = queue.removeLast();
        try {
          final body = await getText(
            Uri.parse('${source.api}/index.php').replace(
              queryParameters: {
                'page': 'dapi',
                's': 'tag',
                'q': 'index',
                'name': tag,
                ..._auth,
              },
            ),
            background: true,
          );
          for (final m in tagRe.allMatches(body)) {
            final attrs = m.group(1)!;
            final name = _unescape(nameRe.firstMatch(attrs)?.group(1));
            final type = int.tryParse(typeRe.firstMatch(attrs)?.group(1) ?? '');
            if (name == tag && type != null) {
              out[tag] = TagCategory.fromDanbooru(type);
              break;
            }
          }
        } on BooruException catch (e) {
          // Leave it unresolved; it will be retried next time. When the site
          // is rate limiting, drop the rest instead of piling on.
          if (e.rateLimited) queue.clear();
        }
      }
    }

    await Future.wait([for (var i = 0; i < 2; i++) worker()]);
    return out;
  }

  @override
  Future<int?> count(String tags, {CancelToken? cancel}) async {
    // The XML variant reports the total: <posts count="123" offset="0">.
    try {
      final uri = Uri.parse('${source.api}/index.php').replace(
        queryParameters: {
          'page': 'dapi',
          's': 'post',
          'q': 'index',
          'limit': '0',
          'tags': withExclusions(tags),
          ..._auth,
        },
      );
      final body = await getText(uri, cancel: cancel);
      final m = RegExp(r'<posts[^>]*\scount="(\d+)"').firstMatch(body);
      return m == null ? null : int.tryParse(m.group(1)!);
    } on BooruException {
      return null;
    }
  }

  @override
  Future<List<TagSuggestion>> autocomplete(String query) async {
    if (query.isEmpty) return const [];
    final Uri uri = _isGelbooruCom
        ? Uri.parse('${source.api}/index.php').replace(
            queryParameters: {
              'page': 'autocomplete2',
              'term': query,
              'type': 'tag_query',
              'limit': '10',
            },
          )
        : Uri.parse('${source.api}/autocomplete.php')
              .replace(queryParameters: {'q': query});
    final dynamic data;
    try {
      data = await getJson(uri);
    } on BooruException {
      return const []; // not every site has suggestions
    }
    if (data is! List) return const [];
    final countInLabel = RegExp(r'\((\d+)\)\s*$');
    return [
      for (final s in data.take(10))
        if (s is Map && s['value'] is String)
          TagSuggestion(
            s['value'] as String,
            count: s['post_count'] != null
                ? _int(s['post_count'])
                : int.tryParse(
                    countInLabel.firstMatch('${s['label']}')?.group(1) ?? '',
                  ),
            category: switch (s['category']) {
              'artist' => TagCategory.artist,
              'copyright' => TagCategory.copyright,
              'character' => TagCategory.character,
              'metadata' => TagCategory.meta,
              _ => null,
            },
          ),
    ];
  }

  static int _int(dynamic v) => switch (v) {
    num n => n.toInt(),
    String s => int.tryParse(s) ?? 0,
    _ => 0,
  };

  static const _months = [
    'jan',
    'feb',
    'mar',
    'apr',
    'may',
    'jun',
    'jul',
    'aug',
    'sep',
    'oct',
    'nov',
    'dec',
  ];

  /// e.g. "Tue Nov 17 12:34:56 -0600 2026".
  static final _longDate = RegExp(
    r'^\w{3} (\w{3}) +(\d{1,2}) (\d{2}):(\d{2}):(\d{2}) ([+-])(\d{2})(\d{2}) (\d{4})$',
  );

  static DateTime? _date(dynamic v) {
    final seconds = v is num ? v.toInt() : int.tryParse('$v');
    if (seconds != null) {
      if (seconds <= 0) return null;
      return DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
    }
    if (v is! String) return null;
    return DateTime.tryParse(v) ?? _parseLongDate(v);
  }

  static DateTime? _parseLongDate(String text) {
    final m = _longDate.firstMatch(text.trim());
    if (m == null) return null;
    final month = _months.indexOf(m.group(1)!.toLowerCase()) + 1;
    if (month == 0) return null;
    int n(int group) => int.parse(m.group(group)!);
    final offset = Duration(hours: n(7), minutes: n(8));
    final local = DateTime.utc(n(9), month, n(2), n(3), n(4), n(5));
    return m.group(6) == '+' ? local.subtract(offset) : local.add(offset);
  }

  static String _unescape(String? s) => (s ?? '')
      .replaceAll('&amp;', '&')
      .replaceAll('&#039;', "'")
      .replaceAll('&quot;', '"')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>');
}
