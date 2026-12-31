import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api/booru_client.dart';
import '../data/library_store.dart';
import '../data/post_export.dart';
import '../data/related_queries.dart';
import '../data/seen_history.dart';
import '../models/booru_source.dart';
import '../models/post.dart';

import 'package:sagittarix_core/sagittarix_core.dart';

import 'shell_navigation.dart';
import '../widgets/export_dialog.dart';
import '../widgets/folder_dialogs.dart';
import '../widgets/post_grid.dart';
import '../widgets/post_video.dart';
import 'browse_screen.dart';

/// Full-screen viewer that swipes between posts.
/// Keys: ←/→ – previous/next, F – favorite, T – tags, Space – play/pause,
/// S – slideshow, M – more like this, Esc – close.
class PostViewer extends StatefulWidget {
  const PostViewer({
    super.key,
    required this.posts,
    required this.initialIndex,
    required this.source,
    this.heroScope,
    this.loadMore,
    this.onPostShown,
  });

  final List<Post> posts;
  final int initialIndex;

  /// Hero scope of the grid the viewer was opened from (smooth thumbnail flight).
  final String? heroScope;

  /// Source of the posts (for favorites – each post's own source).
  final BooruSource? source;

  /// Fetches the posts that follow [posts], e.g. the next result page. An
  /// empty list means there are no more.
  final Future<List<Post>> Function()? loadMore;

  /// Called whenever another post comes on screen.
  final void Function(Post post)? onPostShown;

  @override
  State<PostViewer> createState() => _PostViewerState();
}

class _PostViewerState extends State<PostViewer> {
  /// How close to the end the next posts start loading.
  static const _loadAhead = 3;

  late final _pages = PageController(initialPage: widget.initialIndex);
  late final _posts = [...widget.posts];
  late final _known = {for (final p in widget.posts) p.contentKey};
  late bool _noMore = widget.loadMore == null;
  final _togglePlayback = ValueNotifier(0);
  late int _index = widget.initialIndex;
  bool _chrome = true;
  bool _loadingMore = false;

  /// Slideshow: moves on by itself every [_slideSeconds].
  static const slideIntervals = [3, 5, 10, 20, 30];
  Timer? _slides;
  int _slideSeconds = 5;

  Post get _post => _posts[_index];

  BooruSource _sourceOf(Post p) =>
      widget.source ?? LibraryScope.read(context).sourceById(p.sourceId);

