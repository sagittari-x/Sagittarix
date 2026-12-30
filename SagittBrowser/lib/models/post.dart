enum Rating {
  general('G', 'General'),
  sensitive('S', 'Sensitive'),
  questionable('Q', 'Questionable'),
  explicit('E', 'Explicit');

  const Rating(this.short, this.label);
  final String short;
  final String label;

  static Rating? byName(String? name) {
    for (final r in values) {
      if (r.name == name) return r;
    }
    return null;
  }
}

enum TagCategory {
  artist('Artist'),
  copyright('Copyright'),
  character('Character'),
  general('General'),
  meta('Meta');

  const TagCategory(this.label);
  final String label;

  /// Danbooru category codes (also used by Gelbooru autocomplete).
  static TagCategory fromDanbooru(int? code) => switch (code) {
    1 => artist,
    3 => copyright,
    4 => character,
    5 => meta,
    _ => general,
  };
}

/// One booru post in an engine-independent format.
class Post {
  const Post({
    required this.sourceId,
    required this.id,
    required this.previewUrl,
    required this.sampleUrl,
    required this.fileUrl,
    required this.width,
    required this.height,
    required this.rating,
    required this.score,
    required this.tags,
    required this.fileExt,
    this.sourceLink,
    this.createdAt,
    this.md5,
  });

  static final _md5Pattern = RegExp(r'^[0-9a-f]{32}$');
  static final _md5InUrl = RegExp(r'/([0-9a-fA-F]{32})\.[a-zA-Z0-9]+(?:\?|$)');

  /// For sorting posts of different sites: newest date first, posts without
  /// a date last. Post numbers only decide between equal dates.
  static int newestFirst(Post a, Post b) {
    final da = a.createdAt, db = b.createdAt;
    if (da != null && db != null) {
      final byDate = db.compareTo(da);
      if (byDate != 0) return byDate;
    } else if (da != null) {
      return -1;
    } else if (db != null) {
      return 1;
    }
    return b.id.compareTo(a.id);
  }

  final String sourceId;
  final int id;
  final String previewUrl;
  final String sampleUrl;
  final String fileUrl;
  final int width;
  final int height;
  final Rating rating;
  final int score;
  final Map<TagCategory, List<String>> tags;
  final String fileExt;
  final String? sourceLink;
  final DateTime? createdAt;

  /// MD5 of the file as reported by the site.
  final String? md5;

  String get key => '$sourceId:$id';

  /// MD5 of the file, the same on every site hosting that exact file. Taken
  /// from the file name for posts saved before the hash was stored.
  String? get contentHash {
    final own = md5?.toLowerCase();
    if (own != null && _md5Pattern.hasMatch(own)) return own;
    return _md5InUrl.firstMatch(fileUrl)?.group(1)?.toLowerCase();
  }

  /// Equal for copies of one file; falls back to the post itself.
  String get contentKey => contentHash ?? key;

  Post withTags(Map<TagCategory, List<String>> tags) => Post(
    sourceId: sourceId,
    id: id,
    previewUrl: previewUrl,
    sampleUrl: sampleUrl,
    fileUrl: fileUrl,
    width: width,
    height: height,
    rating: rating,
    score: score,
    tags: tags,
    fileExt: fileExt,
    sourceLink: sourceLink,
    createdAt: createdAt,
    md5: md5,
  );

  /// Tags of the given categories, e.g. the artists.
  List<String> tagsOf(TagCategory c) => tags[c] ?? const [];

  List<String> get allTags => [for (final list in tags.values) ...list];

  bool get isVideo =>
      const {'mp4', 'webm', 'zip'}.contains(fileExt.toLowerCase());
  bool get isGif => fileExt.toLowerCase() == 'gif';

  /// The address of a video the app can play itself. Ugoira originals are
  /// zip archives; some sites offer a playable sample for them.
  String? get playableVideoUrl {
    if (!isVideo) return null;
    for (final url in [fileUrl, sampleUrl]) {
      final path = Uri.tryParse(url)?.path.toLowerCase() ?? '';
      if (path.endsWith('.mp4') || path.endsWith('.webm')) return url;
    }
    return null;
  }

  double get aspect {
    if (width <= 0 || height <= 0) return 1;
    return (width / height).clamp(.45, 2.2);
  }

  Map<String, dynamic> toJson() => {
    'sourceId': sourceId,
    'id': id,
    'previewUrl': previewUrl,
    'sampleUrl': sampleUrl,
    'fileUrl': fileUrl,
    'width': width,
    'height': height,
    'rating': rating.name,
    'score': score,
    'tags': {for (final e in tags.entries) e.key.name: e.value},
    'fileExt': fileExt,
    'sourceLink': sourceLink,
    'createdAt': createdAt?.toIso8601String(),
    'md5': ?md5,
  };

  factory Post.fromJson(Map<String, dynamic> j) {
    final rawTags = (j['tags'] as Map?) ?? const {};
    return Post(
      sourceId: j['sourceId'] as String,
      id: (j['id'] as num).toInt(),
      previewUrl: j['previewUrl'] as String? ?? '',
      sampleUrl: j['sampleUrl'] as String? ?? '',
      fileUrl: j['fileUrl'] as String? ?? '',
      width: (j['width'] as num?)?.toInt() ?? 0,
      height: (j['height'] as num?)?.toInt() ?? 0,
      rating: Rating.byName(j['rating'] as String?) ?? Rating.questionable,
      score: (j['score'] as num?)?.toInt() ?? 0,
      tags: {
        for (final e in rawTags.entries)
          TagCategory.values.firstWhere(
            (c) => c.name == e.key,
            orElse: () => TagCategory.general,
          ): [
            for (final t in e.value as List) t as String,
          ],
      },
      fileExt: j['fileExt'] as String? ?? '',
      sourceLink: j['sourceLink'] as String?,
      createdAt: DateTime.tryParse(j['createdAt'] as String? ?? ''),
      md5: j['md5'] as String?,
    );
  }
}

class TagSuggestion {
  const TagSuggestion(
    this.value, {
    this.count,
    this.category,
    this.fromHistory = false,
  });

  final String value;
  final int? count;
  final TagCategory? category;
  final bool fromHistory;
}
