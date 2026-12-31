import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../api/booru_client.dart';
import '../data/content_block.dart';
import '../data/library_store.dart';
import '../data/post_sort.dart';
import '../data/seen_history.dart';
import '../models/booru_source.dart';
import '../models/post.dart';

import 'package:sagittarix_core/sagittarix_core.dart';

import '../widgets/empty_state.dart';
import '../widgets/folder_dialogs.dart';
import '../widgets/post_grid.dart';
import '../widgets/post_selection.dart';
import 'pools_screen.dart';
import 'post_viewer.dart';

/// Search with a paged masonry grid of results.
///
/// Used as the main tab and as a search opened inside the shell (after
/// tapping a tag or a followed tag) – then [standalone] is true and the
/// source picker does not change the app-wide active source.
class BrowseScreen extends StatefulWidget {
  const BrowseScreen({
    super.key,
    this.initialQuery = '',
    this.sourceId,
    this.standalone = false,
    this.onResults,
    this.onSearch,
  });

  final String initialQuery;
  final String? sourceId;
  final bool standalone;

  /// Called with the first page of results (e.g. to mark them as seen).
  final void Function(List<Post> posts)? onResults;

  /// Called with the query and source of every search (for the top bar).
  final void Function(String query, BooruSource source)? onSearch;

