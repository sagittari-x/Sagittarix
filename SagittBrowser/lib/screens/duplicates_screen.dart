import 'package:flutter/material.dart';

import 'package:sagittarix_core/sagittarix_core.dart';

import '../data/library_store.dart';
import '../widgets/post_grid.dart';

/// Favorites holding the same file (by MD5) from several sites: pick the copy
/// to keep per group, or merge them all keeping the biggest file.
class DuplicatesScreen extends StatelessWidget {
  const DuplicatesScreen({super.key});

  static Route<void> route() => sagittarixFadeRoute(const DuplicatesScreen());

  void _mergeAll(BuildContext context) {
    final removed = LibraryScope.read(context).mergeAllDuplicates();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '$removed ${removed == 1 ? 'copy' : 'copies'} removed, one of each kept.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = LibraryScope.of(context);
    final groups = store.duplicateFavorites;
    final t = Theme.of(context).textTheme;
    final copies = groups.fold(0, (n, g) => n + g.length - 1);
    return Scaffold(
      backgroundColor: SagittarixColors.bg,
      appBar: AppBar(
        title: const Text('Duplicates'),
        actions: [
          if (groups.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              // The whole label does not fit next to the title on a phone.
              child: MediaQuery.sizeOf(context).width < 560
                  ? IconButton(
                      tooltip: 'Keep the best of each ($copies)',
                      onPressed: () => _mergeAll(context),
                      icon: const Icon(Icons.merge_type),
                    )
                  : FilledButton.icon(
                      onPressed: () => _mergeAll(context),
                      icon: const Icon(Icons.merge_type),
                      label: Text('Keep the best of each ($copies)'),
                    ),
            ),
        ],
      ),
      body: groups.isEmpty
          ? Center(child: Text('No file is saved twice.', style: t.bodySmall))
          : ListView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              children: [
                Text(
                  'The same file saved from several sites. The biggest file '
                  'comes first; keeping one moves it into a folder another '
                  'copy was in.',
                  style: t.bodySmall,
                ),
                const SizedBox(height: 16),
                for (final g in groups)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: GlassBox(
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          for (final f in g)
                            SizedBox(
                              width: 160,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: SizedBox(
                                      height: 160,
                                      width: 160,
                                      child: NetImage(f.post.previewUrl),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${store.sourceById(f.post.sourceId).name}'
                                    ' #${f.post.id}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    '${f.post.width}×${f.post.height} · '
                                    '${f.folderId == null ? 'no folder' : store.favoriteFolder(f.folderId!)?.name ?? 'folder'}',
                                    style: t.bodySmall,
                                  ),
                                  const SizedBox(height: 4),
                                  OutlinedButton(
                                    onPressed: () => store.keepOneOf(g, f),
                                    child: const Text('Keep this one'),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
