import 'package:flutter/material.dart';

import '../data/library_store.dart';
import '../models/booru_source.dart';

import 'package:sagittarix_core/sagittarix_core.dart';

import 'shell_navigation.dart';
import '../widgets/cover_image.dart';
import '../widgets/empty_state.dart';
import '../widgets/folder_dialogs.dart';
import '../widgets/post_grid.dart';

/// Following: the user's folders (each a feed of its tags) and the tags that
/// are followed directly, with counts of new posts since the last visit.
class FollowingScreen extends StatefulWidget {
  const FollowingScreen({super.key});

  @override
  State<FollowingScreen> createState() => _FollowingScreenState();
}

class _FollowingScreenState extends State<FollowingScreen> {
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (LibraryScope.read(context).followedPreview.isEmpty) _refresh();
    });
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    await LibraryScope.read(context).refreshFollowed();
    if (mounted) setState(() => _refreshing = false);
  }

  void _open(FollowedTag f) {
    final store = LibraryScope.read(context);
    ShellNavigation.of(context).openSearch(
      f.tag,
      sourceId: f.sourceId,
      onResults: (posts) {
        if (posts.isEmpty) return;
        final current = store.followed.firstWhere(
          (x) => x.key == f.key,
          orElse: () => f,
        );
        store.markSeen(
          current,
          posts.map((p) => p.id).reduce((a, b) => a > b ? a : b),
        );
      },
    );
  }

  Future<void> _addDialog() async {
    final store = LibraryScope.read(context);
    final tag = TextEditingController();
    var source = store.activeSource;
    String? folderId;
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
            title: const Text('Follow a tag'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: tag,
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: 'e.g. landscape',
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
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: folderId,
                  decoration: const InputDecoration(labelText: 'Folder'),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Following (no folder)'),
                    ),
                    for (final f in store.followFolders)
                      DropdownMenuItem(value: f.id, child: Text(f.name)),
                  ],
                  onChanged: (id) => setLocal(() => folderId = id),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(onPressed: submit, child: const Text('Follow')),
            ],
          );
        },
      ),
    );
    final value = tag.text.trim().replaceAll(' ', '_');
    if (ok == true && value.isNotEmpty) {
      store.follow(value, source.id, folderId: folderId);
      _refresh();
    }
  }

  Future<void> _newFolder() async {
    final folder = await createFollowFolder(context);
    if (folder != null && mounted) {
      ShellNavigation.of(context).openFollowFolder(folder.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = LibraryScope.of(context);
    final followed = store.followed;
    final folders = store.followFolders;
    final direct = store.unfiledFollowed;
    final t = Theme.of(context).textTheme;
    var order = 0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Text(
              '${followed.length} ${followed.length == 1 ? 'tag' : 'tags'} · '
              '${folders.length} ${folders.length == 1 ? 'folder' : 'folders'}'
              ' · new posts since your last visit',
              style: t.bodySmall,
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: _refreshing ? null : _refresh,
                  icon: _refreshing
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh),
                ),
                OutlinedButton.icon(
                  onPressed: _newFolder,
                  icon: const Icon(Icons.create_new_folder_outlined),
                  label: const Text('New folder'),
                ),
                FilledButton.icon(
                  onPressed: _addDialog,
                  icon: const Icon(Icons.add),
                  label: const Text('Add'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (followed.isEmpty && folders.isEmpty)
          EmptyState(
            image: SagittAssets.emptyFollowing,
            title: 'Nothing followed yet',
            message:
                'Follow a tag to see how many new posts it got since your '
                'last visit, or make a folder: a feed of several tags at once. '
                'Add tags here or click a tag in the post viewer and choose '
                '"Follow".',
            action: FilledButton.icon(
              onPressed: _addDialog,
              icon: const Icon(Icons.add),
              label: const Text('Follow a tag'),
            ),
          ),
        if (folders.isNotEmpty) ...[
          Text('FOLDERS', style: t.labelSmall?.copyWith(letterSpacing: 1.4)),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, c) {
              const gap = 12.0;
              final cols = ((c.maxWidth + gap) / (300 + gap)).floor().clamp(
                1,
                4,
              );
              final width = (c.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final f in folders)
                    SizedBox(
                      width: width,
                      child: Reveal(
                        order: ++order,
                        child: _FolderCard(
                          folder: f,
                          onOpen: () =>
                              ShellNavigation.of(context)
                                  .openFollowFolder(f.id),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 22),
        ],
        if (direct.isNotEmpty) ...[
          Text('TAGS', style: t.labelSmall?.copyWith(letterSpacing: 1.4)),
          const SizedBox(height: 10),
        ],
        for (final f in direct) ...[
          Reveal(
            order: ++order,
            child: _FollowedCard(follow: f, onOpen: () => _open(f)),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

/// A Following folder: name, description, its tags and fresh thumbnails.
class _FolderCard extends StatelessWidget {
  const _FolderCard({required this.folder, required this.onOpen});

  final LibraryFolder folder;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final store = LibraryScope.of(context);
    final tags = store.followedIn(folder.id);
    final fresh = store.folderNewCount(folder.id);
    final t = Theme.of(context).textTheme;
    final preview = store.folderPreview(folder.id);

    return GlassBox(
      glow: fresh > 0,
      onTap: onOpen,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.folder_rounded, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  folder.name,
                  style: t.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (fresh > 0)
                FolderBadge(label: '$fresh new', accent: true)
              else
                FolderBadge(
                  label: '${tags.length} ${tags.length == 1 ? 'tag' : 'tags'}',
                ),
            ],
          ),
          if (folder.description.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              folder.description,
              style: t.bodySmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          const SizedBox(height: 10),
          SizedBox(
            height: folder.coverPost != null ? 140 : 84,
            child: folder.coverPost != null
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox.expand(
                      child: CoverImage(folder.coverPost!),
                    ),
                  )
                : preview.isEmpty
                ? Center(
                    child: Text(
                      tags.isEmpty
                          ? 'No tags yet – open to add some'
                          : tags.map((f) => f.tag).join(' · '),
                      style: t.bodySmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                    ),
                  )
                : Row(
                    children: [
                      for (final (i, p) in preview.indexed) ...[
                        if (i > 0) const SizedBox(width: 6),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: SizedBox.expand(
                              child: NetImage(p.previewUrl),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
          if (tags.isNotEmpty && preview.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              tags.map((f) => f.tag).join(' · '),
              style: t.bodySmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}

class _FollowedCard extends StatelessWidget {
  const _FollowedCard({required this.follow, required this.onOpen});

  final FollowedTag follow;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final store = LibraryScope.of(context);
    final posts = (store.followedPreview[follow.key] ?? const [])
        .where(store.isVisible)
        .take(8)
        .toList();
    final fresh = store.newCount(follow);
    final accent = Theme.of(context).colorScheme.primary;
    final t = Theme.of(context).textTheme;

    return GlassBox(
      glow: fresh > 0,
      onTap: onOpen,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(follow.tag, style: t.titleMedium),
                    Text(
                      store.sourceById(follow.sourceId).name,
                      style: t.bodySmall,
                    ),
                  ],
                ),
              ),
              if (fresh > 0)
                NeonPulse(
                  radius: 20,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      fresh >= 30 ? '30+ new' : '$fresh new',
                      style: const TextStyle(
                        color: SagittarixColors.onAccent,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'remove') {
                    store.toggleFollow(follow.tag, follow.sourceId);
                  } else {
                    addFollowToFolder(context, follow);
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'folder',
                    child: Text('Add to folder…'),
                  ),
                  const PopupMenuItem(value: 'remove', child: Text('Unfollow')),
                ],
              ),
            ],
          ),
          if (posts.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 96,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: posts.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) => ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 96 * posts[i].aspect.clamp(.6, 1.6),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        NetImage(posts[i].previewUrl),
                        if (follow.lastSeenId != 0 &&
                            posts[i].id > follow.lastSeenId)
                          Positioned(
                            right: 4,
                            top: 4,
                            child: Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: accent,
                                shape: BoxShape.circle,
                                boxShadow: accentGlow(accent, .8, 8),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
