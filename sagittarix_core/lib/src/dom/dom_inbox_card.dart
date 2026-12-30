import 'package:flutter/material.dart';

import '../ui/sagittarix_kit.dart';
import '../ui/sagittarix_theme.dart';
import 'dom_commands.dart';
import 'dom_inbox.dart';
import 'sub_status.dart';

String _ago(DateTime at) {
  final d = DateTime.now().difference(at);
  if (d.inMinutes < 1) return 'just now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

String _checkInText(DateTime? due, int hours) {
  if (due == null) return 'Check in with your Dom every $hours h';
  final left = due.difference(DateTime.now());
  if (left.isNegative) return 'Check-in overdue. Do it now.';
  final h = left.inHours, m = left.inMinutes % 60;
  return 'Next check-in in ${h > 0 ? '$h h ' : ''}$m min';
}

/// The sub's view of their Dom: suggestions to answer, begging for early
/// release, and what the Dom did. Shown by sagitt.puppy and sagitt.kitty
/// while a Dom is paired.
class DomInboxCard extends StatelessWidget {
  const DomInboxCard({
    super.key,
    required this.inbox,
    required this.domName,
    required this.locked,
    required this.onNotify,
    this.pet = 'pet',
    this.takePhoto,
    this.takeVideo,
    this.openMedia,
    this.startTrance,
    this.queuedTitles = const [],
  });

  final DomInbox inbox;
  final String domName;

  /// A lock / denial session with an end is running.
  final bool locked;
  final ValueChanged<String> onNotify;
  final String pet;

  /// Takes a picture and returns where it was saved (null when cancelled).
  final Future<String?> Function()? takePhoto;

  /// Films a short video and returns where it was saved (null when
  /// cancelled or too big).
  final Future<String?> Function()? takeVideo;

  /// Opens the Library feed at a video the Dom ordered.
  final Future<void> Function(String path)? openMedia;

  /// Starts the trance session the Dom ordered.
  final Future<void> Function(TranceOrder order)? startTrance;

  /// Titles of the tasks the Dom queued, next first.
  final List<String> queuedTitles;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: inbox,
    builder: (context, _) {
      final accent = Theme.of(context).colorScheme.primary;
      final waiting = [
        for (final s in inbox.suggestions)
          if (s.state == SuggestionState.waiting) s,
      ];
      final log = inbox.log.take(6).toList();
      return GlassSurface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.link_rounded, color: accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '$domName holds your leash',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                if (waiting.isNotEmpty)
                  AccentTag(label: '${waiting.length} waiting'),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              inbox.queue.isEmpty
                  ? 'Your Dom decides. You obey, $pet.'
                  : '${inbox.queue.length} task(s) lined up by your Dom come '
                        'before any random one'
                        '${queuedTitles.isEmpty ? '.' : ': ${queuedTitles.take(3).join(' → ')}'}'
                        '${queuedTitles.length > 3 ? ' → …' : ''}',
              style: const TextStyle(color: SagittarixColors.muted),
            ),
            if (locked && inbox.checkInHours > 0) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.health_and_safety_rounded, color: accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _checkInText(inbox.checkInDue, inbox.checkInHours),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  FilledButton(
                    onPressed: () {
                      inbox.checkIn();
                      onNotify('$domName knows you are fine.');
                    },
                    child: const Text('Check in'),
                  ),
                ],
              ),
            ],
            for (final order in inbox.owedWatches) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.play_circle_rounded, color: accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$domName wants you to watch: ${order.title}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (openMedia != null)
                    FilledButton(
                      onPressed: () async {
                        inbox.watched(order.id);
                        await openMedia!(order.path);
                      },
                      child: const Text('Watch it'),
                    ),
                ],
              ),
            ],
            for (final order in inbox.owedTrances) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.blur_on_rounded, color: accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$domName sends you under: '
                      '${formatDomMinutes(order.minutes)} of trance'
                      '${order.mantra.isEmpty ? '' : ' · "${order.mantra}"'}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (startTrance != null)
                    FilledButton(
                      onPressed: () => startTrance!(order),
                      child: const Text('Go under'),
                    ),
                ],
              ),
            ],
            for (final demand in inbox.owedPhotos) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(
                    demand.video
                        ? Icons.videocam_rounded
                        : Icons.photo_camera_rounded,
                    color: accent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$domName wants a ${demand.video ? 'video' : 'photo'}: '
                      '${demand.what}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if ((demand.video ? takeVideo : takePhoto) case final take?)
                    FilledButton(
                      onPressed: () async {
                        final path = await take();
                        if (path == null) return;
                        inbox.photoTaken(demand.id, path);
                        onNotify('Sent to $domName.');
                      },
                      child: Text(demand.video ? 'Film it' : 'Take it'),
                    ),
                ],
              ),
            ],
            for (final s in waiting) ...[
              const SizedBox(height: 12),
              _SuggestionTile(
                suggestion: s,
                onAnswer: (approve) => onNotify(
                  inbox.answerSuggestion(s.id, approve: approve),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final beg in SubBeg.values)
                  inbox.begging.containsKey(beg)
                      ? OutlinedButton.icon(
                          onPressed: () => inbox.stopBegging(beg),
                          icon: const Icon(Icons.hourglass_top_rounded),
                          label: Text('Begging ${beg.what}… stop'),
                        )
                      : OutlinedButton.icon(
                          onPressed: () {
                            inbox.beg(beg);
                            onNotify('Begging sent. $domName decides.');
                          },
                          icon: const Icon(Icons.front_hand_rounded),
                          label: Text(beg.button),
                        ),
              ],
            ),
            if (locked) ...[
              const SizedBox(height: 12),
              if (inbox.releaseRequested)
                Row(
                  children: [
                    Icon(Icons.front_hand_rounded, color: accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'You begged $domName to let you out '
                        '${_ago(inbox.releaseRequestedAt ?? DateTime.now())}. '
                        'Wait for the answer.',
                      ),
                    ),
                    TextButton(
                      onPressed: inbox.withdrawReleaseRequest,
                      child: const Text('Take it back'),
                    ),
                  ],
                )
              else
                OutlinedButton.icon(
                  onPressed: () {
                    inbox.requestRelease();
                    onNotify('Begging sent. $domName decides.');
                  },
                  icon: const Icon(Icons.front_hand_rounded),
                  label: Text('Beg $domName for early release'),
                ),
            ],
            if (inbox.rules.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                "Your Dom's rules",
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              for (final rule in inbox.rules)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Icon(Icons.rule_rounded, size: 16, color: accent),
                      const SizedBox(width: 8),
                      Expanded(child: Text(rule.label)),
                    ],
                  ),
                ),
            ],
            if (inbox.scheduled.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                'Planned by your Dom',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              for (final order in inbox.scheduled.take(6))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Icon(Icons.schedule_rounded, size: 16, color: accent),
                      const SizedBox(width: 8),
                      Expanded(child: Text(order.label)),
                    ],
                  ),
                ),
            ],
            if (log.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                'What your Dom did',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              for (final entry in log)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        switch (entry.kind) {
                          HistoryKind.lock => Icons.lock_clock_rounded,
                          HistoryKind.safety => Icons.health_and_safety_rounded,
                          _ => Icons.gavel_rounded,
                        },
                        size: 16,
                        color: SagittarixColors.muted,
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(entry.text)),
                      Text(
                        _ago(entry.at),
                        style: const TextStyle(
                          color: SagittarixColors.muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      );
    },
  );
}

