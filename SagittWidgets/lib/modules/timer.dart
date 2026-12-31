import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../data/ecosystem.dart';
import '../ui/widget_shell.dart';
import 'module.dart';

final timerModule = WidgetModule(
  id: 'timer',
  name: 'Timer',
  about: 'Time left in the session or task that is running.',
  icon: Icons.timer_outlined,
  cols: 2,
  rows: 1,
  need: ModuleNeed.app,
  build: (c) => TimerWidget(s: c.s, neutral: c.neutral),
);

/// Active session (or task) countdown; the ring empties as time runs out.
class TimerWidget extends StatefulWidget {
  const TimerWidget({super.key, required this.s, required this.neutral});

  final EcosystemState s;
  final bool neutral;

  @override
  State<TimerWidget> createState() => _TimerWidgetState();
}

class _TimerWidgetState extends State<TimerWidget> {
  Timer? _tick;

  /// (label, start, end, hidden); end null = open-ended session (counts up),
  /// hidden = the keyholder keeps the end secret.
  (String, DateTime, DateTime?, bool)? get _span {
    final app = widget.s.app;
    if (app == null) return null;
    final sub = app.subStatus;
    if (sub.session case final s?) {
      return (sub.app.sessionName, s.startedAt, s.plannedEnd, s.hiddenFromSub);
    }
    if (sub.task case final t?) {
      return ('Task', t.startedAt, t.startedAt.add(Duration(minutes: t.task.minutes)), false);
    }
    return null;
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  String _clock(Duration d) {
    final s = d.inSeconds.abs();
    String two(int v) => v.toString().padLeft(2, '0');
    return s >= 3600
        ? '${s ~/ 3600}:${two(s % 3600 ~/ 60)}:${two(s % 60)}'
        : '${two(s ~/ 60)}:${two(s % 60)}';
  }

  @override
  Widget build(BuildContext context) {
    final span = _span;
    if (span == null) {
      _tick?.cancel();
      _tick = null;
      return const Row(
        children: [
          Icon(Icons.timer_off_outlined, size: 18, color: SagittarixColors.muted),
          SizedBox(width: 8),
          Flexible(child: MutedText('No timer', size: 12)),
        ],
      );
    }
    _tick ??= Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
    final (label, start, end, hidden) = span;
    final now = DateTime.now();
    final left = end == null ? now.difference(start) : end.difference(now);
    final total = end?.difference(start).inSeconds ?? 0;
    // The ring gives a hidden end away as much as the numbers do.
    final share = hidden || end == null || total <= 0
        ? 1.0
        : (left.inSeconds / total).clamp(0, 1).toDouble();
    final accent = Theme.of(context).colorScheme.primary;
    final big = const TextStyle(fontSize: 20, fontWeight: FontWeight.w900);
    final text = _clock(left.isNegative ? Duration.zero : left);
    return Row(
      children: [
        SizedBox.square(
          dimension: 34,
          child: CircularProgressIndicator(
            value: share,
            strokeWidth: 4,
            color: widget.neutral ? SagittarixColors.muted : accentLight(accent),
            backgroundColor: Colors.white.withValues(alpha: .08),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              WidgetHeaderLabel(widget.neutral ? 'TIMER' : label.toUpperCase()),
              if (hidden)
                const MutedText('Time hidden', size: 12)
              else if (widget.neutral)
                Text(text, style: big)
              else
                NeonTitle(text, style: big),
            ],
          ),
        ),
      ],
    );
  }
}

class WidgetHeaderLabel extends StatelessWidget {
  const WidgetHeaderLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: 1,
    style: const TextStyle(
      fontSize: 10,
      fontWeight: FontWeight.w800,
      letterSpacing: 1.4,
      color: SagittarixColors.muted,
    ),
  );
}
