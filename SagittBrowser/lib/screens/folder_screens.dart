import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../api/booru_client.dart';
import '../data/folder_feed.dart';
import '../data/library_store.dart';
import '../data/offline_library.dart';
import '../data/post_export.dart';
import '../data/seen_history.dart';
import '../models/booru_source.dart';
import '../models/post.dart';
import '../widgets/empty_state.dart';
import '../widgets/export_dialog.dart';
import '../widgets/folder_dialogs.dart';
import '../widgets/post_grid.dart';
import '../widgets/post_selection.dart';
import 'browse_screen.dart' show PostPager;
import 'post_viewer.dart';
import 'shell_navigation.dart';

/// Header shared by both folder screens: description and folder actions.
class _FolderHeader extends StatelessWidget {
  const _FolderHeader({
    required this.folder,
    required this.stats,
    required this.actions,
    this.below,
  });

  final LibraryFolder folder;
  final String stats;
  final List<Widget> actions;
  final Widget? below;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (folder.description.isNotEmpty) ...[
                      Text(folder.description, style: t.bodyMedium),
                      const SizedBox(height: 4),
                    ],
                    Text(stats, style: t.bodySmall),
                  ],
                ),
              ),
              ...actions,
            ],
          ),
          if (below != null) ...[const SizedBox(height: 12), below!],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Following folder: one feed of all its tags

class FollowFolderScreen extends StatefulWidget {
  const FollowFolderScreen({super.key, required this.folderId});

  final String folderId;

  @override
  State<FollowFolderScreen> createState() => _FollowFolderScreenState();
}

class _FollowFolderScreenState extends State<FollowFolderScreen> {
  final _scroll = ScrollController();
  FolderFeed? _feed;
  Set<String> _feedTags = const {};
  String? _feedPrimary;

  /// Everything loaded so far, in feed order; pages are cut from the
  /// visible part of it (after the rating filter and blacklist).
  final List<Post> _posts = [];
  int _page = 1;
  bool _loading = false;
  bool _seen = false;
  Object? _error;
  int _gen = 0;

