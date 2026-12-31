import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../data/library_store.dart';
import '../models/post.dart';
import 'post_grid.dart';

/// Name and description typed into [showFolderEditor].
typedef FolderDetails = ({String name, String description});

/// Dialog to create a folder or edit its name and description.
Future<FolderDetails?> showFolderEditor(
  BuildContext context, {
  LibraryFolder? initial,
  required String hint,
}) async {
  final name = TextEditingController(text: initial?.name ?? '');
  final description = TextEditingController(text: initial?.description ?? '');
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text(initial == null ? 'New folder' : 'Edit folder'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              autofocus: true,
              decoration: InputDecoration(labelText: 'Name', hintText: hint),
              onSubmitted: (_) => Navigator.of(context).pop(true),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: description,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(initial == null ? 'Create' : 'Save'),
        ),
      ],
    ),
  );
  if (ok != true) return null;
  return (name: name.text, description: description.text);
}

Future<bool> confirmDeleteFolder(
  BuildContext context,
  LibraryFolder folder,
  String whatHappens,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "${folder.name}"?'),
        content: Text(whatHappens),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    ) ==
    true;

/// Confirms deleting a favorites folder and asks what happens to its
/// [postCount] posts. Null when cancelled; keeping the posts is the default.
Future<({bool removePosts})?> confirmDeleteFavoriteFolder(
  BuildContext context,
  LibraryFolder folder,
  int postCount,
) {
  var removePosts = false;
  return showDialog<({bool removePosts})>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setLocal) => AlertDialog(
        title: Text('Delete "${folder.name}"?'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                [
                  if (postCount > 0)
                    removePosts
                        ? 'Its posts will be removed from your favorites. '
                              'This can not be undone.'
                        : 'Its posts stay in your favorites, without a folder.',
                  if (folder.shared)
                    'It also stops being shared with sagitt.puppy.',
                  if (postCount == 0 && !folder.shared) 'The folder is empty.',
                ].join(' '),
              ),
              if (postCount > 0) ...[
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: removePosts,
                  onChanged: (v) => setLocal(() => removePosts = v ?? false),
                  title: Text(
                    postCount == 1
                        ? 'Also remove its 1 post from favorites'
                        : 'Also remove its $postCount posts from favorites',
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(context).pop((removePosts: removePosts)),
            child: const Text('Delete'),
          ),
        ],
      ),
    ),
  );
}

/// Bottom sheet listing [folders]. Completes with the chosen folder id,
/// `(id: null)` for [noneLabel], or null when dismissed.
Future<({String? id})?> pickFolder(
  BuildContext context, {
  required String title,
  required List<LibraryFolder> folders,
  required String? noneLabel,
  required Future<LibraryFolder?> Function() create,
  String? current,
  Set<String> disabled = const {},
}) => showModalBottomSheet<({String? id})>(
  context: context,
  isScrollControlled: true,
  builder: (sheet) => SafeArea(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(sheet).height * .7,
      ),
      child: ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Text(title, style: Theme.of(sheet).textTheme.titleMedium),
          ),
          if (noneLabel != null)
            ListTile(
              leading: const Icon(Icons.inbox_outlined),
              title: Text(noneLabel),
              trailing: current == null ? const Icon(Icons.check) : null,
              onTap: () => Navigator.of(sheet).pop((id: null)),
            ),
          for (final f in folders)
            ListTile(
              enabled: !disabled.contains(f.id),
              leading: const Icon(Icons.folder_outlined),
              title: Text(f.name),
              subtitle: f.description.isEmpty
                  ? null
                  : Text(
                      f.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
              trailing: current == f.id || disabled.contains(f.id)
                  ? const Icon(Icons.check)
                  : null,
              onTap: () => Navigator.of(sheet).pop((id: f.id)),
            ),
          ListTile(
            leading: const Icon(Icons.create_new_folder_outlined),
            title: const Text('New folder…'),
            onTap: () async {
              final folder = await create();
              if (folder != null && sheet.mounted) {
                Navigator.of(sheet).pop((id: folder.id));
              }
            },
          ),
        ],
      ),
    ),
  ),
);

Future<LibraryFolder?> createFollowFolder(BuildContext context) async {
  final store = LibraryScope.read(context);
  final d = await showFolderEditor(context, hint: 'e.g. femboy');
  if (d == null) return null;
  return store.createFollowFolder(d.name, d.description);
}

Future<LibraryFolder?> createFavoriteFolder(BuildContext context) async {
  final store = LibraryScope.read(context);
  final d = await showFolderEditor(context, hint: 'e.g. wallpapers');
  if (d == null) return null;
  return store.createFavoriteFolder(d.name, d.description);
}

/// Grid of [posts] to pick a folder cover from. Completes with the post key,
/// '' for [resetLabel], or null when cancelled.
Future<String?> showCoverPicker(
  BuildContext context, {
  required List<Post> posts,
  required String? selectedKey,
  required bool canReset,
  required String resetLabel,
}) => showDialog<String>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('Choose a cover'),
    content: SizedBox(
      width: 560,
      height: 440,
      child: GridView.builder(
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 130,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
        ),
        itemCount: posts.length,
        itemBuilder: (_, i) {
          final selected = selectedKey == posts[i].key;
          return InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => Navigator.of(context).pop(posts[i].key),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  width: 3,
                  color: selected
                      ? Theme.of(context).colorScheme.primary
                      : Colors.transparent,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(7),
                child: NetImage(posts[i].previewUrl),
              ),
            ),
          );
        },
      ),
    ),
    actions: [
      if (canReset)
        TextButton(
          onPressed: () => Navigator.of(context).pop(''),
          child: Text(resetLabel),
        ),
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
    ],
  ),
);

