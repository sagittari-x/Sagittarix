import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:http/http.dart' as http;

import '../models/booru_source.dart';
import '../models/post.dart';
import 'danbooru_client.dart';
import 'gelbooru_client.dart';

const userAgent = 'SagittBrowser/0.1 (Sagittarix; Flutter booru client)';

/// Headers for API and image requests. Browsers forbid setting
/// User-Agent, so on the web they stay empty.
Map<String, String> get requestHeaders =>
    kIsWeb ? const {} : const {'User-Agent': userAgent};

class BooruException implements Exception {
  const BooruException(
    this.message, {
    this.needsCredentials = false,
    this.rateLimited = false,
    this.cancelled = false,
  });

  /// The request was dropped because nobody needs its result any more
  /// (a newer page or search replaced it, the screen closed). Not an error
  /// to show to the user.
  const BooruException.cancelled()
    : message = 'Cancelled',
      needsCredentials = false,
      rateLimited = false,
      cancelled = true;

  final String message;
  final bool needsCredentials;
  final bool rateLimited;
  final bool cancelled;

  @override
  String toString() => message;
}

/// Lets a screen drop requests it no longer needs. Requests still waiting
/// for a slot are removed from the queue at once, so a newer request never
/// waits behind stale ones; a request already sent runs to the end (its
/// response is still cached) but its caller gets [BooruException.cancelled].
class CancelToken {
  bool _cancelled = false;
  final _listeners = <void Function()>[];

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final l in [..._listeners]) {
      l();
    }
    _listeners.clear();
  }

  void _onCancel(void Function() l) => _cancelled ? l() : _listeners.add(l);
  void _off(void Function() l) => _listeners.remove(l);

  void throwIfCancelled() {
    if (_cancelled) throw const BooruException.cancelled();
  }
}

/// One page of search results.
class SearchPage {
  const SearchPage(this.posts, this.rawCount);

  /// The posts that can be shown.
  final List<Post> posts;

  /// How many posts the site sent, including ones without a usable file. A
  /// short [posts] list alone does not mean the results have ended.
  final int rawCount;
}

/// Hides account details in text that may reach the screen or a log.
String redactCredentials(String text) => text.replaceAllMapped(
  RegExp(r'\b(api_key|user_id|login|password_hash)=[^&\s,]*'),
  (m) => '${m[1]}=***',
);

/// Common interface for every booru engine.
abstract class BooruClient {
  BooruClient(this.source, this.credentials, {http.Client? client})
    : httpClient = client ?? _sharedClient;

  static http.Client _sharedClient = http.Client();

  /// Replaces the client used for every request (tests).
  @visibleForTesting
  static set sharedClient(http.Client client) => _sharedClient = client;

  final BooruSource source;
  final SourceCredentials credentials;
  final http.Client httpClient;

  factory BooruClient.of(
    BooruSource source,
    SourceCredentials credentials, {
    http.Client? client,
    List<String> exclude = const [],
  }) => switch (source.engine) {
    // Danbooru counts every tag against a small limit (2 without an
    // account), so its posts are filtered after download only.
    BooruEngine.danbooru => DanbooruClient(source, credentials, client: client),
    BooruEngine.gelbooru => GelbooruClient(
      source,
      credentials,
      client: client,
      exclude: exclude,
    ),
  };

  /// [page] starts at 1.
  Future<SearchPage> searchPage(
    String tags, {
    int page = 1,
    int limit = 40,
    CancelToken? cancel,
    bool background = false,
  });

  /// The usable posts of one page.
  Future<List<Post>> search(
    String tags, {
    int page = 1,
    int limit = 40,
    CancelToken? cancel,
    bool background = false,
  }) async => (await searchPage(
    tags,
    page: page,
    limit: limit,
    cancel: cancel,
    background: background,
  )).posts;

  Future<List<TagSuggestion>> autocomplete(String query);

  static final _suggestCache = <String, List<TagSuggestion>>{};