  @override
  State<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends State<BrowseScreen> {
  late final _query = TextEditingController(text: widget.initialQuery);
  final _focus = FocusNode();
  final _scroll = ScrollController();

  BooruSource? _source;
  String _activeQuery = '';
  PostSort _sort = PostSort.newest;
  List<Post> _posts = const [];
  int _page = 1;
  int? _total;
  int _pageSizeUsed = 0;
  bool _loading = false;
  bool _hasNext = false;
  bool _searched = false;
  BooruException? _error;
  int _requestGen = 0;

  /// Requests of the page / count on screen; replaced ones are dropped.
  CancelToken? _pageCancel;
  CancelToken? _countCancel;
  int _suggestGen = 0;

  /// Separate Hero scope for every search instance.
  late final _heroScope = 'browse-${identityHashCode(this)}';

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
    // Opens straight onto results: the given query, or the latest posts.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _search(addToHistory: widget.initialQuery.isNotEmpty),
    );
  }

  SeenHistory? _seen;

  void _onSeen() {
    if (mounted && _seen!.hideSeen) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = LibraryScope.of(context);
    if (!identical(_seen, store.seen)) {
      _seen?.removeListener(_onSeen);
      _seen = store.seen..addListener(_onSeen);
    }
    _source ??= widget.sourceId != null
        ? store.sourceById(widget.sourceId!)
        : store.activeSource;
    // Page size changed in Settings – reload from the first page.
    if (_searched && _pageSizeUsed != 0 && store.pageSize != _pageSizeUsed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _search(addToHistory: false);
      });
    }
  }

  @override
  void dispose() {
    _seen?.removeListener(_onSeen);
    _pageCancel?.cancel();
    _countCancel?.cancel();
    _query.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  LibraryStore get _store => LibraryScope.read(context);

  /// What goes to the site: the query plus the chosen order.
  String get _sentQuery => sortedQuery(_activeQuery, _sort, _source!.engine);

  int get _pageSize => _pageSizeUsed == 0 ? _store.pageSize : _pageSizeUsed;

  /// Deepest page the API allows (rule34/gelbooru cap the offset at 200 000).
  int get _maxPages => _source!.engine == BooruEngine.danbooru
      ? 1000
      : math.max(1, 200000 ~/ _pageSize);

  int? get _lastPage {
    if (_total == null) return null;
    return math.min(_maxPages, math.max(1, (_total! / _pageSize).ceil()));
  }

  Future<void> _search({bool addToHistory = true}) async {
    _focus.unfocus();
    final q = _query.text.trim();
    if (searchesHardBlocked(q)) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text(
            'Minors are off limits here, drawn or not. Search for adults.',
          ),
        ),
      );
      return;
    }
    if (addToHistory) _store.addHistory(q);
    setState(() {
      _activeQuery = q;
      _searched = true;
      _total = null;
      _pageSizeUsed = _store.pageSize;
    });
    widget.onSearch?.call(q, _source!);
    final gen = _requestGen + 1;
    // Total count runs alongside the first page; it only feeds the pager.
    _countCancel?.cancel();
    final countCancel = _countCancel = CancelToken();
    _store.clientFor(_source!).count(q, cancel: countCancel).then((n) {
      if (mounted && gen == _requestGen) setState(() => _total = n);
    });
    await _goTo(1, first: true);
  }

  Future<void> _goTo(int page, {bool first = false}) async {
    final gen = ++_requestGen;
    _pageCancel?.cancel();
    final cancel = _pageCancel = CancelToken();
    setState(() {
      _loading = true;
      _error = null;
      _page = page;
    });
    if (_scroll.hasClients && _scroll.offset > 0) {
      _scroll.animateTo(0, duration: sxMs(320), curve: Curves.easeOutCubic);
    }
    try {
      final result = await _store
          .clientFor(_source!)
          .searchPage(_sentQuery, page: page, limit: _pageSize, cancel: cancel);
      if (!mounted || gen != _requestGen) return;
      setState(() {
        _posts = result.posts;
        // Counted before unusable posts were dropped: a page with a few of
        // them is not the last one.
        _hasNext = result.rawCount >= _pageSize && page < _maxPages;
      });
      if (first) widget.onResults?.call(result.posts);
    } on BooruException catch (e) {
      if (e.cancelled) return;
      if (mounted && gen == _requestGen) setState(() => _error = e);
    } finally {
      if (mounted && gen == _requestGen) setState(() => _loading = false);
    }
  }

  /// Opens the viewer; it continues into the following result pages, and the
  /// grid comes back on the page of the last post seen.
  Future<void> _open(List<Post> visible, int index) async {
    final store = _store;
    final source = _source!;
    final query = _sentQuery;
    final size = _pageSize;
    final maxPages = _lastPage ?? _maxPages;
    final cancel = CancelToken();
    final pageOf = {for (final p in visible) p.key: _page};
    var next = _page + 1;
    var more = _lastPage != null ? _page < _lastPage! : _hasNext;
    var shown = visible[index];

    Future<List<Post>> loadMore() async {
      while (more && next <= maxPages) {
        final page = next++;
        final result = await store
            .clientFor(source)
            .searchPage(query, page: page, limit: size, cancel: cancel);
        more = result.rawCount >= size;
        final posts = result.posts
            .where((p) => store.isVisible(p) && store.seen.shows(p))
            .toList();
        if (posts.isNotEmpty) {
          for (final p in posts) {
            pageOf[p.key] = page;
          }
          return posts;
        }
      }
      return const [];
    }

    await Navigator.of(context).push(
      sagittarixFadeRoute(
        PostViewer(
          posts: visible,
          initialIndex: index,
          source: source,
          heroScope: _heroScope,
          loadMore: loadMore,
          onPostShown: (p) => shown = p,
        ),
      ),
    );
    cancel.cancel();
    final page = pageOf[shown.key];
    if (mounted && page != null && page != _page) _goTo(page);
  }

  Future<Iterable<TagSuggestion>> _suggest(TextEditingValue value) async {
    final store = _store;
    if (value.text.trim().isEmpty) {
      return [
        for (final h in store.history.take(8))
          TagSuggestion(h, fromHistory: true),
      ];
    }
    final token = lastToken(value.text);
    if (token.length < 2) return const [];
    final gen = ++_suggestGen;
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (gen != _suggestGen) return const [];
    try {
      return [
        for (final s in await store.clientFor(_source!).suggest(token))
          if (!isHardBlockedTag(s.value)) s,
      ];
    } on BooruException {
      return const [];
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = LibraryScope.of(context);
    final visible = [
      for (final p in _posts)
        if (store.isVisible(p) && store.seen.shows(p)) p,
    ];
    final hidden = _posts.length - visible.length;
    final singleTag = _activeQuery.isNotEmpty && !_activeQuery.contains(' ')
        ? _activeQuery
        : null;

    final scrollView = CustomScrollView(
      controller: _scroll,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 10),
            child: _searchBar(store),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 14),
            child: _filters(store, singleTag),
          ),
        ),
        if (!_searched)
          SliverToBoxAdapter(child: _welcome(store))
        else ...[
          if (_error != null)
            SliverToBoxAdapter(child: _errorCard())
          else if (!_loading && visible.isEmpty)
            SliverToBoxAdapter(child: _emptyCard(hidden))
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              sliver: SliverAnimatedOpacity(
                opacity: _loading ? .3 : 1,
                duration: sxMs(200),
                sliver: PostSliverGrid(
                  key: ValueKey('page-$_page-$_activeQuery'),
                  posts: visible,
                  heroScope: _heroScope,
                  onOpen: (i) => _open(visible, i),
                ),
              ),
            ),
          if (_loading && _posts.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(48),
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
          // Room so the pinned pager never covers the last row.
          const SliverToBoxAdapter(child: SizedBox(height: 110)),
        ],
      ],
    );

    // On the first page an error leaves nothing to page through, and the pager
    // would cover its button.
    final pager = _searched && (_error == null || _page > 1);
    // The pager is pinned to the bottom centre and keeps a fixed size.
    final page = Stack(
      children: [
        Positioned.fill(child: scrollView),
        Positioned(
          left: 16,
          right: 16,
          bottom: 18,
          child: IgnorePointer(
            ignoring: !pager,
            child: AnimatedSlide(
              offset: pager ? Offset.zero : const Offset(0, 1.6),
              duration: sxMs(320),
              curve: Curves.easeOutCubic,
              child: AnimatedOpacity(
                opacity: pager ? 1 : 0,
                duration: sxMs(240),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: PostPager(
                      page: _page,
                      lastPage: _lastPage,
                      hasNext: _hasNext,
                      total: _total,
                      hidden: hidden,
                      loading: _loading,
                      onPage: _goTo,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );

    // The shell draws the top bar, also for searches opened inside it.
    return SelectableGrid(
      posts: () => visible,
      title: _activeQuery.isEmpty ? 'Latest posts' : _activeQuery,
      barBottom: 84,
      child: page,
    );
  }

  Widget _searchBar(LibraryStore store) {
    final accent = Theme.of(context).colorScheme.primary;
    final focused = _focus.hasFocus;
    // Glass bar that lights up in neon while typing.
    return AnimatedContainer(
      duration: sxMs(220),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        borderRadius: SagittarixShapes.radius,
        boxShadow: focused ? accentGlow(accent, .3, 30) : null,
      ),
      child: GlassBox(
        blur: true,
        glow: focused,
        padding: const EdgeInsets.all(8),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final search = NeonPulse(
              enabled: !_searched,
              child: SizedBox(
                height: 46,
                child: FilledButton.icon(
                  onPressed: _search,
                  icon: const Icon(Icons.search, size: 18),
                  label: const Text('Search', maxLines: 1),
                ),
              ),
            );
            // On a phone the field gets a row of its own.
            if (constraints.maxWidth < 560) {
              return Column(
                children: [
                  _searchField(),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: _sourcePicker(store, accent)),
                      const SizedBox(width: 8),
                      search,
                    ],
                  ),
                ],
              );
            }
            return Row(
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 220),
                  child: _sourcePicker(store, accent),
                ),
                const SizedBox(width: 10),
                Expanded(child: _searchField()),
                const SizedBox(width: 10),
                search,
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _sourcePicker(LibraryStore store, Color accent) =>
      PopupMenuButton<BooruSource>(
        tooltip: 'Source',
        initialValue: _source,
        onSelected: (s) {
          setState(() => _source = s);
          if (!widget.standalone) store.activeSource = s;
          if (_searched) _search(addToHistory: false);
        },
        itemBuilder: (_) => [
          for (final s in store.sources)
            PopupMenuItem(value: s, child: Text(s.name)),
        ],
        child: Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: .18),
            borderRadius: SagittarixShapes.smallRadius,
            border: Border.all(color: accent.withValues(alpha: .5)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  _source!.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: accentLight(accent),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.expand_more, size: 18, color: accentLight(accent)),
            ],
          ),
        ),
      );

  Widget _searchField() => RawAutocomplete<TagSuggestion>(
    textEditingController: _query,
    focusNode: _focus,
    optionsBuilder: _suggest,
    displayStringForOption: (o) =>
        o.fromHistory ? o.value : '${replaceLastToken(_query.text, o.value)} ',
    onSelected: (o) {
      if (o.fromHistory) {
        _search();
      } else {
        _focus.requestFocus();
      }
    },
    fieldViewBuilder: (context, controller, focus, _) => SizedBox(
      height: 46,
      child: TextField(
        controller: controller,
        focusNode: focus,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => _search(),
        decoration: InputDecoration(
          hintText: 'Tags, e.g. landscape scenery -rating:explicit',
          prefixIcon: const Icon(Icons.search, size: 20),
          suffixIcon: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Save this search',
                icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                onPressed: () => _savePreset(controller.text),
              ),
              IconButton(
                tooltip: 'Clear',
                icon: const Icon(Icons.close, size: 18),
                onPressed: () {
                  controller.clear();
                  focus.requestFocus();
                },
              ),
            ],
          ),
        ),
      ),
    ),
    optionsViewBuilder: (context, onSelected, options) => Align(
      alignment: Alignment.topLeft,
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Material(
          color: SagittarixColors.menu,
          borderRadius: SagittarixShapes.smallRadius,
          elevation: 8,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 340, maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 6),
              shrinkWrap: true,
              children: [
                for (final o in options)
                  ListTile(
                    dense: true,
                    leading: Icon(
                      o.fromHistory ? Icons.history : Icons.sell_outlined,
                      size: 18,
                      color: tagCategoryColor(o.category),
                    ),
                    title: Text(o.value),
                    trailing: o.count == null
                        ? null
                        : Text(
                            _compact(o.count!),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                    onTap: () => onSelected(o),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _filters(LibraryStore store, String? singleTag) => Wrap(
    spacing: 8,
    runSpacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      PopupMenuButton<PostSort>(
        tooltip: 'Order of the results',
        initialValue: _sort,
        onSelected: (s) {
          if (s == _sort && s != PostSort.random) return;
          if (s == PostSort.random) BooruClient.forgetRandomPages();
          setState(() => _sort = s);
          // Random again reshuffles.
          if (_searched) _goTo(1, first: true);
        },
        itemBuilder: (_) => [
          for (final s in PostSort.values)
            CheckedPopupMenuItem(
              value: s,
              checked: s == _sort,
              child: Text(s.label),
            ),
        ],
        child: Chip(
          avatar: Icon(switch (_sort) {
            PostSort.newest => Icons.schedule,
            PostSort.score => Icons.trending_up,
            PostSort.random => Icons.shuffle,
          }, size: 16),
          label: Text(_sort.label),
        ),
      ),
      for (final r in Rating.values)
        FilterChip(
          label: Text(r.label),
          selected: store.ratings.contains(r),
          onSelected: (_) => store.toggleRating(r),
        ),
      if (singleTag != null) ...[
        const SizedBox(width: 8),
        _FollowButton(tag: singleTag, sourceId: _source!.id),
      ],
      FilterChip(
        avatar: const Icon(Icons.visibility_off_outlined, size: 16),
        label: const Text('Hide seen'),
        selected: store.seen.hideSeen,
        onSelected: (v) => setState(() => store.seen.hideSeen = v),
      ),
      if (store.clientFor(_source!).hasPools)
        ActionChip(
          avatar: const Icon(Icons.menu_book_outlined, size: 16),
          label: const Text('Pools'),
          onPressed: () =>
              Navigator.of(context).push(PoolsScreen.route(_source!)),
        ),
      if (_searched) const SelectPostsButton(),
      for (final p in store.presets)
        InputChip(
          avatar: const Icon(Icons.bookmark, size: 16),
          label: Text(p.name),
          tooltip: p.query.isEmpty ? 'Latest posts' : p.query,
          onPressed: () => _runQuery(store.applyPreset(p)),
          onDeleted: () => store.removePreset(p.name),
        ),
    ],
  );

  Widget _welcome(LibraryStore store) {
    final followed = store.followed.where((f) => f.sourceId == _source!.id);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        EmptyState(
          image: SagittAssets.welcome,
          wide: true,
          title: 'Browse ${_source!.name}',
          message:
              'Type tags and press Enter, or search with no tags '
              'to see the latest posts.',
          action: OutlinedButton.icon(
            onPressed: _search,
            icon: const Icon(Icons.new_releases_outlined),
            label: const Text('Latest'),
          ),
        ),
        if (followed.isNotEmpty || store.history.isNotEmpty)
          Reveal(
            order: 4,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final f in followed)
                    ActionChip(
                      avatar: const Icon(
                        Icons.notifications_active_outlined,
                        size: 16,
                      ),
                      label: Text(f.tag),
                      onPressed: () => _runQuery(f.tag),
                    ),
                  for (final h in store.history.take(10))
                    ActionChip(
                      avatar: const Icon(Icons.history, size: 16),
                      label: Text(h),
                      onPressed: () => _runQuery(h),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _savePreset(String query) async {
    final name = TextEditingController(text: query.trim());
    final save = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('Save this search'),
        content: TextField(
          controller: name,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Name'),
          onSubmitted: (_) => Navigator.pop(dialogContext, true),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    final text = name.text;
    if (save != true || !mounted) return;
    final ok = _store.savePreset(text, query);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Saved with the ratings you show now.'
              : 'Not saved: give it a name, and keep it to adults.',
        ),
      ),
    );
  }

  void _runQuery(String q) {
    _query.text = q;
    _search();
  }

  Widget _errorCard() => EmptyState(
    image: SagittAssets.error,
    imageHeight: 160,
    title: _error!.needsCredentials
        ? 'API key needed'
        : _error!.rateLimited
        ? 'Slow down a little'
        : 'Something went wrong',
    message: _error!.message,
    action: OutlinedButton.icon(
      onPressed: () => _goTo(_page),
      icon: const Icon(Icons.refresh),
      label: const Text('Try again'),
    ),
  );

  Widget _emptyCard(int hidden) => EmptyState(
    image: SagittAssets.welcome,
    wide: true,
    imageHeight: 180,
    title: hidden > 0 ? 'Everything here is hidden' : 'No results',
    message: hidden > 0
        ? 'Every post on this page is hidden by your rating filters, '
              'blacklist${_store.seen.hideSeen ? ' or "Hide seen"' : ''}.'
        : 'Nothing matches these tags. Check the spelling and the rating '
              'filters.',
  );
}

/// Glass pager: first / previous, page numbers, next / last, jump to page.
class PostPager extends StatelessWidget {
  const PostPager({
    super.key,
    required this.page,
    required this.lastPage,
    required this.hasNext,
    required this.total,
    required this.hidden,
    required this.loading,
    required this.onPage,
  });

  final int page;
  final int? lastPage;
  final bool hasNext;
  final int? total;
  final int hidden;
  final bool loading;
  final ValueChanged<int> onPage;

  bool get _canNext => lastPage != null ? page < lastPage! : hasNext;

  static const _gap = 0;
  static const _empty = -1;

  /// Always exactly 7 slots so the pager never changes size:
  /// page numbers, [_gap] for "…" and [_empty] for padding.
  List<int> get _slots {
    final last = lastPage ?? (hasNext ? page + 1 : page);
    if (last <= 7) {
      return [for (var p = 1; p <= 7; p++) p <= last ? p : _empty];
    }
    if (page <= 4) return [1, 2, 3, 4, 5, _gap, last];
    if (page >= last - 3) {
      return [1, _gap, last - 4, last - 3, last - 2, last - 1, last];
    }
    return [1, _gap, page - 1, page, page + 1, _gap, last];
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final screen = MediaQuery.sizeOf(context).width;
    final compact = screen < 720;
    final details = [
      if (total != null) '${_compact(total!)} ${total == 1 ? 'post' : 'posts'}',
      if (hidden > 0) '$hidden hidden',
    ].join(' · ');

    Widget divider() => Container(
      width: 1,
      height: 28,
      margin: const EdgeInsets.symmetric(horizontal: 10),
      color: SagittarixColors.glassBorder,
    );

    final status = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: compact
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        Text(
          lastPage != null
              ? 'Page $page / ${_compact(lastPage!)}'
              : 'Page $page',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
        ),
        Text(
          compact && loading
              ? 'Loading…'
              : details.isEmpty
              ? ' '
              : details,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11, color: SagittarixColors.muted),
        ),
      ],
    );

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: Container(
        width: compact ? math.min(screen - 32, 420) : 780,
        height: 60,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .5),
              blurRadius: 30,
              offset: const Offset(0, 12),
            ),
            BoxShadow(color: accent.withValues(alpha: .14), blurRadius: 40),
          ],
        ),
        child: FrostedPanel(
          radius: BorderRadius.circular(20),
          tint: const Color(0xB3120F1C),
          border: Border.all(color: accent.withValues(alpha: .28)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: compact
                ? Row(
                    children: [
                      IconButton(
                        tooltip: 'Previous page',
                        icon: const Icon(Icons.chevron_left_rounded),
                        onPressed: page > 1 ? () => onPage(page - 1) : null,
                      ),
                      Expanded(child: status),
                      _JumpField(lastPage: lastPage, onPage: onPage),
                      IconButton(
                        tooltip: 'Next page',
                        icon: const Icon(Icons.chevron_right_rounded),
                        onPressed: _canNext ? () => onPage(page + 1) : null,
                      ),
                    ],
                  )
                : Row(
                    children: [
                      // Fixed-width status block.
                      SizedBox(
                        width: 148,
                        child: Row(
                          children: [
                            SizedBox.square(
                              dimension: 16,
                              child: AnimatedOpacity(
                                opacity: loading ? 1 : 0,
                                duration: sxMs(160),
                                child: const CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(child: status),
                          ],
                        ),
                      ),
                      divider(),
                      _PagerButton(
                        icon: Icons.first_page_rounded,
                        tooltip: 'First page',
                        onTap: page > 1 ? () => onPage(1) : null,
                      ),
                      _PagerButton(
                        icon: Icons.chevron_left_rounded,
                        tooltip: 'Previous page',
                        onTap: page > 1 ? () => onPage(page - 1) : null,
                      ),
                      for (final n in _slots)
                        switch (n) {
                          _gap => const SizedBox(
                            width: 44,
                            child: Center(
                              child: Text(
                                '…',
                                style: TextStyle(color: SagittarixColors.muted),
                              ),
                            ),
                          ),
                          _empty => const SizedBox(width: 44),
                          _ => _PagerButton(
                            label: '$n',
                            selected: n == page,
                            onTap: n == page ? null : () => onPage(n),
                          ),
                        },
                      _PagerButton(
                        icon: Icons.chevron_right_rounded,
                        tooltip: 'Next page',
                        onTap: _canNext ? () => onPage(page + 1) : null,
                      ),
                      _PagerButton(
                        icon: Icons.last_page_rounded,
                        tooltip: 'Last page',
                        onTap: lastPage != null && page < lastPage!
                            ? () => onPage(lastPage!)
                            : null,
                      ),
                      divider(),
                      _JumpField(lastPage: lastPage, onPage: onPage),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _PagerButton extends StatefulWidget {
  const _PagerButton({
    this.icon,
    this.label,
    this.tooltip,
    this.selected = false,
    required this.onTap,
  });

  final IconData? icon;
  final String? label;
  final String? tooltip;
  final bool selected;
  final VoidCallback? onTap;

  @override
  State<_PagerButton> createState() => _PagerButtonState();
}

class _PagerButtonState extends State<_PagerButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final enabled = widget.onTap != null;
    final on = widget.selected;
    final lit = _hover && enabled;
    Widget b = MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: sxMs(160),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          width: 40,
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 3),
          decoration: BoxDecoration(
            color: on
                ? accent
                : lit
                ? accent.withValues(alpha: .18)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: lit && !on
                  ? accent.withValues(alpha: .5)
                  : Colors.transparent,
            ),
            boxShadow: on ? accentGlow(accent, .45, 16) : null,
          ),
          alignment: Alignment.center,
          child: widget.icon != null
              ? Icon(
                  widget.icon,
                  size: 20,
                  color: enabled
                      ? SagittarixColors.ink
                      : SagittarixColors.muted.withValues(alpha: .35),
                )
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    widget.label!,
                    style: TextStyle(
                      fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                      color: on
                          ? SagittarixColors.onAccent
                          : SagittarixColors.ink,
                    ),
                  ),
                ),
        ),
      ),
    );
    if (widget.tooltip != null) {
      b = Tooltip(message: widget.tooltip!, child: b);
    }
    return b;
  }
}