  @override
  void initState() {
    super.initState();
    _seen = LibraryScope.read(context).seen;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _seen.mark(_post);
      _loadMoreIfNeeded();
    });
  }

  late final SeenHistory _seen;

  @override
  void dispose() {
    // Leaving the viewer is a good moment to write what was seen.
    _seen.flush();
    if (_slides != null) {
      _slides!.cancel();
      keepScreenOn(false);
    }
    _pages.dispose();
    _togglePlayback.dispose();
    super.dispose();
  }

  void _onPageChanged(int i) {
    setState(() => _index = i);
    _seen.mark(_posts[i]);
    widget.onPostShown?.call(_posts[i]);
    _loadMoreIfNeeded();
    // Every post, whoever turned to it, gets the full interval.
    if (_slides != null) _scheduleSlide();
  }

  void _stopSlides() {
    _slides?.cancel();
    setState(() => _slides = null);
    keepScreenOn(false);
  }

  /// The slideshow waits while [sheet] is open over the post.
  Future<T?> _overSlides<T>(Future<T?> sheet) async {
    _slides?.cancel();
    final result = await sheet;
    if (mounted && _slides != null) _scheduleSlide();
    return result;
  }

  void _toggleSlideshow() {
    if (_slides != null) {
      _stopSlides();
      return;
    }
    setState(_scheduleSlide);
    keepScreenOn(true);
  }

  /// Lengths of the videos played so far (by post key).
  final Map<String, Duration> _videoLengths = {};

  void _scheduleSlide() {
    _slides?.cancel();
    var wait = Duration(seconds: _slideSeconds);
    // A video that plays by itself is watched to the end (up to 10 min).
    final length = _videoLengths[_post.key];
    if (_post.isVideo && length != null) {
      final full = length > const Duration(minutes: 10)
          ? const Duration(minutes: 10)
          : length;
      if (full > wait) wait = full;
    }
    _slides = Timer(wait, _nextSlide);
  }

  void _onVideoLength(Post post, Duration length) {
    _videoLengths[post.key] = length;
    if (_slides != null && post.key == _post.key) _scheduleSlide();
  }

  void _nextSlide() {
    if (!mounted || _slides == null) return;
    if (_index < _posts.length - 1) {
      _go(1);
    } else if (_noMore) {
      _stopSlides(); // the end of the results
    } else {
      // Waiting for the next page; try again shortly.
      _slides = Timer(const Duration(seconds: 1), _nextSlide);
    }
  }

  void _setSlideSeconds(int seconds) {
    setState(() => _slideSeconds = seconds);
    if (_slides != null) _scheduleSlide();
  }

  Future<void> _loadMoreIfNeeded() async {
    if (_noMore || _loadingMore || !mounted) return;
    if (_index < _posts.length - _loadAhead) return;
    setState(() => _loadingMore = true);
    try {
      var fresh = const <Post>[];
      // A batch of copies of posts already here says nothing about the end.
      while (fresh.isEmpty && !_noMore) {
        final more = await widget.loadMore!();
        if (!mounted) return;
        _noMore = more.isEmpty;
        fresh = [
          for (final p in more)
            if (_known.add(p.contentKey)) p,
        ];
      }
      _posts.addAll(fresh);
    } on BooruException catch (e) {
      if (mounted && !e.cancelled && _index == _posts.length - 1) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not load more posts: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _go(int delta) {
    final target = _index + delta;
    if (target < 0 || target >= _posts.length) return;
    if (!sagittarixMotion) {
      _pages.jumpToPage(target);
      return;
    }
    _pages.animateToPage(
      target,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    switch (e.logicalKey) {
      case LogicalKeyboardKey.arrowRight:
        _go(1);
      case LogicalKeyboardKey.arrowLeft:
        _go(-1);
      case LogicalKeyboardKey.escape:
        Navigator.of(context).maybePop();
      case LogicalKeyboardKey.keyF:
        toggleFavoritePost(context, _post);
      case LogicalKeyboardKey.keyT:
        _showTags();
      case LogicalKeyboardKey.keyS:
        _toggleSlideshow();
      case LogicalKeyboardKey.keyM:
        _showRelated();
      case LogicalKeyboardKey.space when _post.isVideo:
        _togglePlayback.value++;
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Future<void> _launch(String url) async {
    final ok = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Could not open the link')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = LibraryScope.of(context);
    final post = _post;
    final fav = store.isFavorite(post);
    final accent = Theme.of(context).colorScheme.primary;
    final wide = MediaQuery.sizeOf(context).width > 600;

    final topBar = FrostedPanel(
      radius: SagittarixShapes.radius,
      border: Border.all(color: SagittarixColors.glassBorder),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Close (Esc)',
              icon: const Icon(Icons.arrow_back),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: WindowDragArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '#${post.id}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      '${_index + 1} of ${_posts.length}${_noMore ? '' : '+'} · '
                      '${_sourceOf(post).name} · ${post.rating.label} · '
                      '▲ ${post.score}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: SagittarixColors.muted,
                      ),
                    ),
                    _Credits(key: ValueKey(post.key), post: post),
                  ],
                ),
              ),
            ),
            NeonPulse(
              enabled: fav,
              radius: 20,
              intensity: .7,
              child: IconButton(
                tooltip: fav
                    ? 'Remove from favorites (F)'
                    : 'Add to favorites (F)',
                icon: AnimatedSwitcher(
                  duration: sxMs(260),
                  transitionBuilder: (child, a) => ScaleTransition(
                    scale: CurvedAnimation(
                      parent: a,
                      curve: Curves.easeOutBack,
                    ),
                    child: child,
                  ),
                  child: Icon(
                    fav ? Icons.favorite : Icons.favorite_border,
                    key: ValueKey(fav),
                    color: fav ? accentLight(accent) : null,
                  ),
                ),
                onPressed: () => toggleFavoritePost(context, post),
              ),
            ),
            // On a phone these two are in the menu, so the title has room.
            if (wide || _slides != null)
              IconButton(
                tooltip: _slides == null
                    ? 'Slideshow, every $_slideSeconds s (S)'
                    : 'Stop the slideshow (S)',
                icon: Icon(
                  _slides == null
                      ? Icons.slideshow_outlined
                      : Icons.pause_circle_outline,
                  color: _slides == null ? null : accentLight(accent),
                ),
                onPressed: _toggleSlideshow,
              ),
            if (wide)
              IconButton(
                tooltip: 'More like this (M)',
                icon: const Icon(Icons.auto_awesome_mosaic_outlined),
                onPressed: _showRelated,
              ),
            IconButton(
              tooltip: 'Tags and details (T)',
              icon: const Icon(Icons.sell_outlined),
              onPressed: _showTags,
            ),
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (v) async {
                if (v.startsWith('slides:')) {
                  _setSlideSeconds(int.parse(v.substring(7)));
                  return;
                }
                switch (v) {
                  case 'slideshow':
                    _toggleSlideshow();
                  case 'related':
                    await _showRelated();
                  case 'page':
                    await _launch(_sourceOf(post).postPage(post.id).toString());
                  case 'file':
                    await _launch(post.fileUrl);
                  case 'source':
                    await _launch(post.sourceLink!);
                  case 'folder':
                    await moveFavorite(context, post);
                  case 'save':
                    await exportPostsToFolder(
                      context,
                      title: '#${post.id}',
                      posts: [post],
                    );
                  case 'copy':
                    await Clipboard.setData(
                      ClipboardData(
                        text: _sourceOf(post).postPage(post.id).toString(),
                      ),
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Link copied')),
                      );
                    }
                }
              },
              itemBuilder: (_) => [
                if (!wide) ...[
                  PopupMenuItem(
                    value: 'slideshow',
                    child: Text(
                      _slides == null
                          ? 'Start the slideshow'
                          : 'Stop the slideshow',
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'related',
                    child: Text('More like this'),
                  ),
                  const PopupMenuDivider(),
                ],
                if (_sourceOf(post).available)
                  const PopupMenuItem(
                    value: 'page',
                    child: Text('Open post page'),
                  ),
                const PopupMenuItem(
                  value: 'file',
                  child: Text('Open original file'),
                ),
                if (post.sourceLink != null &&
                    post.sourceLink!.startsWith('http'))
                  const PopupMenuItem(
                    value: 'source',
                    child: Text('Open source (artist)'),
                  ),
                if (_sourceOf(post).available)
                  const PopupMenuItem(value: 'copy', child: Text('Copy link')),
                PopupMenuItem(
                  value: 'folder',
                  child: Text(fav ? 'Move to folder…' : 'Save to folder…'),
                ),
                if (postExportSupported)
                  const PopupMenuItem(value: 'save', child: Text('Save file…')),
                const PopupMenuDivider(),
                for (final sec in slideIntervals)
                  CheckedPopupMenuItem(
                    value: 'slides:$sec',
                    checked: sec == _slideSeconds,
                    child: Text('Slideshow every $sec s'),
                  ),
              ],
            ),
            if (sagittarixDesktop) ...[
              const SizedBox(width: 6),
              const WindowControls(),
            ],
          ],
        ),
      ),
    );

    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            // Ambient glow: the blurred thumbnail of the current post.
            Positioned.fill(
              child: AnimatedSwitcher(
                duration: sxMs(500),
                child: _Ambient(key: ValueKey(post.key), url: post.previewUrl),
              ),
            ),
            PageView.builder(
              controller: _pages,
              itemCount: _posts.length,
              onPageChanged: _onPageChanged,
              itemBuilder: (context, i) => _PostPage(
                key: ValueKey(_posts[i].key),
                post: _posts[i],
                active: i == _index,
                togglePlayback: _togglePlayback,
                heroTag: widget.heroScope == null
                    ? null
                    : postHeroTag(widget.heroScope!, _posts[i]),
                onTap: () => setState(() => _chrome = !_chrome),
                onTapBackground: () => Navigator.of(context).maybePop(),
                onOpenVideo: () => _launch(_posts[i].fileUrl),
                onVideoLength: (d) => _onVideoLength(_posts[i], d),
              ),
            ),
            // Floating glass bar – hides when the image is clicked.
            Positioned(
              left: 12,
              right: 12,
              top: 0,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: IgnorePointer(
                    ignoring: !_chrome,
                    child: AnimatedSlide(
                      offset: _chrome ? Offset.zero : const Offset(0, -1.4),
                      duration: sxMs(260),
                      curve: Curves.easeOutCubic,
                      child: AnimatedOpacity(
                        opacity: _chrome ? 1 : 0,
                        duration: sxMs(200),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 980),
                            child: topBar,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (wide)
              for (final left in [true, false])
                IgnorePointer(
                  ignoring: !_chrome,
                  child: AnimatedOpacity(
                    opacity: _chrome ? 1 : 0,
                    duration: sxMs(200),
                    child: _NavArrow(
                      left: left,
                      enabled: left ? _index > 0 : _index < _posts.length - 1,
                      onTap: () => _go(left ? -1 : 1),
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  /// Searches by the post's artists, characters, series and main tags;
  /// one opens in the shell, next to the navigation panel.
  Future<void> _showRelated() async {
    final store = LibraryScope.read(context);
    final post = _post;
    final source = _sourceOf(post);
    final categorized = await store.categorize(post);
    if (!mounted) return;
    final client = store.clientFor(source);
    final queries = relatedQueries(categorized, source.engine);
    // Pools that hold this post (Danbooru-type sites).
    final pools = client.hasPools
        ? client
              .pools(postId: post.id)
              .catchError((Object _) => const <BooruPool>[])
        : null;
    final query = await _overSlides(
      showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (sheet) => SafeArea(
          child: queries.isEmpty && pools == null
              ? const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('This post has too few tags to search by.'),
                )
              : ListView(
                  shrinkWrap: true,
                  children: [
                    if (pools != null)
                      FutureBuilder<List<BooruPool>>(
                        future: pools,
                        builder: (context, snap) => Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final pool in snap.data ?? const <BooruPool>[])
                              ListTile(
                                leading: const Icon(Icons.menu_book_outlined),
                                title: Text('Pool: ${pool.name}'),
                                subtitle: Text('${pool.postCount} posts'),
                                onTap: () =>
                                    Navigator.of(sheet)
                                        .pop(client.poolQuery(pool)),
                              ),
                          ],
                        ),
                      ),
                    for (final q in queries)
                      ListTile(
                        leading: Icon(switch (q.category) {
                          TagCategory.artist => Icons.brush_outlined,
                          TagCategory.character => Icons.person_outline,
                          TagCategory.copyright => Icons.movie_outlined,
                          _ => Icons.auto_awesome_outlined,
                        }, color: tagCategoryColor(q.category)),
                        title: Text(q.label),
                        onTap: () => Navigator.of(sheet).pop(q.query),
                      ),
                  ],
                ),
        ),
      ),
    );
    if (query == null || !mounted) return;
    ShellNavigation.of(context).openSearch(query, sourceId: source.id);
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  void _showTags() {
    final post = _post;
    final source = _sourceOf(post);
    _overSlides(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: .55,
          maxChildSize: .92,
          builder: (context, scroll) =>
              _TagSheet(post: post, source: source, scroll: scroll),
        ),
      ),
    );
  }
}