  /// [autocomplete] with a shared cache, so retyping or deleting characters
  /// never asks the site twice for the same prefix.
  Future<List<TagSuggestion>> suggest(String query) async {
    final key = '${source.id}|${query.toLowerCase()}';
    final hit = _suggestCache[key];
    if (hit != null) return hit;
    final result = await autocomplete(query);
    if (_suggestCache.length >= 400) {
      _suggestCache.remove(_suggestCache.keys.first);
    }
    return _suggestCache[key] = result;
  }

  /// Total number of posts matching [tags], or null when unknown.
  Future<int?> count(String tags, {CancelToken? cancel});

  /// Whether the site's API lists pools (Danbooru does; Gelbooru 0.2 sites
  /// only have them as web pages).
  bool get hasPools => false;

  /// Pools whose name contains [name], or that hold the post [postId]; the
  /// biggest first. Empty on sites without a pool API.
  Future<List<BooruPool>> pools({
    String name = '',
    int? postId,
    int page = 1,
    CancelToken? cancel,
  }) async => const [];

  /// The query that lists a pool's posts in pool order.
  String poolQuery(BooruPool pool) => 'ordpool:${pool.id}';

  /// Categories for [tags] when the search API does not include them.
  /// Tags it could not resolve are left out of the result.
  Future<Map<String, TagCategory>> tagTypes(Iterable<String> tags) async =>
      const {};

  /// Successful responses, reused for a few minutes: going back
  /// a page or reopening a search costs no request.
  static final _cache = <String, ({String body, DateTime at})>{};
  static const _cacheTtl = Duration(minutes: 3);
  static const _cacheSize = 120;

  /// Identical requests in flight share one HTTP call; it is cancelled only
  /// when every caller waiting for it has cancelled.
  static final _inFlight = <String, _SharedRequest>{};

  /// Upper bound for one request including waiting and 429 retries, so a
  /// loading indicator never spins forever.
  static const _deadline = Duration(seconds: 45);

  /// Drops cached random-order pages, so picking Random again reshuffles
  /// (paging within one shuffle still reuses them).
  static void forgetRandomPages() =>
      _cache.removeWhere((key, _) => key.contains('random'));

  @visibleForTesting
  static void clearCache() {
    _cache.clear();
    _inFlight.clear();
  }

  /// GETs [uri] through the per-host [RequestThrottle]. Foreground requests
  /// (search, count, suggestions) jump ahead of [background] ones (tag
  /// categories). A 429 pauses the whole host and the request is retried.
  Future<String> getText(
    Uri uri, {
    bool background = false,
    CancelToken? cancel,
  }) async {
    cancel?.throwIfCancelled();
    if (!source.available) {
      throw const BooruException('This source was removed in Settings.');
    }
    final key = uri.toString();
    final hit = _cache[key];
    if (hit != null && DateTime.now().difference(hit.at) < _cacheTtl) {
      return hit.body;
    }
    final shared = _inFlight[key] ??= _SharedRequest.start(
      (token) => _fetch(uri, background: background, cancel: token),
      onDone: () => _inFlight.remove(key),
    );
    return shared.join(cancel);
  }

  Future<String> _fetch(
    Uri uri, {
    required bool background,
    CancelToken? cancel,
  }) async {
    final throttle = RequestThrottle.forHost(uri.host);
    final started = DateTime.now();
    http.Response? res;
    for (var attempt = 0; ; attempt++) {
      final release = await throttle.acquire(
        background: background,
        cancel: cancel,
      );
      try {
        final left = _deadline - DateTime.now().difference(started);
        if (left <= Duration.zero) throw TimeoutException(null);
        res = await httpClient
            .get(uri, headers: requestHeaders)
            .timeout(left < _timeout ? left : _timeout);
      } on TimeoutException {
        throw BooruException(
          '${source.name} did not answer in time. Try again in a moment.',
        );
      } on Exception catch (e) {
        // ClientException's text includes the whole address, API key too.
        final reason = e is http.ClientException ? e.message : '$e';
        throw BooruException(
          'Could not connect to ${source.name}: ${redactCredentials(reason)}',
        );
      } finally {
        release();
      }
      if (res.statusCode != 429) break;
      final wait = _retryAfter(res, attempt);
      throttle.pauseFor(wait);
      final elapsed = DateTime.now().difference(started) + wait;
      // Background work gives up quickly; the user's own requests retry more,
      // but never past the deadline.
      if (attempt >= (background ? 1 : 3) || elapsed >= _deadline) {
        throw BooruException(
          '${source.name} is rate limiting requests (429). '
          'Wait a moment and try again.',
          rateLimited: true,
        );
      }
    }
    final body = utf8.decode(res.bodyBytes, allowMalformed: true).trim();
    if (res.statusCode == 401 || res.statusCode == 403) {
      throw BooruException(
        '${source.name} denied access (${res.statusCode}). '
        'Check the API credentials in Settings.',
        needsCredentials: true,
      );
    }
    if (res.statusCode >= 400) {
      throw BooruException(
        '${source.name}: error ${res.statusCode}${_errorDetail(body)}',
      );
    }
    if (_cache.length >= _cacheSize) _cache.remove(_cache.keys.first);
    _cache[uri.toString()] = (body: body, at: DateTime.now());
    return body;
  }

