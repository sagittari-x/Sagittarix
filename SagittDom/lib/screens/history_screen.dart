import 'dart:io';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:sagittarix_core/dom_link.dart' show isProofVideo;
import 'package:sagittarix_core/sagittarix_core.dart';

import '../app/dom_theme.dart';
import '../models/models.dart';
import '../widgets/common.dart';

enum _Filter { all, them, you, discipline, lock }

const _filterLabels = {
  _Filter.all: 'All',
  _Filter.them: 'Them',
  _Filter.you: 'You',
  _Filter.discipline: 'Discipline',
  _Filter.lock: 'Lock',
};

bool _shows(_Filter filter, HistoryKind kind) => switch (filter) {
  _Filter.all => true,
  _Filter.them =>
    kind == HistoryKind.done ||
        kind == HistoryKind.skipped ||
        kind == HistoryKind.expired ||
        kind == HistoryKind.safety,
  _Filter.you => kind == HistoryKind.dom,
  _Filter.discipline =>
    kind == HistoryKind.punishment || kind == HistoryKind.reward,
  _Filter.lock => kind == HistoryKind.lock,
};

/// What the sub did, and what you did to them.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  _Filter _filter = _Filter.all;

  @override
  Widget build(BuildContext context) {
    final dom = context.dom;
    final now = DateTime.now();
    final entries = [
      for (final e in dom.history)
        if (_shows(_filter, e.kind)) e,
    ];
    return DomPage(
      banner: const SectionBanner(
        art: 'card_history',
        eyebrow: 'THE RECORD',
        title: 'What they did',
        text:
            'Every order done, skipped or left to expire, every punishment, '
            'reward and change to the lock. Nothing is hidden from you.',
      ),
      children: [
        PillTabs<_Filter>(
          value: _filter,
          options: _filterLabels,
          onChanged: (value) => setState(() => _filter = value),
        ),
        GlassSurface(
          child: Column(
            children: [
              if (entries.isEmpty)
                const GlassEmptyState(
                  title: 'Nothing here',
                  message: 'Nothing of this kind yet.',
                ),
              for (final entry in entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 18,
                    backgroundColor: domAccent.withValues(alpha: .16),
                    child: Icon(
                      _icon(entry.kind),
                      size: 18,
                      color: accentLight(domAccent),
                    ),
                  ),
                  title: Text(entry.text),
                  subtitle: Text(
                    ago(entry.at, now),
                    style: const TextStyle(color: SagittarixColors.muted),
                  ),
                  trailing: entry.proofId.isEmpty || dom.isDemo
                      ? null
                      : OutlinedButton.icon(
                          onPressed: () => _showProof(context, entry),
                          icon: const Icon(Icons.photo_rounded, size: 16),
                          label: const Text('Proof'),
                        ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

Future<void> _showProof(BuildContext context, HistoryEntry entry) {
  final picture = context.readDom.proof(entry.proofId);
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(entry.text),
      content: SizedBox(
        width: 520,
        child: FutureBuilder(
          future: picture,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const SizedBox(
                height: 200,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final bytes = snapshot.data;
            if (snapshot.hasError || bytes == null) {
              return Text(
                snapshot.hasError
                    ? 'Could not get it: ${snapshot.error}'
                    : 'Not on their device anymore. Make them take a new one.',
              );
            }
            return ClipRRect(
              borderRadius: SagittarixShapes.smallRadius,
              child: isProofVideo(bytes)
                  ? _ProofVideo(bytes: bytes)
                  : InteractiveViewer(child: Image.memory(bytes)),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

IconData _icon(HistoryKind kind) => switch (kind) {
  HistoryKind.done => Icons.check_circle_rounded,
  HistoryKind.skipped => Icons.do_not_disturb_on_rounded,
  HistoryKind.expired => Icons.timer_off_rounded,
  HistoryKind.punishment => Icons.gavel_rounded,
  HistoryKind.reward => Icons.favorite_rounded,
  HistoryKind.lock => Icons.lock_clock_rounded,
  HistoryKind.dom => Icons.key_rounded,
  HistoryKind.safety => Icons.health_and_safety_rounded,
};

/// A video proof, played from a temporary file that is deleted afterwards.
class _ProofVideo extends StatefulWidget {
  const _ProofVideo({required this.bytes});

  final List<int> bytes;

  @override
  State<_ProofVideo> createState() => _ProofVideoState();
}

class _ProofVideoState extends State<_ProofVideo> {
  final _player = Player();
  late final _controller = VideoController(_player);
  File? _file;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    final file = File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}'
      'dom_proof_${DateTime.now().microsecondsSinceEpoch}.mp4',
    );
    await file.writeAsBytes(widget.bytes, flush: true);
    if (!mounted) {
      await file.delete();
      return;
    }
    _file = file;
    await _player.open(Media(file.path));
  }

  @override
  void dispose() {
    _player.dispose();
    final file = _file;
    if (file != null) file.delete().ignore();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 9 / 16,
    child: Video(controller: _controller),
  );
}