class _SuggestionTile extends StatelessWidget {
  const _SuggestionTile({required this.suggestion, required this.onAnswer});

  final Suggestion suggestion;
  final ValueChanged<bool> onAnswer;

  @override
  Widget build(BuildContext context) {
    final kind = switch (suggestion.kind) {
      SuggestionKind.task => 'New task',
      SuggestionKind.punishment => 'New punishment',
      SuggestionKind.reward => 'New reward',
    };
    final then = switch (suggestion.onApproval) {
      OnApproval.activate => switch (suggestion.kind) {
        SuggestionKind.task => 'becomes your task at once',
        _ => 'goes on your to-do list at once',
      },
      OnApproval.libraryOnly => 'goes into your list',
      OnApproval.queue => suggestion.kind == SuggestionKind.task
          ? 'is queued for you'
          : 'goes into your list',
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: SagittarixColors.glass,
        borderRadius: SagittarixShapes.smallRadius,
        border: Border.all(color: SagittarixColors.glassBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AccentTag(label: kind),
              const SizedBox(width: 8),
              Text(
                'intensity ${suggestion.intensity}'
                '${suggestion.minutes > 0 ? ' · ${formatDomMinutes(suggestion.minutes)}' : ''}',
                style: const TextStyle(
                  color: SagittarixColors.muted,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            suggestion.title,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
          ),
          if (suggestion.description.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(suggestion.description),
          ],
          const SizedBox(height: 4),
          Text(
            'If you accept, it $then.',
            style: const TextStyle(color: SagittarixColors.muted, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              FilledButton(
                onPressed: () => onAnswer(true),
                child: const Text('Accept'),
              ),
              TextButton(
                onPressed: () => onAnswer(false),
                child: const Text('Refuse'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