/// Heavily blurred, darkened thumbnail as the viewer background.
class _Ambient extends StatelessWidget {
  const _Ambient({super.key, required this.url});

  final String url;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: 40, sigmaY: 40),
        child: Opacity(opacity: .55, child: NetImage(url)),
      ),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            radius: 1.1,
            colors: [Color(0x660B0A12), Color(0xEE0B0A12)],
          ),
        ),
      ),
    ],
  );
}

class _PostPage extends StatefulWidget {
  const _PostPage({
    super.key,
    required this.post,
    required this.active,
    required this.togglePlayback,
    required this.heroTag,
    required this.onTap,
    required this.onTapBackground,
    required this.onOpenVideo,
    this.onVideoLength,
  });

  final Post post;

  /// Whether this is the post on screen.
  final bool active;
  final Listenable togglePlayback;
  final String? heroTag;

  /// A tap on the image itself.
  final VoidCallback onTap;

  /// A tap on the empty space around the image.
  final VoidCallback onTapBackground;
  final VoidCallback onOpenVideo;
  final ValueChanged<Duration>? onVideoLength;

  @override
  State<_PostPage> createState() => _PostPageState();
}

class _PostPageState extends State<_PostPage> {
  final _zoom = TransformationController();

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  Widget _hero(Widget child) =>
      widget.heroTag == null ? child : Hero(tag: widget.heroTag!, child: child);