/// Artists, characters and copyrights go straight into Following.
bool followsDirectly(TagCategory? c) =>
    c == TagCategory.artist ||
    c == TagCategory.character ||
    c == TagCategory.copyright;

/// Follows [tag]: artists, characters and copyrights directly into
/// Following (with an "Add to folder" shortcut), any other tag into a folder
/// picked by the user.
Future<void> followTag(
  BuildContext context,
  String tag,
  String sourceId, {
  TagCategory? category,
}) async {
  final store = LibraryScope.read(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final kind = category ?? store.tagCategory(tag, sourceId);
  if (followsDirectly(kind)) {
    store.follow(tag, sourceId);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Following "$tag"'),
          // A snackbar with an action stays until dismissed by default; this
          // one must go away on its own (it covers the pager).
          persist: false,
          duration: const Duration(seconds: 4),
          showCloseIcon: true,
          action: SnackBarAction(
            label: 'Add to folder',
            onPressed: () {
              final f = store.followOf(tag, sourceId);
              if (f != null && context.mounted) {
                addFollowToFolder(context, f);
              }
            },
          ),
        ),
      );
    return;
  }
  final choice = await pickFolder(
    context,
    title: 'Follow "$tag" in…',
    folders: store.followFolders,
    noneLabel: 'Following (no folder)',
    create: () => createFollowFolder(context),
  );
  if (choice == null) return;
  store.follow(tag, sourceId, folderId: choice.id);
  final name = choice.id == null
      ? 'Following'
      : store.followFolder(choice.id!)?.name;
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('Following "$tag" in $name')));
}

/// Follow button behaviour: unfollow when followed, else [followTag].
Future<void> toggleFollowTag(
  BuildContext context,
  String tag,
  String sourceId, {
  TagCategory? category,
}) async {
  final store = LibraryScope.read(context);
  if (store.isFollowing(tag, sourceId)) {
    store.toggleFollow(tag, sourceId);
    return;
  }
  await followTag(context, tag, sourceId, category: category);
}

/// Adds an already followed tag to one more folder.
Future<void> addFollowToFolder(BuildContext context, FollowedTag f) async {
  final store = LibraryScope.read(context);
  final choice = await pickFolder(
    context,
    title: 'Add "${f.tag}" to…',
    folders: store.followFolders,
    noneLabel: null,
    disabled: f.folderIds,
    create: () => createFollowFolder(context),
  );
  if (choice?.id == null) return;
  store.follow(f.tag, f.sourceId, folderId: choice!.id);
}

/// ♥ behaviour: removes a favorite, else saves the post – straight away
/// while there are no folders, otherwise into the folder the user picks.
Future<bool?> toggleFavoritePost(BuildContext context, Post post) async {
  final store = LibraryScope.read(context);
  if (store.isFavorite(post)) {
    store.removeFavorite(post);
    return false;
  }
  // The same file may already be saved from another site.
  final copy = store.sameFileFavorite(post);
  if (copy != null) {
    final folder = copy.folderId == null
        ? 'Favorites'
        : store.favoriteFolder(copy.folderId!)?.name ?? 'a folder';
    final again = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Already saved'),
        content: Text(
          'This exact file is in $folder, saved from '
          '${store.sourceById(copy.post.sourceId).name} (#${copy.post.id}).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Keep one'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Save it again'),
          ),
        ],
      ),
    );
    if (again != true || !context.mounted) return null;
  }
  if (store.favoriteFolders.isEmpty) {
    store.saveFavorite(post, null);
    return true;
  }
  final choice = await pickFolder(
    context,
    title: 'Save to…',
    folders: store.favoriteFolders,
    noneLabel: 'Favorites (no folder)',
    create: () => createFavoriteFolder(context),
  );
  if (choice == null) return null;
  store.saveFavorite(post, choice.id);
  return true;
}

/// Moves a favorite (or saves a post) into another folder.
Future<void> moveFavorite(BuildContext context, Post post) async {
  final store = LibraryScope.read(context);
  final choice = await pickFolder(
    context,
    title: 'Move to…',
    folders: store.favoriteFolders,
    noneLabel: 'Favorites (no folder)',
    current: store.favoriteOf(post)?.folderId,
    create: () => createFavoriteFolder(context),
  );
  if (choice == null) return;
  store.saveFavorite(post, choice.id);
}

/// Small tag used on folder cards (e.g. "4 tags", "12 new").
class FolderBadge extends StatelessWidget {
  const FolderBadge({super.key, required this.label, this.accent = false});

  final String label;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: accent ? color : SagittarixColors.glass,
        borderRadius: BorderRadius.circular(20),
        border: accent ? null : Border.all(color: SagittarixColors.glassBorder),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: accent ? SagittarixColors.onAccent : SagittarixColors.muted,
        ),
      ),
    );
  }
}