  static const _timeout = Duration(seconds: 20);

  Future<dynamic> getJson(
    Uri uri, {
    CancelToken? cancel,
    bool background = false,
  }) async {
    final body = await getText(uri, cancel: cancel, background: background);
    if (body.isEmpty) return null;
    try {
      return jsonDecode(body);
    } on FormatException {
      final start = body.length > 80 ? '${body.substring(0, 80)}…' : body;
      throw BooruException(
        '${source.name} returned an unexpected response '
        '(${redactCredentials(start)})',
      );
    }
  }

  /// Delay before retrying a 429: the server's Retry-After, else 1s, 2s, 4s…
  static Duration _retryAfter(http.Response res, int attempt) {
    final header = int.tryParse(res.headers['retry-after'] ?? '');
    if (header != null && header > 0) {
      return Duration(seconds: header.clamp(1, 30));
    }
    return Duration(milliseconds: 1000 * (1 << attempt.clamp(0, 4)));
  }

  String _errorDetail(String body) {
    try {
      final j = jsonDecode(body);
      if (j is Map && j['message'] is String) {
        return ': ${redactCredentials(j['message'] as String)}';
      }
    } on FormatException {
      // not JSON – skip the details
    }
    return '';
  }
}

/// Keeps every booru host under its rate limit: at most [maxConcurrent]
/// requests in flight (background ones never take the last slot, so a search
/// never waits behind tag lookups), at least [minGap] between starts,
/// foreground requests served before background ones, a capped background
/// queue, and a shared pause after a 429.
class RequestThrottle {
  RequestThrottle._();

  static const maxConcurrent = 2;
  static const maxBackground = 1;
  static const maxBackgroundQueue = 40;
  static const minGap = Duration(milliseconds: 220);

  static final _hosts = <String, RequestThrottle>{};

  static RequestThrottle forHost(String host) =>
      _hosts.putIfAbsent(host, RequestThrottle._);

  @visibleForTesting
  static void reset() => _hosts.clear();

  final _foreground = <_Waiter>[];
  final _background = <_Waiter>[];
  int _active = 0;
  int _activeBackground = 0;
  DateTime _nextStart = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _timer;

  @visibleForTesting
  int get queued => _foreground.length + _background.length;

  /// Waits for a slot; call the returned function when the request ends.
  /// Throws [BooruException.cancelled] when [cancel] fires while waiting, or
  /// when a background request is pushed out of a full queue.
  Future<void Function()> acquire({
    bool background = false,
    CancelToken? cancel,
  }) async {
    cancel?.throwIfCancelled();
    final w = _Waiter(background);
    final queue = background ? _background : _foreground;
    queue.add(w);
    if (background && _background.length > maxBackgroundQueue) {
      // Oldest lookups are the least useful (the user has moved on).
      _background
          .removeAt(0)
          .completer
          .completeError(const BooruException.cancelled());
    }
    void onCancel() {
      if (queue.remove(w)) {
        w.completer.completeError(const BooruException.cancelled());
      }
    }

    cancel?._onCancel(onCancel);
    _pump();
    try {
      await w.completer.future;
    } finally {
      cancel?._off(onCancel);
    }
    var released = false;
    return () {
      if (released) return;
      released = true;
      _active--;
      if (background) _activeBackground--;
      _pump();
    };
  }