  /// Drops the old feed's queued requests when it is replaced or closed.
  CancelToken _cancel = CancelToken();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // (Re)start the feed whenever its tags or the main source change.
    final store = LibraryScope.of(context);
    if (!identical(_seenHistory, store.seen)) {
      _seenHistory?.removeListener(_onSeen);
      _seenHistory = store.seen..addListener(_onSeen);
    }
    final tags = {for (final f in store.followedIn(widget.folderId)) f.key};
    if (_feed == null ||
        !_sameSet(tags, _feedTags) ||
        store.primarySource.id != _feedPrimary) {
      _restart(store);
    }
  }

  SeenHistory? _seenHistory;

  void _onSeen() {
    if (mounted && _seenHistory!.hideSeen) setState(() {});
  }

  @override
  void dispose() {
    _seenHistory?.removeListener(_onSeen);
    _cancel.cancel();
    _scroll.dispose();
    super.dispose();
  }

  static bool _sameSet(Set<String> a, Set<String> b) =>
      a.length == b.length && a.containsAll(b);

  void _restart(LibraryStore store) {
    final followed = store.followedIn(widget.folderId);
    _feedTags = {for (final f in followed) f.key};
    _feedPrimary = store.primarySource.id;
    _cancel.cancel();
    final cancel = _cancel = CancelToken();
    _feed = FolderFeed({
      for (final f in followed)
        f.key: tagPageLoader(
          store.clientFor(store.sourceById(f.sourceId)),
          f.tag,
          cancel: cancel,
        ),
    }, preferredSourceId: _feedPrimary);
    _gen++;
    _posts.clear();
    _page = 1;
    _seen = false;
    _error = null;
    _loading = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _goTo(1);
    });
  }

  List<Post> _visible(LibraryStore store) =>
      _posts.where((p) => store.isVisible(p) && store.seen.shows(p)).toList();

  /// Loads the feed until [page] is full (or the tags run out) and shows it.
  Future<void> _goTo(int page) async {
    final feed = _feed;
    // One load at a time: the feed's tag streams are not reentrant.
    if (feed == null || page < 1 || _loading) return;
    final gen = _gen;
    final store = LibraryScope.read(context);
    final size = store.pageSize;
    // One post more than the page, so the pager knows if a next page exists.
    bool full() => _visible(store).length > page * size;
    if (!full() && feed.hasMore) {
      setState(() => _loading = true);
      try {
        while (!full() && feed.hasMore) {
          await feed.next(size);
          if (!mounted || gen != _gen) return;
          // Whole list: a loaded post may have become the main source's copy.
          _posts
            ..clear()
            ..addAll(feed.posts);
        }
        if (!_seen) {
          _seen = true;
          _markSeen(store, feed);
        }
        if (feed.errors.isNotEmpty && _posts.isEmpty) {
          _error = feed.errors.values.first;
        }
      } finally {
        if (mounted && gen == _gen) setState(() => _loading = false);
      }
    }
    if (!mounted || gen != _gen) return;
    final last = _lastLoadedPage(store);
    setState(() => _page = page.clamp(1, last));
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  int _lastLoadedPage(LibraryStore store) =>
      ((_visible(store).length + store.pageSize - 1) ~/ store.pageSize).clamp(
        1,
        1 << 30,
      );

  Future<void> _chooseCover(LibraryFolder folder) async {
    final store = LibraryScope.read(context);
    final picked = await showCoverPicker(
      context,
      posts: _visible(store),
      selectedKey: folder.coverPost?.key,
      canReset: folder.coverPost != null,
      resetLabel: 'Remove cover',
    );
    if (picked == null) return;
    store.updateFollowFolder(
      folder.copyWith(
        coverPost: () =>
            picked.isEmpty ? null : _posts.firstWhere((p) => p.key == picked),
      ),
    );
  }

  /// Opening the folder counts as a visit to each of its tags.
  void _markSeen(LibraryStore store, FolderFeed feed) {
    for (final e in feed.firstPages.entries) {
      final f = store.followed.where((x) => x.key == e.key).firstOrNull;
      if (f == null || e.value.isEmpty) continue;
      store.markSeen(
        f,
        e.value.map((p) => p.id).reduce((a, b) => a > b ? a : b),
      );
    }
  }

  Future<void> _edit(LibraryFolder folder) async {
    final store = LibraryScope.read(context);
    final d = await showFolderEditor(context, initial: folder, hint: '');
    if (d == null) return;
    store.updateFollowFolder(
      folder.copyWith(
        name: d.name.trim().isEmpty ? folder.name : d.name.trim(),
        description: d.description.trim(),
      ),
    );
  }

  Future<void> _delete(LibraryFolder folder) async {
    final store = LibraryScope.read(context);
    final nav = ShellNavigation.of(context);
    final ok = await confirmDeleteFolder(
      context,
      folder,
      'Its tags stay followed; tags in no other folder go back to Following.',
    );
    if (!ok) return;
    nav.closeFolder(folder.id);
    store.deleteFollowFolder(folder.id);
  }

  Future<void> _addTag(LibraryFolder folder) async {
    final store = LibraryScope.read(context);
    final tag = TextEditingController();
    var source = store.activeSource;
    String? error;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) {
          void submit() => tag.text.trim().isEmpty
              ? setLocal(() => error = 'Type a tag.')
              : Navigator.of(context).pop(true);
          return AlertDialog(
            scrollable: true,
            title: Text('Add a tag to "${folder.name}"'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: tag,
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: 'e.g. chastity_cage',
                    errorText: error,
                  ),
                  onSubmitted: (_) => submit(),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<BooruSource>(
                  isExpanded: true,
                  initialValue: source,
                  decoration: const InputDecoration(labelText: 'Source'),
                  items: [
                    for (final s in store.sources)
                      DropdownMenuItem(value: s, child: Text(s.name)),
                  ],
                  onChanged: (s) => setLocal(() => source = s ?? source),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(onPressed: submit, child: const Text('Add')),
            ],
          );
        },
      ),
    );
    final value = tag.text.trim().replaceAll(' ', '_');
    if (ok == true && value.isNotEmpty) {
      store.follow(value, source.id, folderId: folder.id);
      store.refreshFollowed();
    }
  }

  /// Loads the feed further for the viewer; only posts it has not got yet.
  Future<List<Post>> _loadMoreForViewer(int gen) async {
    while (_loading && mounted && gen == _gen) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    final feed = _feed;
    if (!mounted || gen != _gen || feed == null) return const [];
    final store = LibraryScope.read(context);
    final known = {for (final p in _visible(store)) p.key};
    setState(() => _loading = true);
    try {
      while (feed.hasMore) {
        await feed.next(store.pageSize);
        if (!mounted || gen != _gen) return const [];
        _posts
          ..clear()
          ..addAll(feed.posts);
        final fresh = [
          for (final p in _visible(store))
            if (!known.contains(p.key)) p,
        ];
        if (fresh.isNotEmpty) return fresh;
      }
      return const [];
    } finally {
      if (mounted && gen == _gen) setState(() => _loading = false);
    }
  }

  /// Opens the viewer on everything loaded so far; the grid comes back on
  /// the page of the last post seen.
  Future<void> _open(List<Post> posts, int i) async {
    final gen = _gen;
    var shown = posts[i];
    await Navigator.of(context).push(
      sagittarixFadeRoute(
        PostViewer(
          posts: posts,
          initialIndex: i,
          source: null,
          heroScope: 'folder-${widget.folderId}',
          loadMore: () => _loadMoreForViewer(gen),
          onPostShown: (p) => shown = p,
        ),
      ),
    );
    if (!mounted || gen != _gen) return;
    final store = LibraryScope.read(context);
    final at = _visible(store).indexWhere((p) => p.key == shown.key);
    if (at < 0) return;
    final page = at ~/ store.pageSize + 1;
    if (page != _page) _goTo(page);
  }

  @override
  Widget build(BuildContext context) {
    final store = LibraryScope.of(context);
    final folder = store.followFolder(widget.folderId);
    if (folder == null) return const SizedBox.shrink();
    final tags = store.followedIn(folder.id);
    final visible = _visible(store);
    final size = store.pageSize;
    final start = ((_page - 1) * size).clamp(0, visible.length);
    final posts = visible.sublist(
      start,
      (start + size).clamp(start, visible.length),
    );
    final feedDone = !(_feed?.hasMore ?? false);
    // Tags the site refused (rate limit, timeout…): the feed goes on without
    // them, and says so.
    final failed = {
      for (final e in (_feed?.errors ?? const <String, Object>{}).entries)
        if (!(e.value is BooruException &&
            (e.value as BooruException).cancelled))
          e.key: e.value,
    };
    final hasNext = visible.length > _page * size || !feedDone;
    final t = Theme.of(context).textTheme;

    final header = _FolderHeader(
      folder: folder,
      stats: tags.isEmpty
          ? 'No tags yet'
          : '${tags.length} ${tags.length == 1 ? 'tag' : 'tags'} · '
                'newest posts with at least one of them',
      actions: [
        const SelectPostsButton(),
        FilledButton.icon(
          onPressed: () => _addTag(folder),
          icon: const Icon(Icons.add),
          label: const Text('Add tag'),
        ),
        PopupMenuButton<String>(
          onSelected: (v) => switch (v) {
            'edit' => _edit(folder),
            'cover' => _chooseCover(folder),
            'refresh' => setState(() => _restart(store)),
            _ => _delete(folder),
          },
          itemBuilder: (_) => [
            const PopupMenuItem(
              value: 'edit',
              child: Text('Edit name and description'),
            ),
            PopupMenuItem(
              value: 'cover',
              enabled: _posts.isNotEmpty,
              child: const Text('Choose cover'),
            ),
            const PopupMenuItem(value: 'refresh', child: Text('Reload feed')),
            const PopupMenuItem(value: 'delete', child: Text('Delete folder')),
          ],
        ),
      ],
      below: tags.isEmpty
          ? null
          : Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final f in tags)
                  InputChip(
                    label: Text(f.tag),
                    avatar: store.newCount(f) > 0
                        ? CircleAvatar(
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .primary,
                            child: Text(
                              '${store.newCount(f)}',
                              style: const TextStyle(
                                fontSize: 9,
                                color: SagittarixColors.onAccent,
                              ),
                            ),
                          )
                        : null,
                    tooltip: store.sourceById(f.sourceId).name,
                    onPressed: () =>
                        ShellNavigation.of(context)
                            .openSearch(f.tag, sourceId: f.sourceId),
                    deleteButtonTooltipMessage: 'Remove from this folder',
                    onDeleted: () => store.removeFromFollowFolder(f, folder.id),
                  ),
              ],
            ),
    );

    final scrollView = CustomScrollView(
      controller: _scroll,
      slivers: [
        SliverToBoxAdapter(child: header),
        if (failed.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 14),
              child: GlassBox(
                padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Not loaded: ${[for (final k in failed.keys) k.substring(k.indexOf(':') + 1)].join(', ')} '
                        '– ${failed.values.first}',
                        style: t.bodySmall,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    TextButton(
                      onPressed: _loading
                          ? null
                          : () => setState(() => _restart(store)),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (tags.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              image: SagittAssets.emptyFollowing,
              title: 'An empty feed',
              message:
                  'Add tags to this folder; it will show the newest posts that '
                  'have at least one of them.',
              action: FilledButton.icon(
                onPressed: () => _addTag(folder),
                icon: const Icon(Icons.add),
                label: const Text('Add tag'),
              ),
            ),
          )
        else if (posts.isEmpty && !_loading)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Text(
                _error != null ? '$_error' : 'No posts for these tags.',
                style: t.bodySmall,
                textAlign: TextAlign.center,
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            sliver: SliverAnimatedOpacity(
              opacity: _loading ? .3 : 1,
              duration: sxMs(200),
              sliver: PostSliverGrid(
                key: ValueKey('folder-page-$_page'),
                posts: posts,
                heroScope: 'folder-${widget.folderId}',
                onOpen: (i) => _open(visible, start + i),
              ),
            ),
          ),
        if (_loading && posts.isEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
        // Room so the pinned pager never covers the last row.
        const SliverToBoxAdapter(child: SizedBox(height: 110)),
      ],
    );

    if (tags.isEmpty) return scrollView;
    return SelectableGrid(
      posts: () => posts,
      title: folder.name,
      barBottom: 84,
      child: Stack(
        children: [
          Positioned.fill(child: scrollView),
          Positioned(
            left: 16,
            right: 16,
            bottom: 18,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: PostPager(
                  page: _page,
                  // Unknown until every tag has run out.
                  lastPage: feedDone ? _lastLoadedPage(store) : null,
                  hasNext: hasNext,
                  total: feedDone ? visible.length : null,
                  hidden: _posts.length - visible.length,
                  loading: _loading,
                  onPage: _goTo,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Favorites folder

class FavoriteFolderScreen extends StatelessWidget {
  const FavoriteFolderScreen({super.key, required this.folderId});

  final String folderId;

  Future<void> _edit(BuildContext context, LibraryFolder folder) async {
    final store = LibraryScope.read(context);
    final d = await showFolderEditor(context, initial: folder, hint: '');
    if (d == null) return;
    store.updateFavoriteFolder(
      folder.copyWith(
        name: d.name.trim().isEmpty ? folder.name : d.name.trim(),
        description: d.description.trim(),
      ),
    );
  }

  void _toggleShare(BuildContext context, LibraryFolder folder) {
    LibraryScope.read(context)
        .updateFavoriteFolder(folder.copyWith(shared: !folder.shared));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            folder.shared
                ? '"${folder.name}" is no longer shared.'
                : '"${folder.name}" is shared: add it in sagitt.puppy → '
                      'Library → Add from apps.',
          ),
        ),
      );
  }

  static String _offlineStats(OfflineLibrary? offline, String folderId) {
    if (offline == null || !offline.isOffline(folderId)) return '';
    final c = offline.countIn(folderId);
    return c.saved >= c.total
        ? ' · offline'
        : ' · offline ${c.saved}/${c.total}';
  }

  void _toggleOffline(
    BuildContext context,
    OfflineLibrary offline,
    LibraryFolder folder,
  ) {
    final on = !offline.isOffline(folder.id);
    offline.setOffline(folder.id, on);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            on
                ? '"${folder.name}" is downloading to this device. Posts '
                      'you add later follow it.'
                : '"${folder.name}" is no longer kept offline; its files '
                      'are deleted from this device.',
          ),
        ),
      );
  }

  Future<void> _delete(BuildContext context, LibraryFolder folder) async {
    final store = LibraryScope.read(context);
    final nav = ShellNavigation.of(context);
    final choice = await confirmDeleteFavoriteFolder(
      context,
      folder,
      store.favoritesIn(folder.id).length,
    );
    if (choice == null) return;
    nav.closeFolder(folder.id);
    store.deleteFavoriteFolder(folder.id, removePosts: choice.removePosts);
  }

  Future<void> _chooseCover(
    BuildContext context,
    LibraryFolder folder,
    List<Post> posts,
  ) async {
    final store = LibraryScope.read(context);
    final key = await showCoverPicker(
      context,
      posts: posts,
      selectedKey: store.favoriteCover(folder)?.key,
      canReset: folder.coverKey != null,
      resetLabel: 'Use the newest post',
    );
    if (key == null) return;
    store.updateFavoriteFolder(
      folder.copyWith(coverKey: () => key.isEmpty ? null : key),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = LibraryScope.of(context);
    final folder = store.favoriteFolder(folderId);
    if (folder == null) return const SizedBox.shrink();
    final posts = [for (final f in store.favoritesIn(folder.id)) f.post];
    final scope = 'fav-folder-$folderId';
    final offline = OfflineLibrary.instance;

    return SelectableGrid(
      posts: () => posts,
      folderId: folder.id,
      title: folder.name,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: ListenableBuilder(
              listenable: offline ?? store,
              builder: (context, _) => _FolderHeader(
                folder: folder,
                stats:
                    '${posts.length} ${posts.length == 1 ? 'post' : 'posts'}'
                    '${folder.shared ? ' · shared with sagitt.puppy' : ''}'
                    '${_offlineStats(offline, folder.id)}'
                    ' · right-click or long-press a thumbnail to remove it',
                actions: [
                  const SelectPostsButton(),
                  PopupMenuButton<String>(
                    onSelected: (v) => switch (v) {
                      'edit' => _edit(context, folder),
                      'cover' => _chooseCover(context, folder, posts),
                      'share' => _toggleShare(context, folder),
                      'offline' => _toggleOffline(context, offline!, folder),
                      'export' => exportPostsToFolder(
                        context,
                        title: folder.name,
                        posts: posts,
                      ),
                      _ => _delete(context, folder),
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: 'edit',
                        child: Text('Edit name and description'),
                      ),
                      CheckedPopupMenuItem(
                        value: 'share',
                        checked: folder.shared,
                        child: const Text('Share with sagitt.puppy'),
                      ),
                      if (offline != null)
                        CheckedPopupMenuItem(
                          value: 'offline',
                          checked: offline.isOffline(folder.id),
                          child: const Text('Keep offline on this device'),
                        ),
                      PopupMenuItem(
                        value: 'cover',
                        enabled: posts.isNotEmpty,
                        child: const Text('Choose cover'),
                      ),
                      if (postExportSupported)
                        PopupMenuItem(
                          value: 'export',
                          enabled: posts.isNotEmpty,
                          child: const Text('Save as files…'),
                        ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete folder'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (posts.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(
                image: SagittAssets.emptyFavorites,
                title: 'Nothing here yet',
                message:
                    'Click ♥ on a post and pick this folder, or use '
                    '"Move to folder" in the viewer.',
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              sliver: PostSliverGrid(
                posts: posts,
                heroScope: scope,
                onOpen: (i) => Navigator.of(context).push(
                  sagittarixFadeRoute(
                    PostViewer(
                      posts: posts,
                      initialIndex: i,
                      source: null,
                      heroScope: scope,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
