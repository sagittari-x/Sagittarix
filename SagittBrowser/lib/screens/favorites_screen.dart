import 'package:flutter/material.dart';

import '../data/library_store.dart';
import '../models/post.dart';

import 'package:sagittarix_core/sagittarix_core.dart';

import '../widgets/empty_state.dart';
import '../widgets/cover_image.dart';
import '../widgets/folder_dialogs.dart';
import '../widgets/post_grid.dart';
import '../widgets/post_selection.dart';
import 'duplicates_screen.dart';
import 'recent_screen.dart';
import 'post_viewer.dart';
import 'shell_navigation.dart';

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  String? _sourceId;
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final store = LibraryScope.of(context);
    final all = store.favorites;
    final folders = store.favoriteFolders;
    final usedSources = {for (final f in all) f.post.sourceId};
    final words = _filter.toLowerCase().split(' ').where((w) => w.isNotEmpty);
    final List<Post> posts = [
      for (final f in all)
        if ((_sourceId == null || f.post.sourceId == _sourceId) &&
            words.every((w) => f.post.allTags.any((t) => t.contains(w))))
          f.post,
    ];

    return SelectableGrid(
      posts: () => posts,
      title: 'Favorites',
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Text and buttons wrap, so narrow phones never overflow.
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${all.length} saved on this device · long-press or '
                        'right-click a thumbnail to remove it',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (store.duplicateFavorites.isNotEmpty)
                        TextButton.icon(
                          onPressed: () =>
                              Navigator.of(context)
                                  .push(DuplicatesScreen.route()),
                          icon: const Icon(Icons.copy_all_outlined, size: 18),
                          label: Text(
                            '${store.duplicateFavorites.length} '
                            '${store.duplicateFavorites.length == 1 ? 'duplicate' : 'duplicates'}',
                          ),
                        ),
                      const SelectPostsButton(),
                      IconButton(
                        tooltip: 'Recently viewed',
                        icon: const Icon(Icons.history),
                        onPressed: () =>
                            Navigator.of(context).push(RecentScreen.route()),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final folder = await createFavoriteFolder(context);
                          if (folder != null && context.mounted) {
                            ShellNavigation.of(context)
                                .openFavoriteFolder(folder.id);
                          }
                        },
                        icon: const Icon(Icons.create_new_folder_outlined),
                        label: const Text('New folder'),
                      ),
                    ],
                  ),
                  if (folders.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _FolderShelf(folders: folders),
                    const SizedBox(height: 18),
                    Text(
                      'ALL FAVORITES',
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(letterSpacing: 1.4),
                    ),
                  ],
                  const SizedBox(height: 14),
                  TextField(
                    onChanged: (v) => setState(() => _filter = v),
                    decoration: const InputDecoration(
                      hintText: 'Filter by tags',
                      prefixIcon: Icon(Icons.filter_list, size: 20),
                    ),
                  ),
                  if (usedSources.length > 1) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('All'),
                          selected: _sourceId == null,
                          onSelected: (_) => setState(() => _sourceId = null),
                        ),
                        for (final id in usedSources)
                          ChoiceChip(
                            label: Text(store.sourceById(id).name),
                            selected: _sourceId == id,
                            onSelected: (_) => setState(() => _sourceId = id),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (posts.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: all.isEmpty
                  ? const EmptyState(
                      image: SagittAssets.emptyFavorites,
                      title: 'No favorites yet',
                      message:
                          'Click ♥ in the viewer, press F, or long-press / '
                          'right-click a thumbnail to save a post here.',
                    )
                  : Center(
                      child: Text(
                        'Nothing matches the filter.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              sliver: PostSliverGrid(
                posts: posts,
                heroScope: 'favorites',
                onOpen: (i) => Navigator.of(context).push(
                  sagittarixFadeRoute(
                    PostViewer(
                      posts: posts,
                      initialIndex: i,
                      source: null,
                      heroScope: 'favorites',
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

/// Favorites folders as cover cards.
class _FolderShelf extends StatelessWidget {
  const _FolderShelf({required this.folders});

  final List<LibraryFolder> folders;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      const gap = 12.0;
      final cols = ((c.maxWidth + gap) / (190 + gap)).floor().clamp(2, 6);
      final width = (c.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final (i, f) in folders.indexed)
            SizedBox(
              width: width,
              child: Reveal(
                order: i + 1,
                child: _FavoriteFolderCard(folder: f),
              ),
            ),
        ],
      );
    },
  );
}

class _FavoriteFolderCard extends StatefulWidget {
  const _FavoriteFolderCard({required this.folder});

  final LibraryFolder folder;

  @override
  State<_FavoriteFolderCard> createState() => _FavoriteFolderCardState();
}

class _FavoriteFolderCardState extends State<_FavoriteFolderCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final store = LibraryScope.of(context);
    final folder = widget.folder;
    final cover = store.favoriteCover(folder);
    final count = store.favoritesIn(folder.id).length;
    final accent = Theme.of(context).colorScheme.primary;
    const radius = BorderRadius.all(Radius.circular(16));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: () => ShellNavigation.of(context).openFavoriteFolder(folder.id),
        child: AnimatedContainer(
          duration: sxMs(200),
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(
            0,
            _hover && sagittarixMotion ? -4 : 0,
            0,
          ),
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: _hover
                  ? accent.withValues(alpha: .6)
                  : SagittarixColors.glassBorder,
            ),
            boxShadow: _hover ? accentGlow(accent, .3, 22) : null,
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: AspectRatio(
              aspectRatio: .8,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (cover != null)
                    CoverImage(cover)
                  else
                    Container(
                      color: SagittarixColors.glass,
                      child: const Icon(Icons.folder_outlined, size: 40),
                    ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [.45, 1],
                        colors: [Colors.transparent, Color(0xE6000000)],
                      ),
                    ),
                  ),
                  if (folder.shared)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Tooltip(
                        message: 'Shared with sagitt.puppy',
                        child: Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: accent,
                            shape: BoxShape.circle,
                            boxShadow: accentGlow(accent, .5, 10),
                          ),
                          child: const Icon(
                            Icons.share_rounded,
                            size: 14,
                            color: SagittarixColors.onAccent,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 10,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          folder.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          folder.description.isEmpty
                              ? '$count ${count == 1 ? 'post' : 'posts'}'
                              : '$count ${count == 1 ? 'post' : 'posts'} · '
                                    '${folder.description}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xCCFFFFFF),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
