import 'package:flutter/material.dart';

import '../ui/widget_shell.dart';
import 'module.dart';
import 'running.dart';

const _chance = NumberSetting('chance', 'Chance of a yes', min: 0, max: 100, fallback: 10, unit: '%');
const _lock = NumberSetting('lock', 'After a no, ask again in', min: 1, max: 12, fallback: 4, unit: ' h');

final permissionModule = WidgetModule(
  id: 'permission',
  name: 'Permission',
  neutralName: 'Answer',
  about: 'Ask before you finish. The answer is final.',
  icon: Icons.gavel_rounded,
  cols: 2,
  rows: 2,
  settings: const [_chance, _lock],
  build: _PermissionWidget.new,
);

const _answers = {
  'yes': (
    'YES',
    ['Come for me. Loud.', 'Finish. You earned it.', 'Come now, before I change my mind.'],
  ),
  'no': (
    'NO',
    ['Zip it up.', 'You stay needy.', 'Ache for me instead.', 'Not a drop.'],
  ),
  'edge': (
    'EDGE',
    ['Edge 3 times, then ask again.', 'Edge 5 times, then ask again.', 'Edge until you beg.'],
  ),
  'ruin': (
    'RUIN IT',
    ['Hands off the second it starts.', 'Let it spill untouched.', 'You get the mess, not the fun.'],
  ),
};
const _neutralAnswers = {'yes': 'Yes', 'no': 'No', 'edge': 'Not yet', 'ruin': 'Half'};

class _PermissionWidget extends ModuleView {
  const _PermissionWidget(super.c);

  @override
  State<_PermissionWidget> createState() => _PermissionState();
}

class _PermissionState extends State<_PermissionWidget> with Ticking {
  @override
  Duration get every => const Duration(seconds: 10);

  void _ask() {
    final c = widget.c;
    final random = c.host.random;
    final answer = random.nextInt(100) < c.data.number(_chance)
        ? 'yes'
        : switch (random.nextInt(9)) {
            < 6 => 'no',
            < 8 => 'edge',
            _ => 'ruin',
          };
    c.data.put({
      'answer': answer,
      'line': random.nextInt(_answers[answer]!.$2.length),
      'until': answer == 'no'
          ? c.host
                .clock()
                .add(Duration(hours: c.data.number(_lock)))
                .toUtc()
                .toIso8601String()
          : null,
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final neutral = c.neutral;
    final until = c.data.date('until');
    final expired = until != null && !c.host.clock().isBefore(until);
    final answer = expired ? null : _answers[c.data['answer']];
    if (answer == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WidgetHeader(neutral ? 'Answer' : 'Permission'),
          const Spacer(),
          MutedText(neutral ? 'Ready' : 'Ask. Nicely.', size: 13),
          const Spacer(),
          PillButton(
            icon: Icons.pan_tool_alt_outlined,
            label: neutral ? 'Ask' : 'May I cum?',
            filled: true,
            motion: c.motion,
            onTap: _ask,
          ),
        ],
      );
    }
    final (title, lines) = answer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WidgetHeader(neutral ? 'Answer' : 'Permission'),
        const Spacer(),
        BigLine(
          neutral ? _neutralAnswers[c.data['answer']]! : title,
          neutral: neutral,
          color: c.data['answer'] == 'no' ? panicColor : null,
        ),
        if (!neutral)
          Text(
            lines[c.data.count('line') % lines.length],
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, height: 1.25),
          ),
        const Spacer(),
        if (until != null)
          MutedText('Ask again at ${hhmm(until)}')
        else
          PillButton(
            icon: Icons.check_rounded,
            label: 'Done',
            onTap: () => c.data.put({'answer': null}),
          ),
      ],
    );
  }
}