class _JumpField extends StatefulWidget {
  const _JumpField({required this.lastPage, required this.onPage});

  final int? lastPage;
  final ValueChanged<int> onPage;

  @override
  State<_JumpField> createState() => _JumpFieldState();
}

class _JumpFieldState extends State<_JumpField> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _go() {
    final n = int.tryParse(_c.text.trim());
    if (n == null || n < 1) return;
    widget.onPage(widget.lastPage == null ? n : math.min(n, widget.lastPage!));
    _c.clear();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 74,
    height: 36,
    child: TextField(
      controller: _c,
      keyboardType: TextInputType.number,
      textAlign: TextAlign.center,
      onSubmitted: (_) => _go(),
      style: const TextStyle(fontSize: 13),
      decoration: const InputDecoration(
        hintText: 'Go to',
        contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      ),
    ),
  );
}

class _FollowButton extends StatelessWidget {
  const _FollowButton({required this.tag, required this.sourceId});

  final String tag;
  final String sourceId;

  @override
  Widget build(BuildContext context) {
    final store = LibraryScope.of(context);
    final on = store.isFollowing(tag, sourceId);
    return FilterChip(
      avatar: Icon(
        on ? Icons.notifications_active : Icons.notifications_none,
        size: 18,
      ),
      showCheckmark: false,
      label: Text(on ? 'Following' : 'Follow "$tag"'),
      selected: on,
      onSelected: (_) => toggleFollowTag(context, tag, sourceId),
    );
  }
}

Color tagCategoryColor(TagCategory? c) => switch (c) {
  TagCategory.artist => const Color(0xFFFF8A8A),
  TagCategory.copyright => const Color(0xFFD08CFF),
  TagCategory.character => const Color(0xFF7CE38B),
  TagCategory.meta => const Color(0xFFFFC966),
  _ => SagittarixColors.muted,
};

String _compact(int n) => n >= 1000000
    ? '${(n / 1000000).toStringAsFixed(1)}M'
    : n >= 1000
    ? '${(n / 1000).toStringAsFixed(1)}k'
    : '$n';
