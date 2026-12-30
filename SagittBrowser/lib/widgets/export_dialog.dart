import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/post_export.dart';
import '../models/post.dart';

/// Asks for a folder on the device and saves [posts] there as files, showing
/// the progress in a dialog.
Future<void> exportPostsToFolder(
  BuildContext context, {
  required String title,
  required List<Post> posts,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final ExportTarget? target;
  try {
    target = await pickExportTarget();
  } on PlatformException catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text('Could not open the folder picker: ${e.message}')),
    );
    return;
  }
  if (target == null || !context.mounted) return;
  final export = PostExport(posts: posts, target: target);
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ExportDialog(title: title, export: export),
  );
}

class _ExportDialog extends StatefulWidget {
  const _ExportDialog({required this.title, required this.export});

  final String title;
  final PostExport export;

  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<_ExportDialog> {
  @override
  void initState() {
    super.initState();
    widget.export.run();
  }

  // The dialog can only close once the export has finished.
  @override
  void dispose() {
    widget.export.progress.dispose();
    super.dispose();
  }

  List<Widget> _summary(ExportProgress p, TextTheme t) => [
    if (p.cancelled) Text('Stopped.', style: t.bodyMedium),
    Text('${p.saved} saved', style: t.bodyMedium),
    if (p.skipped > 0)
      Text('${p.skipped} already in the folder', style: t.bodyMedium),
    if (p.failed > 0)
      Text('${p.failed} failed', style: t.bodyMedium),
    if (p.firstError != null) ...[
      const SizedBox(height: 8),
      Text('Problem: ${p.firstError}', style: t.bodySmall),
    ],
    if (p.failed > 0 || p.cancelled || p.processed < p.total) ...[
      const SizedBox(height: 8),
      Text(
        'Save to the same folder again to get the missing files.',
        style: t.bodySmall,
      ),
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ValueListenableBuilder(
      valueListenable: widget.export.progress,
      builder: (context, p, _) => PopScope(
        canPop: p.finished,
        child: AlertDialog(
          title: Text('Save "${widget.title}" as files'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.export.target.label, style: t.bodySmall),
                const SizedBox(height: 12),
                if (p.finished)
                  ..._summary(p, t)
                else ...[
                  LinearProgressIndicator(
                    value: p.total == 0 ? null : p.processed / p.total,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    p.cancelled
                        ? 'Stopping…'
                        : '${p.processed} of ${p.total}',
                    style: t.bodySmall,
                  ),
                ],
              ],
            ),
          ),
          actions: [
            if (p.finished)
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Close'),
              )
            else
              TextButton(
                onPressed: p.cancelled ? null : widget.export.cancel,
                child: const Text('Cancel'),
              ),
          ],
        ),
      ),
    );
  }
}
