import '../api/booru_client.dart';
import '../models/post.dart';

/// Loads one page of posts for a single tag (page starts at 1). An empty
/// result means the tag has no more posts.
typedef TagPageLoader = Future<List<Post>> Function(int page);

/// [TagPageLoader] for a site. Pages made up only of posts without a usable
/// file are skipped, so they do not look like the end of the tag.
TagPageLoader tagPageLoader(
  BooruClient client,
  String tag, {
  int limit = 40,
  CancelToken? cancel,
}) {
  var skipped = 0;
  return (page) async {
    while (true) {
      final result = await client.searchPage(
        tag,
        page: page + skipped,
        limit: limit,
        cancel: cancel,
      );
      if (result.posts.isNotEmpty || result.rawCount == 0) return result.posts;
      skipped++;
    }
  };
}

/// One merged feed of several tags, newest first: every post that has at
/// least one of the tags, each post and each picture once.
///
/// Every tag is paged on its own and the pages are merged, so it works on
/// every engine and has no limit on the number of tags (Danbooru allows only
/// two tags per query without an account; an OR query would not scale).
///
/// The same file often exists on several sites. Only one copy is kept: the
/// one from [preferredSourceId] when the feed reaches it, else the first.
class FolderFeed {
  FolderFeed(
    Map<String, TagPageLoader> loaders, {
    this.pageSize = 30,
    this.preferredSourceId,
  }) : _streams = [for (final e in loaders.entries) _TagStream(e.key, e.value)];

  final int pageSize;
  final String? preferredSourceId;
  final List<_TagStream> _streams;
  final _emitted = <String>{};
  final _posts = <Post>[];

  /// Position in [posts] of each file seen so far, by content hash.
  final _slotOfHash = <String, int>{};
  bool _undatedTurn = false;
  int _undatedSource = 0;

  /// True while any tag may still have older posts.
  bool get hasMore => _streams.any((s) => !s.done || s.buffer.isNotEmpty);

  /// Everything loaded so far. A post may be replaced in place by its copy
  /// from the preferred source, so read this after every [next].
  List<Post> get posts => List.unmodifiable(_posts);

  /// First page loaded for each tag (to mark the folder as seen).
  Map<String, List<Post>> get firstPages => {
    for (final s in _streams) s.tag: s.firstPage,
  };

  /// Errors of tags that failed (the feed goes on without them).
  Map<String, Object> get errors => {
    for (final s in _streams)
      if (s.error != null) s.tag: s.error!,
  };

  /// The next [count] new posts (fewer at the end of every tag).
  Future<List<Post>> next([int? count]) async {
    final want = count ?? pageSize;
    final out = <Post>[];
    while (out.length < want) {
      // A post can only be emitted once every live tag has something
      // buffered, otherwise a newer post could still be on its next page.
      await Future.wait([
        for (final s in _streams)
          if (s.buffer.isEmpty && !s.done) s.fill(),
      ]);
      final live = [
        for (final s in _streams)
          if (s.buffer.isNotEmpty) s,
      ];
      if (live.isEmpty) break;
      final post = _pick(live).buffer.removeAt(0);
      if (_accept(post)) out.add(post);
    }
    return out;
  }

  /// Whether [post] is a new entry; a copy of a known file is dropped, or
  /// takes the place of that file's entry when it is the preferred one.
  bool _accept(Post post) {
    if (!_emitted.add(post.key)) return false;
    final hash = post.contentHash;
    final slot = hash == null ? null : _slotOfHash[hash];
    if (slot != null) {
      if (post.sourceId == preferredSourceId &&
          _posts[slot].sourceId != preferredSourceId) {
        _posts[slot] = post;
      }
      return false;
    }
    if (hash != null) _slotOfHash[hash] = _posts.length;
    _posts.add(post);
    return true;
  }

  /// The tag whose first post comes next. Post numbers mean nothing between
  /// sites, so a source without dates takes turns with the dated ones.
  _TagStream _pick(List<_TagStream> live) {
    final dated = [
      for (final s in live)
        if (s.buffer.first.createdAt != null) s,
    ];
    final undated = [
      for (final s in live)
        if (s.buffer.first.createdAt == null) s,
    ];
    if (undated.isEmpty) return _newest(dated);
    if (dated.isNotEmpty) {
      _undatedTurn = !_undatedTurn;
      if (_undatedTurn) return _newest(dated);
    }
    final sources = {for (final s in undated) s.buffer.first.sourceId}.toList()
      ..sort();
    final source = sources[_undatedSource++ % sources.length];
    return _newest([
      for (final s in undated)
        if (s.buffer.first.sourceId == source) s,
    ]);
  }

  static _TagStream _newest(List<_TagStream> streams) => streams.reduce(
    (best, s) => _newer(s.buffer.first, best.buffer.first) > 0 ? s : best,
  );

  /// Positive when [a] is newer than [b]: by ID within one source (IDs only
  /// grow), by date across sources.
  static int _newer(Post a, Post b) {
    if (a.sourceId == b.sourceId) return a.id.compareTo(b.id);
    final da = a.createdAt, db = b.createdAt;
    return da == null || db == null ? 0 : da.compareTo(db);
  }
}

class _TagStream {
  _TagStream(this.tag, this.load);

  final String tag;
  final TagPageLoader load;
  final buffer = <Post>[];
  List<Post> firstPage = const [];
  int _page = 0;
  bool done = false;
  Object? error;

  Future<void> fill() async {
    try {
      final posts = await load(++_page);
      if (_page == 1) firstPage = posts;
      if (posts.isEmpty) {
        done = true;
        return;
      }
      // Newest first within a tag, whatever order the site used.
      buffer.addAll(posts..sort((a, b) => FolderFeed._newer(b, a)));
    } catch (e) {
      error = e;
      done = true;
    }
  }
}