  /// Whether [point] (in page coordinates, zoom included) lands on the image
  /// as drawn with [BoxFit.contain]. Posts without known dimensions count as
  /// filling the page, so a tap on them never closes the viewer by accident.
  bool _isOnImage(Offset point) {
    final post = widget.post;
    final page = context.size;
    if (page == null || post.width <= 0 || post.height <= 0) return true;
    final image = Size(post.width.toDouble(), post.height.toDouble());
    final drawn = applyBoxFit(BoxFit.contain, image, page).destination;
    return Alignment.center
        .inscribe(drawn, Offset.zero & page)
        .contains(_zoom.toScene(point));
  }

  void _handleTap(TapUpDetails details) {
    if (_isOnImage(details.localPosition)) {
      widget.onTap();
    } else {
      widget.onTapBackground();
    }
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    final preview = NetImage(post.previewUrl, fit: BoxFit.contain);
    if (post.isVideo) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: _handleTap,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _hero(preview),
            PostVideo(
              post: post,
              active: widget.active,
              togglePlayback: widget.togglePlayback,
              onOpenExternally: widget.onOpenVideo,
              onLength: widget.onVideoLength,
            ),
          ],
        ),
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: _handleTap,
      child: InteractiveViewer(
        transformationController: _zoom,
        maxScale: 6,
        child: SizedBox.expand(
          child: _hero(
            NetImage(
              post.isGif ? post.fileUrl : post.sampleUrl,
              fit: BoxFit.contain,
              placeholder: preview,
            ),
          ),
        ),
      ),
    );
  }
}

