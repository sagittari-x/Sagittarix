import 'dart:math';

import 'package:flutter/material.dart';

import '../ui/widget_shell.dart';
import 'module.dart';
import 'running.dart';

const _from = NumberSetting('from', 'From', min: 0, max: 23, fallback: 18, unit: ':00');
const _to = NumberSetting('to', 'Until', min: 0, max: 23, fallback: 23, unit: ':00');
const _count = NumberSetting('count', 'Calls a day', min: 1, max: 6, fallback: 3);
const _seconds = NumberSetting('seconds', 'Time to answer', min: 20, max: 180, fallback: 60, unit: ' s');
const _lines = TextsSetting(
  'lines',
  'Orders',
  fallback: [
    'On your knees. Legs apart. Hold it.',
    'Show me how wet you are.',
    'Strip. Stand still. Be looked at.',
    'Two fingers in your mouth. Suck.',
    'Bend over and spread. Count to ten.',
    'Hand between your legs. Squeeze, do not rub.',
    'Say out loud whose toy you are.',
    'Back straight, chest out, mouth open.',
  ],
);

final inspectionModule = WidgetModule(
  id: 'inspection',
  name: 'Inspection',
  neutralName: 'Check',
  about: 'Calls you at random times, above other windows. Answer before the time runs out.',
  icon: Icons.visibility_outlined,
  cols: 2,
  rows: 2,
  settings: const [_from, _to, _count, _seconds, _lines],
  build: _InspectionWidget.new,
);

/// A call noticed later than this (the PC slept) is skipped.
const _late = Duration(seconds: 60);

class _InspectionWidget extends ModuleView {
  const _InspectionWidget(super.c);

  @override
  State<_InspectionWidget> createState() => _InspectionState();
}

class _InspectionState extends State<_InspectionWidget> with Ticking {
  /// Until when the current call waits; null = no call.
  DateTime? _deadline;
  bool _reported = false;
  int _line = 0;

  ModuleContext get c => widget.c;

  // Kept for dispose, where the widget may already belong to nobody.
  late final WidgetsHost _host = c.host;

  @override
  Duration get every => const Duration(seconds: 1);

  @override
  void initState() {
    super.initState();
    _host.stopped.addListener(_withdraw);
    _host.hidden.addListener(_withdraw);
  }

  @override
  void dispose() {
    _host.stopped.removeListener(_withdraw);
    _host.hidden.removeListener(_withdraw);
    if (_deadline != null) {
      // The tree is locked while this widget goes away.
      WidgetsBinding.instance.addPostFrameCallback((_) => _host.summoned.value = null);
    }
    super.dispose();
  }

  /// The day whose hours are now or next, and when they start and end.
  (DateTime start, DateTime end) _window(DateTime now) {
    final from = c.data.number(_from), to = c.data.number(_to);
    final nights = to <= from ? 1 : 0;
    (DateTime, DateTime) on(int day) => (
      DateTime(now.year, now.month, day, from),
      DateTime(now.year, now.month, day + nights, to),
    );
    final last = on(now.day - 1);
    return now.isBefore(last.$2) ? last : on(now.day);
  }

  /// The planned times, made once for each day (and again when the hours or
  /// the number change).
  List<DateTime> _plan(DateTime now) {
    final (start, end) = _window(now);
    final count = c.data.number(_count);
    final id = '${start.toIso8601String()} ${end.toIso8601String()} $count';
    if (c.data['plan'] == id) {
      return [
        for (final t in c.data['times'] as List? ?? const [])
          ?DateTime.tryParse('$t')?.toLocal(),
      ];
    }
    // One call in each equal part of the hours, with room before the next.
    final part = end.difference(start).inSeconds ~/ count;
    final span = max(1, part - 240); // the hour lost to summer time is 0 long
    final times = [
      for (var i = 0; i < count; i++)
        start.add(Duration(seconds: part * i + _host.random.nextInt(span))),
    ];
    c.data.put({
      'plan': id,
      'times': [for (final t in times) t.toUtc().toIso8601String()],
      'next': 0,
    });
    return times;
  }

  @override
  void onTick() {
    final now = _host.clock();
    if (_deadline case final deadline?) {
      if (_host.quiet) return _withdraw();
      if (!now.isBefore(deadline)) return _end('missed');
      return setState(() {}); // the seconds left
    }
    final times = _plan(now);
    final next = c.data.count('next');
    final due = times.indexWhere((t) => t.isAfter(now), next);
    final passed = due == -1 ? times.length : due;
    if (passed <= next) return;
    final late = now.difference(times[passed - 1]);
    c.data.put({'next': passed});
    if (late > _late || _host.quiet) return;
    setState(() {
      _deadline = now.add(Duration(seconds: c.data.number(_seconds)));
      _reported = false;
      _line = _host.random.nextInt(c.data.texts(_lines).length);
    });
    _host.summoned.value = 'inspection';
  }

  /// Ends the call without counting it.
  void _withdraw() {
    if (_deadline == null) return;
    setState(() => _deadline = null);
    _host.summoned.value = null;
  }

  void _end(String result) {
    _withdraw();
    c.data.put({result: c.data.count(result) + 1});
  }

  @override
  Widget build(BuildContext context) {
    final neutral = c.neutral;
    final now = _host.clock();
    if (_deadline case final deadline?) {
      final left = deadline.difference(now).inSeconds.clamp(0, 999);
      final lines = c.data.texts(_lines);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WidgetHeader('Now', trailing: '$left s'),
          const SizedBox(height: 6),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              // Others may see the screen: the order only after "Report".
              child: Text(
                _reported ? lines[_line % lines.length] : "You're being called",
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.2,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          PillButton(
            icon: _reported ? Icons.check_rounded : Icons.front_hand_outlined,
            label: _reported ? 'Done' : 'Report',
            filled: true,
            motion: c.motion,
            onTap: _reported ? () => _end('passed') : () => setState(() => _reported = true),
          ),
        ],
      );
    }
    String hour(NumberSetting s) => '${'${c.data.number(s)}'.padLeft(2, '0')}:00';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WidgetHeader(neutral ? 'Check' : 'Inspection'),
        const Spacer(),
        Text(
          neutral
              ? 'Off'
              : _host.store.quietAfterStop(now)
              ? 'Quiet until tomorrow'
              : 'Be ready ${hour(_from)}–${hour(_to)}',
          maxLines: 2,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const Spacer(),
        MutedText('Passed ${c.data.count('passed')}'),
        MutedText('Missed ${c.data.count('missed')}'),
      ],
    );
  }
}
