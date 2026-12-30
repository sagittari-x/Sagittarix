import 'package:flutter/material.dart';

import '../ui/widget_shell.dart';
import 'module.dart';
import 'running.dart';

const _minutes = NumberSetting('minutes', 'Session', min: 5, max: 60, fallback: 20, unit: ' min');
const _go = NumberSetting('go', 'Go for up to', min: 20, max: 90, fallback: 60, unit: ' s');
const _off = NumberSetting('off', 'Hands off for at least', min: 10, max: 60, fallback: 20, unit: ' s');
const _goal = NumberSetting('goal', 'Edges to reach', min: 1, max: 15, fallback: 5);

final edgeModule = WidgetModule(
  id: 'edge',
  name: 'Edge',
  neutralName: 'Intervals',
  about: 'Go and hands off, at random. You never know how long.',
  icon: Icons.bolt_rounded,
  cols: 3,
  rows: 2,
  settings: const [_minutes, _go, _off, _goal],
  build: _EdgeWidget.new,
);

const _goLines = [
  'Touch yourself. Now.',
  'Faster. Drip for me.',
  'Use your hand like I own it.',
  'Work it. Eyes open.',
  'Closer. Right to the edge.',
];
const _offLines = [
  'Hands off. Throb.',
  'Stop. Not yours to finish.',
  'Off. Let it ache.',
  'Hands behind your back.',
  'Freeze. Leak if you must.',
];

class _EdgeWidget extends ModuleView {
  const _EdgeWidget(super.c);

  @override
  State<_EdgeWidget> createState() => _EdgeState();
}

class _EdgeState extends RunningState<_EdgeWidget> {
  bool _going = false;
  int _left = 0; // of the whole session, in seconds
  int _phase = 0; // of this go or break
  int _edges = 0;
  String _line = '';

  /// How the last session ended; null before the first and after STOP.
  String? _result;

  int _between(int low, int high) => low + c.host.random.nextInt(high - low + 1);

  void _start() {
    _left = c.data.number(_minutes) * 60;
    _edges = 0;
    _result = null;
    _enter(go: true);
    run();
  }

  void _enter({required bool go}) {
    _going = go;
    if (go) {
      final max = c.data.number(_go);
      _phase = _between(max ~/ 3 < 10 ? 10 : max ~/ 3, max);
    } else {
      final min = c.data.number(_off);
      _phase = _between(min, min * 2);
    }
    final lines = go ? _goLines : _offLines;
    _line = lines[c.host.random.nextInt(lines.length)];
  }

  @override
  void tick() {
    if (--_left <= 0) return _finish();
    if (--_phase <= 0) _enter(go: !_going);
  }

  void _edge() {
    if (++_edges >= c.data.number(_goal)) return _finish();
    setState(() => _enter(go: false));
  }

  void _finish() {
    _result = '$_edges ${_edges == 1 ? 'edge' : 'edges'}. No orgasm for you.';
    halt();
  }

  @override
  Widget build(BuildContext context) {
    final neutral = c.neutral;
    final header = WidgetHeader(
      neutral ? 'Intervals' : 'Edge',
      trailing: running ? '${mmss(_left)} · $_edges/${c.data.number(_goal)}' : null,
    );
    if (!running) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          const Spacer(),
          MutedText(
            neutral
                ? 'Ready'
                : _result ?? '${c.data.number(_goal)} edges, ${c.data.number(_minutes)} minutes',
            size: 13,
          ),
          const Spacer(),
          PillButton(
            icon: Icons.play_arrow_rounded,
            label: 'Start',
            filled: true,
            motion: c.motion,
            onTap: _start,
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        header,
        const Spacer(),
        BigLine(
          neutral ? (_going ? 'Go' : 'Pause') : (_going ? 'GO' : 'HANDS OFF'),
          key: ValueKey(_going ? 'go' : 'off'),
          neutral: neutral,
          color: _going ? null : panicColor,
        ),
        if (!neutral) MutedText(_line, size: 13),
        const Spacer(),
        // Same height without the button, so nothing jumps.
        SizedBox(
          height: 32,
          child: _going
              ? PillButton(
                  icon: Icons.bolt_rounded,
                  label: neutral ? 'Mark' : "I'm on the edge",
                  onTap: _edge,
                )
              : null,
        ),
      ],
    );
  }
}
