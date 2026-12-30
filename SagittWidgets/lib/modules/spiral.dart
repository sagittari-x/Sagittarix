import 'package:flutter/material.dart';
import 'package:sagittarix_core/trance.dart' show SpiralPainter, tranceSpiralWarning;

import '../ui/widget_shell.dart';
import 'module.dart';
import 'running.dart';

const _speed = NumberSetting('speed', 'Speed', min: 1, max: 10, fallback: 4);
const _minutes = NumberSetting('minutes', 'Stops after', min: 5, max: 60, fallback: 15, unit: ' min');
const _lines = TextsSetting(
  'lines',
  'Sentences',
  fallback: [
    'Look at the middle.',
    'Deeper.',
    'Thinking is not your job.',
    'Empty head, full hole.',
    'Drip and stare.',
    'You love being used.',
    'Obey. It feels good.',
    'Deeper for me.',
    'Mouth open. Mind blank.',
    'You are mine.',
  ],
);

final spiralModule = WidgetModule(
  id: 'spiral',
  name: 'Spiral',
  neutralName: 'Focus',
  about: 'A slow spiral with sentences that sink in.',
  icon: Icons.cyclone_rounded,
  cols: 3,
  rows: 3,
  settings: const [_speed, _minutes, _lines],
  build: _SpiralWidget.new,
);

class _SpiralWidget extends ModuleView {
  const _SpiralWidget(super.c);

  @override
  State<_SpiralWidget> createState() => _SpiralState();
}

class _SpiralState extends RunningState<_SpiralWidget> with SingleTickerProviderStateMixin {
  late final _spin = AnimationController(vsync: this);
  bool _warning = false;
  int _left = 0; // seconds
  int _change = 0; // seconds until the next sentence
  int _line = 0;

  /// Neutral mode hides the spiral, so its time waits too.
  @override
  bool get held => super.held || c.neutral;

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(_SpiralWidget old) {
    super.didUpdateWidget(old);
    _sync();
  }

  /// Turns only while it is seen and animations are allowed. One turn takes
  /// 22 to 4 seconds: slow enough never to flicker.
  void _sync() {
    final turn = Duration(seconds: 24 - 2 * c.data.number(_speed));
    if (!running || !c.motion || c.neutral) {
      _spin.stop();
    } else if (!_spin.isAnimating || _spin.duration != turn) {
      _spin
        ..duration = turn
        ..repeat();
    }
  }

  void _start() {
    if (c.data['warned'] != true) return setState(() => _warning = true);
    _left = c.data.number(_minutes) * 60;
    _next();
    run();
    _sync();
  }

  Future<void> _understood() async {
    _warning = false;
    await c.data.put({'warned': true});
    if (mounted) _start();
  }

  void _next() {
    final count = c.data.texts(_lines).length;
    // Any sentence but the one on screen.
    if (count > 1) _line = (_line + 1 + c.host.random.nextInt(count - 1)) % count;
    _change = 5 + c.host.random.nextInt(2);
  }

  @override
  void tick() {
    if (--_left <= 0) return halt();
    if (--_change <= 0) _next();
  }

  @override
  void halt() {
    super.halt();
    _spin.stop();
  }

  @override
  Widget build(BuildContext context) {
    final neutral = c.neutral;
    if (!running || neutral) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WidgetHeader(neutral ? 'Focus' : 'Spiral'),
          const SizedBox(height: 8),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: _warning
                  ? const SingleChildScrollView(
                      child: Text(
                        tranceSpiralWarning,
                        style: TextStyle(fontSize: 11, height: 1.3),
                      ),
                    )
                  : MutedText(
                      running
                          ? 'Paused'
                          : neutral
                          ? 'Off'
                          : 'Stare. Sink. Obey.',
                      size: 13,
                    ),
            ),
          ),
          const SizedBox(height: 8),
          if (!neutral)
            _warning
                ? PillButton(
                    icon: Icons.check_rounded,
                    label: 'I understand',
                    onTap: _understood,
                  )
                : PillButton(
                    icon: Icons.play_arrow_rounded,
                    label: 'Start',
                    filled: true,
                    motion: c.motion,
                    onTap: _start,
                  ),
        ],
      );
    }
    final lines = c.data.texts(_lines);
    return Stack(
      fit: StackFit.expand,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: AnimatedBuilder(
            animation: _spin,
            builder: (context, _) => CustomPaint(
              painter: SpiralPainter(_spin.value, Theme.of(context).colorScheme.primary),
            ),
          ),
        ),
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: AnimatedSwitcher(
              duration: Duration(milliseconds: c.motion ? 1200 : 0),
              child: Text(
                lines[_line % lines.length],
                key: ValueKey(_line),
                textAlign: TextAlign.center,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  shadows: [Shadow(blurRadius: 12), Shadow(blurRadius: 4)],
                ),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomRight,
          child: PillButton(
            icon: Icons.stop_rounded,
            hint: 'Stop the spiral',
            onTap: halt,
          ),
        ),
      ],
    );
  }
}
