import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:sagittarix_core/sagittarix_core.dart';

import '../data/library_store.dart';
import '../data/post_export.dart';
import '../models/post.dart';
import '../screens/shell_navigation.dart';
import 'export_dialog.dart';
import 'folder_dialogs.dart';

/// Posts picked in a grid for a bulk action.
class PostSelection extends ChangeNotifier {
  final Map<String, Post> _picked = {};
  bool _on = false;

  /// While on, a tap on a thumbnail picks it instead of opening it.
  bool get active => _on;
  int get count => _picked.length;
  List<Post> get posts => _picked.values.toList();
  bool contains(Post p) => _picked.containsKey(p.key);

  void start() {
    if (_on) return;
    _on = true;
    notifyListeners();
  }

  void toggle(Post p) {
    _on = true;
    if (_picked.remove(p.key) == null) _picked[p.key] = p;
    notifyListeners();
  }

  void selectAll(Iterable<Post> posts) {
    _on = true;
    for (final p in posts) {
      _picked[p.key] = p;
    }
    notifyListeners();
  }

  void clear() {
    if (!_on && _picked.isEmpty) return;
    _picked.clear();
    _on = false;
    notifyListeners();
  }
}

/// Gives the grids below it a [PostSelection].
class PostSelectionScope extends InheritedNotifier<PostSelection> {
  const PostSelectionScope({
    super.key,
    required PostSelection selection,
    required super.child,
  }) : super(notifier: selection);

  static PostSelection? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<PostSelectionScope>()
      ?.notifier;
}

/// Wraps a screen with grids: owns the selection, shows the bulk-action bar
/// at the bottom while picking, and leaves picking with Esc.
///
/// [posts] are the posts on screen ("Select all"). [folderId] is set inside
/// a favorites folder, for "Remove from folder".
class SelectableGrid extends StatefulWidget {
  const SelectableGrid({
    super.key,
    required this.posts,
    required this.child,
    this.folderId,
    this.title = 'Selected posts',
    this.barBottom = 18,
  });

  /// Space under the bar (raised above a pinned pager).
  final double barBottom;

  final List<Post> Function() posts;
  final Widget child;
  final String? folderId;
  final String title;

  @override
  State<SelectableGrid> createState() => _SelectableGridState();
}

class _SelectableGridState extends State<SelectableGrid> {
  final _selection = PostSelection();
  ShellNavigation? _shell;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shell?.backHandlers.remove(_stopPicking);
    // A page of its own (not inside the shell) gets the back button itself.
    _shell = (ModalRoute.of(context)?.isFirst ?? false)
        ? ShellNavigation.maybeOf(context)
        : null;
    _shell?.backHandlers.add(_stopPicking);
  }

  /// Back ends picking, when this grid is the one on screen.
  bool _stopPicking() {
    if (!_selection.active || !Visibility.of(context)) return false;
    _selection.clear();
    return true;
  }

  @override
  void dispose() {
    _shell?.backHandlers.remove(_stopPicking);
    _selection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PostSelectionScope(
    selection: _selection,
    child: ListenableBuilder(
      listenable: _selection,
      builder: (context, child) => PopScope(
        canPop: !_selection.active || !Visibility.of(context),
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _shell == null) _stopPicking();
        },
        child: child!,
      ),
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): _selection.clear,
        },
        child: Stack(
          children: [
            Positioned.fill(child: widget.child),
            Positioned(
              left: 16,
              right: 16,
              bottom: widget.barBottom,
              child: ListenableBuilder(
                listenable: _selection,
                builder: (context, _) => _selection.active
                    ? Center(
                        child: _SelectionBar(
                          selection: _selection,
                          posts: widget.posts,
                          folderId: widget.folderId,
                          title: widget.title,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Button that starts picking posts in the surrounding [SelectableGrid].
class SelectPostsButton extends StatelessWidget {
  const SelectPostsButton({super.key});

  @override
  Widget build(BuildContext context) {
    final selection = PostSelectionScope.maybeOf(context);
    if (selection == null) return const SizedBox.shrink();
    return IconButton(
      tooltip: selection.active
          ? 'Stop selecting (Esc)'
          : 'Select posts (or Ctrl+click a thumbnail)',
      isSelected: selection.active,
      icon: const Icon(Icons.checklist_rounded),
      onPressed: selection.active ? selection.clear : selection.start,
    );
  }
}

class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.selection,
    required this.posts,
    required this.folderId,
    required this.title,
  });

  final PostSelection selection;
  final List<Post> Function() posts;
  final String? folderId;
  final String title;

  static String _posts(int n) => '$n ${n == 1 ? 'post' : 'posts'}';

  void _done(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
    selection.clear();
  }

  Future<void> _move(BuildContext context) async {
    final store = LibraryScope.read(context);
    final picked = selection.posts;
    final choice = await pickFolder(
      context,
      title: 'Save ${_posts(picked.length)} to…',
      folders: store.favoriteFolders,
      noneLabel: 'Favorites (no folder)',
      create: () => createFavoriteFolder(context),
    );
    if (choice == null || !context.mounted) return;
    store.saveFavorites(picked, choice.id);
    final name = choice.id == null
        ? 'Favorites'
        : store.favoriteFolder(choice.id!)?.name ?? 'the folder';
    _done(context, '${_posts(picked.length)} saved to $name.');
  }

  void _unfavorite(BuildContext context) {
    final picked = selection.posts;
    LibraryScope.read(context).removeFavorites(picked);
    _done(context, '${_posts(picked.length)} removed from favorites.');
  }

  void _outOfFolder(BuildContext context) {
    final picked = selection.posts;
    LibraryScope.read(context).saveFavorites(picked, null);
    _done(context, '${_posts(picked.length)} moved out of the folder.');
  }

  Future<void> _export(BuildContext context) async {
    final picked = selection.posts;
    await exportPostsToFolder(context, title: title, posts: picked);
    selection.clear();
  }

  @override
  Widget build(BuildContext context) {
    final store = LibraryScope.of(context);
    final n = selection.count;
    final anyFavorite = selection.posts.any(store.isFavorite);
    return FrostedPanel(
      radius: SagittarixShapes.radius,
      border: Border.all(color: SagittarixColors.glassBorder),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Stop selecting (Esc)',
                icon: const Icon(Icons.close),
                onPressed: selection.clear,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  n == 0 ? 'Tap posts to select' : '$n selected',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                tooltip: 'Select all on screen',
                icon: const Icon(Icons.select_all),
                onPressed: () => selection.selectAll(posts()),
              ),
              IconButton(
                tooltip: 'Save to favorites / move to folder',
                icon: const Icon(Icons.drive_file_move_outline),
                onPressed: n == 0 ? null : () => _move(context),
              ),
              if (folderId != null)
                IconButton(
                  tooltip: 'Move out of this folder',
                  icon: const Icon(Icons.folder_off_outlined),
                  onPressed: n == 0 ? null : () => _outOfFolder(context),
                ),
              IconButton(
                tooltip: 'Remove from favorites',
                icon: const Icon(Icons.heart_broken_outlined),
                onPressed: n == 0 || !anyFavorite
                    ? null
                    : () => _unfavorite(context),
              ),
              if (postExportSupported)
                IconButton(
                  tooltip: 'Save as files…',
                  icon: const Icon(Icons.download_outlined),
                  onPressed: n == 0 ? null : () => _export(context),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