/// Round glass navigation button that lights up in neon on hover.
class _NavArrow extends StatefulWidget {
  const _NavArrow({
    required this.left,
    required this.enabled,
    required this.onTap,
  });

  final bool left;
  final bool enabled;
  final VoidCallback onTap;

  @override
  State<_NavArrow> createState() => _NavArrowState();
}

class _NavArrowState extends State<_NavArrow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final lit = _hover && widget.enabled;
    return Align(
      alignment: widget.left ? Alignment.centerLeft : Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: MouseRegion(
          cursor: widget.enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            onTap: widget.enabled ? widget.onTap : null,
            child: AnimatedOpacity(
              opacity: widget.enabled ? 1 : .25,
              duration: sxMs(200),
              child: AnimatedScale(
                scale: lit ? 1.1 : 1,
                duration: sxMs(200),
                curve: Curves.easeOutCubic,
                child: AnimatedContainer(
                  duration: sxMs(200),
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: lit
                        ? accent.withValues(alpha: .28)
                        : const Color(0x990B0A12),
                    border: Border.all(
                      color: lit
                          ? accent.withValues(alpha: .7)
                          : SagittarixColors.glassBorder,
                    ),
                    boxShadow: lit ? accentGlow(accent, .5, 22) : null,
                  ),
                  child: Icon(
                    widget.left ? Icons.chevron_left : Icons.chevron_right,
                    size: 30,
                    color: lit ? accentLight(accent) : SagittarixColors.ink,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TagSheet extends StatelessWidget {
  const _TagSheet({
    required this.post,
    required this.source,
    required this.scroll,
  });

  final Post post;
  final BooruSource source;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final store = LibraryScope.of(context);
    return FutureBuilder<Post>(
      future: store.categorize(post),
      initialData: post,
      builder: (context, snap) => _list(
        context,
        store,
        snap.data ?? post,
        snap.connectionState != ConnectionState.done,
      ),
    );
  }

  Widget _list(
    BuildContext context,
    LibraryStore store,
    Post post,
    bool resolving,
  ) {
    final t = Theme.of(context).textTheme;
    return ListView(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        Text('#${post.id} · ${source.name}', style: t.titleLarge),
        const SizedBox(height: 6),
        Text(
          [
            '${post.width}×${post.height}',
            post.fileExt.toUpperCase(),
            'rating: ${post.rating.label}',
            'score: ${post.score}',
            if (post.createdAt != null)
              '${post.createdAt!.year}-${_two(post.createdAt!.month)}-${_two(post.createdAt!.day)}',
          ].join('  ·  '),
          style: t.bodySmall,
        ),
        const SizedBox(height: 4),
        Text('Click a tag to search, follow or hide it.', style: t.bodySmall),
        if (resolving) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              const SizedBox.square(
                dimension: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 10),
              Text('Sorting tags into categories…', style: t.bodySmall),
            ],
          ),
        ],
        for (final c in TagCategory.values)
          if (post.tagsOf(c).isNotEmpty) ...[
            const SizedBox(height: 18),
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: tagCategoryColor(c),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: tagCategoryColor(c).withValues(alpha: .7),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  c.label.toUpperCase(),
                  style: t.labelSmall?.copyWith(
                    letterSpacing: 1.2,
                    color: c == TagCategory.general
                        ? null
                        : tagCategoryColor(c),
                  ),
                ),
                const SizedBox(width: 6),
                Text('${post.tagsOf(c).length}', style: t.labelSmall),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final tag in post.tagsOf(c))
                  _TagChip(
                    tag: tag,
                    category: c,
                    following: store.isFollowing(tag, source.id),
                    blocked: store.isBlacklisted(tag),
                    onTap: () => _tagActions(context, tag, c),
                  ),
              ],
            ),
          ],
      ],
    );
  }

  void _tagActions(BuildContext context, String tag, TagCategory category) {
    final store = LibraryScope.read(context);
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) {
        final following = store.isFollowing(tag, source.id);
        final blocked = store.isBlacklisted(tag);
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(tag, style: Theme.of(sheet).textTheme.titleMedium),
              ),
              ListTile(
                leading: const Icon(Icons.search),
                title: const Text('Search this tag'),
                onTap: () {
                  Navigator.of(sheet).pop();
                  // Close the viewer and show the search inside the shell,
                  // next to the navigation panel.
                  ShellNavigation.of(context)
                      .openSearch(tag, sourceId: source.id);
                  Navigator.of(context).popUntil((r) => r.isFirst);
                },
              ),
              ListTile(
                leading: Icon(
                  following
                      ? Icons.notifications_off_outlined
                      : Icons.notifications_active_outlined,
                ),
                title: Text(following ? 'Unfollow' : 'Follow'),
                subtitle: Text(
                  following || followsDirectly(category)
                      ? 'on ${source.name}'
                      : 'on ${source.name} · choose a folder',
                ),
                onTap: () {
                  Navigator.of(sheet).pop();
                  toggleFollowTag(context, tag, source.id, category: category);
                },
              ),
              ListTile(
                leading: Icon(
                  blocked ? Icons.check_circle_outline : Icons.block,
                ),
                title: Text(
                  blocked ? 'Remove from blacklist' : 'Add to blacklist',
                ),
                subtitle: const Text('Posts with this tag will be hidden'),
                onTap: () {
                  store.toggleBlacklist(tag);
                  Navigator.of(sheet).pop();
                },
              ),
              ListTile(
                leading: const Icon(Icons.copy),
                title: const Text('Copy tag'),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: tag));
                  Navigator.of(sheet).pop();
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Tag chip tinted by its category; general tags stay neutral glass.
class _TagChip extends StatefulWidget {
  const _TagChip({
    required this.tag,
    required this.category,
    required this.following,
    required this.blocked,
    required this.onTap,
  });

