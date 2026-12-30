import 'package:flutter/material.dart';

import '../ui/widget_shell.dart';
import 'module.dart';
import 'running.dart';

final denialModule = WidgetModule(
  id: 'denial',
  name: 'Denial',
  neutralName: 'Days',
  about: 'Days since you last came, and your record.',
  icon: Icons.lock_clock_outlined,
  cols: 2,
  rows: 2,
  build: _DenialWidget.new,
);

/// Said from that many days on.
const _lines = {
  0: 'Zero. Start aching.',
  1: 'Barely a warm-up.',
  3: 'Needy already?',
  7: 'A week. Dripping?',
  14: 'Desperate suits you.',
  30: 'A month. Good toy.',
};

/// Calendar days from [a] to [b]; UTC, so a summer time change costs none.
int _days(DateTime a, DateTime b) => DateTime.utc(
  b.year,
  b.month,
  b.day,
).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

class _DenialWidget extends ModuleView {
  const _DenialWidget(super.c);

  @override
  State<_DenialWidget> createState() => _DenialState();
}

class _DenialState extends State<_DenialWidget> with Ticking {
  bool _asking = false;

  @override
  Duration get every => const Duration(minutes: 1);

  void _reset(int record) {
    setState(() => _asking = false);
    widget.c.data.put({
      'since': widget.c.host.clock().toUtc().toIso8601String(),
      'record': record,
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final neutral = c.neutral;
    final header = WidgetHeader(neutral ? 'Days' : 'Denial');
    final since = c.data.date('since');
    if (since == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          const Spacer(),
          const MutedText('Not counting yet', size: 12),
          const Spacer(),
          PillButton(
            icon: Icons.play_arrow_rounded,
            label: 'Start',
            filled: true,
            motion: c.motion,
            onTap: () => _reset(0),
          ),
        ],
      );
    }
    final days = _days(since, c.host.clock()).clamp(0, 99999);
    final best = c.data.count('record');
    final record = days > best ? days : best;
    if (neutral) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          const Spacer(),
          BigLine('$days', neutral: true, size: 34),
          const Spacer(),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        header,
        const Spacer(),
        if (_asking) ...[
          const Text(
            'No lying to me.',
            maxLines: 1,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const Spacer(),
          PillButton(
            icon: Icons.restart_alt_rounded,
            label: 'Yes, reset',
            onTap: () => _reset(record),
          ),
          const SizedBox(height: 6),
          PillButton(
            icon: Icons.lock_outline_rounded,
            label: 'Keep it',
            onTap: () => setState(() => _asking = false),
          ),
        ] else ...[
          Row(
            children: [
              Flexible(flex: 2, child: BigLine('$days', neutral: false, size: 32)),
              const SizedBox(width: 8),
              Flexible(flex: 3, child: MutedText('Record $record')),
            ],
          ),
          MutedText(_lines.entries.lastWhere((e) => days >= e.key).value),
          const Spacer(),
          PillButton(
            icon: Icons.water_drop_outlined,
            label: 'I came',
            onTap: () => setState(() => _asking = true),
          ),
        ],
      ],
    );
  }
}