  void pauseFor(Duration d) {
    final until = DateTime.now().add(d);
    if (until.isAfter(_nextStart)) _nextStart = until;
  }

  _Waiter? _nextWaiter() {
    if (_foreground.isNotEmpty) return _foreground.removeAt(0);
    final backgroundSlots =
        _activeBackground < maxBackground && _active < maxConcurrent - 1;
    if (_background.isNotEmpty && backgroundSlots) {
      return _background.removeAt(0);
    }
    return null;
  }

  bool get _hasStartable =>
      _foreground.isNotEmpty ||
      (_background.isNotEmpty &&
          _activeBackground < maxBackground &&
          _active < maxConcurrent - 1);

  void _pump() {
    while (_active < maxConcurrent && _hasStartable) {
      final wait = _nextStart.difference(DateTime.now());
      if (wait > Duration.zero) {
        _timer ??= Timer(wait, () {
          _timer = null;
          _pump();
        });
        return;
      }
      final next = _nextWaiter()!;
      _active++;
      if (next.background) _activeBackground++;
      _nextStart = DateTime.now().add(minGap);
      next.completer.complete();
    }
  }
}

class _SharedRequest {
  _SharedRequest._(this._token);

  factory _SharedRequest.start(
    Future<String> Function(CancelToken token) fetch, {
    required void Function() onDone,
  }) {
    final r = _SharedRequest._(CancelToken());
    r._future = fetch(r._token).whenComplete(onDone);
    // Errors reach every caller through join(); never leave them unhandled.
    r._future.ignore();
    return r;
  }

  final CancelToken _token;
  late final Future<String> _future;

  /// Callers that may still cancel; null tokens never cancel.
  int _cancellable = 0;
  bool _anyPermanent = false;

  Future<String> join(CancelToken? cancel) async {
    if (cancel == null) {
      _anyPermanent = true;
      return _future;
    }
    cancel.throwIfCancelled();
    _cancellable++;
    final done = Completer<String>();
    void onCancel() {
      _cancellable--;
      if (_cancellable == 0 && !_anyPermanent) _token.cancel();
      if (!done.isCompleted) {
        done.completeError(const BooruException.cancelled());
      }
    }

    cancel._onCancel(onCancel);
    _future.then(
      (v) {
        if (!done.isCompleted) done.complete(v);
      },
      onError: (Object e, StackTrace st) {
        if (!done.isCompleted) done.completeError(e, st);
      },
    );
    try {
      return await done.future;
    } finally {
      cancel._off(onCancel);
    }
  }
}

class _Waiter {
  _Waiter(this.background);

  final bool background;
  final completer = Completer<void>();
}

/// The tag being typed (for suggestions), without the - and ~ operators.
String lastToken(String text) {
  if (text.isEmpty || text.endsWith(' ')) return '';
  final token = text.split(' ').last;
  return token.replaceFirst(RegExp(r'^[-~]'), '');
}

/// Replaces the tag being typed with the chosen suggestion.
String replaceLastToken(String text, String value) {
  final parts = text.split(' ');
  final last = parts.removeLast();
  final prefix = RegExp(r'^[-~]').stringMatch(last) ?? '';
  return [...parts, '$prefix$value'].join(' ');
}

List<String> splitTags(String? raw) => [
  for (final t in (raw ?? '').split(RegExp(r'\s+')))
    if (t.isNotEmpty) t,
];


/// A pool (or set): posts in a fixed order, e.g. the pages of a comic.
class BooruPool {
  const BooruPool({
    required this.id,
    required this.name,
    required this.postCount,
    this.isSeries = false,
    this.description = '',
  });

  final int id;

  /// Shown with spaces (the API joins words with `_`).
  final String name;
  final int postCount;

  /// A series is read in order (a comic); otherwise it is a collection.
  final bool isSeries;
  final String description;
}
