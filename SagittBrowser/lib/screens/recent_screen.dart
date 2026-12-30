import 'package:flutter/material.dart';

import 'package:sagittarix_core/sagittarix_core.dart';

import '../data/library_store.dart';
import '../widgets/post_grid.dart';
import '../widgets/post_selection.dart';
import 'post_viewer.dart';

/// Posts opened in the viewer on this device, newest first.
class RecentScreen extends StatelessWidget {
  const RecentScreen({super.key});

  static Route<void> route() => sagittarixFadeRoute(const RecentScreen());

  Future<void> _clear(BuildContext context) async {
    final seen = LibraryScope.read(context).seen;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear the viewing history?'),
        content: const Text(
          'Every post counts as unseen again on this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (ok == true) seen.clear();
  }

  @override
  Widget build(BuildContext context) {
    final seen = LibraryScope.of(context).seen;
    return ListenableBuilder(
      listenable: seen,
      builder: (context, _) {
        final posts = seen.recent;
        return Scaffold(
          backgroundColor: SagittarixColors.bg,
          appBar: AppBar(
            title: const Text('Recently viewed'),
            actions: [
              IconButton(
                tooltip: 'Clear the viewing history',
                icon: const Icon(Icons.delete_sweep_outlined),
                onPressed: seen.count == 0 ? null : () => _clear(context),
              ),
            ],
          ),
          body: SelectableGrid(
            posts: () => posts,
            title: 'Recently viewed',
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 14),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${posts.length} latest of ${seen.count} seen '
                            'on this device',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        const SelectPostsButton(),
                      ],
                    ),
                  ),
                ),
                if (posts.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Text(
                        'Nothing viewed yet.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                    sliver: PostSliverGrid(
                      posts: posts,
                      heroScope: 'recent',
                      onOpen: (i) => Navigator.of(context).push(
                        sagittarixFadeRoute(
                          PostViewer(
                            posts: posts,
                            initialIndex: i,
                            source: null,
                            heroScope: 'recent',
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