  final String tag;
  final TagCategory category;
  final bool following;
  final bool blocked;
  final VoidCallback onTap;

  @override
  State<_TagChip> createState() => _TagChipState();
}

class _TagChipState extends State<_TagChip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final special = widget.category != TagCategory.general;
    final color = special
        ? tagCategoryColor(widget.category)
        : SagittarixColors.ink;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: sxMs(150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: special
                ? color.withValues(alpha: _hover ? .26 : .14)
                : (_hover ? const Color(0x1AFFFFFF) : SagittarixColors.glass),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: special
                  ? color.withValues(alpha: _hover ? .9 : .5)
                  : SagittarixColors.glassBorder,
            ),
            boxShadow: special && _hover
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: .4),
                      blurRadius: 14,
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.following) ...[
                Icon(Icons.notifications_active, size: 13, color: color),
                const SizedBox(width: 5),
              ] else if (widget.blocked) ...[
                const Icon(Icons.block, size: 13, color: Color(0xFFE5484D)),
                const SizedBox(width: 5),
              ],
              Text(
                widget.tag,
                style: TextStyle(
                  color: color,
                  fontSize: 13,
                  fontWeight: special ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "by artist · character · copyright" line for the viewer's top bar.
class _Credits extends StatelessWidget {
  const _Credits({super.key, required this.post});

  final Post post;

  @override
  Widget build(BuildContext context) {
    final store = LibraryScope.of(context);
    return FutureBuilder<Post>(
      future: store.categorize(post),
      initialData: post,
      builder: (context, snap) {
        final p = snap.data ?? post;
        final spans = <InlineSpan>[];
        void add(TagCategory c, {String prefix = ''}) {
          final tags = p.tagsOf(c).take(3).toList();
          if (tags.isEmpty) return;
          if (spans.isNotEmpty) {
            spans.add(
              const TextSpan(
                text: '  ·  ',
                style: TextStyle(color: SagittarixColors.muted),
              ),
            );
          }
          spans.add(
            TextSpan(
              text: '$prefix${tags.join(', ')}',
              style: TextStyle(
                color: tagCategoryColor(c),
                fontWeight: FontWeight.w700,
              ),
            ),
          );
        }

        add(TagCategory.artist, prefix: 'by ');
        add(TagCategory.character);
        add(TagCategory.copyright);
        if (spans.isEmpty) return const SizedBox.shrink();
        return Text.rich(
          TextSpan(children: spans),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12),
        );
      },
    );
  }
}

String _two(int n) => n.toString().padLeft(2, '0');
