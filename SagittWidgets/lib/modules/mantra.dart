import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../ui/widget_shell.dart';
import 'module.dart';
import 'running.dart';

const _repeats = NumberSetting('repeats', 'Repeat', min: 5, max: 100, fallback: 20, unit: ' times');
const _hold = NumberSetting('hold', 'Hold for', min: 2, max: 10, fallback: 3, unit: ' s');
const _lines = TextsSetting(
  'lines',
  'Mantras',
  fallback: [
    'I am a toy. Toys get used.',
    'My orgasms are not mine.',
    'I drip when I am told to.',
    'I ache, I beg, I obey.',
    'My holes belong to my owner.',
    'Good toys thank the hand that uses them.',
    'I am here to be used.',
    'I stay needy because I was told to.',
  ],
);

final mantraModule = WidgetModule(
  id: 'mantra',
  name: 'Mantra',
  neutralName: 'Repeat',
  about: 'Hold the button and say it out loud, until the set is done.',
  icon: Icons.record_voice_over_outlined,
  cols: 3,
  rows: 2,
  settings: const [_repeats, _hold, _lines],
  build: _MantraWidget.new,
);

const _step = Duration(milliseconds: 100);

class _MantraWidget extends ModuleView {
  const _MantraWidget(super.c);

  @override
  State<_MantraWidget> createState() => _MantraState();
}

class _MantraState extends RunningState<_MantraWidget> {
  Duration _held = Duration.zero;
  bool _tooShort = false;

  Duration get _needed => Duration(seconds: c.data.number(_hold));

  void _press(PointerDownEvent e) {
    if (e.buttons != kPrimaryButton) return;
    _held = Duration.zero;
    _tooShort = false;
    run(_step);
  }

  void _release(PointerEvent _) {
    if (!running) return; // counted already, or stopped
    _tooShort = true;
    halt();
  }

  @override
  void tick() {
    _held += _step;
    if (_held < _needed) return;
    halt();
    c.data.put({'count': c.data.count('count') + 1});
  }

  @override
  Widget build(BuildContext context) {
    final neutral = c.neutral;
    final lines = c.data.texts(_lines);
    final repeats = c.data.number(_repeats);
    final count = c.data.count('count');
    final accent = Theme.of(context).colorScheme.primary;
    final header = WidgetHeader(
      neutral ? 'Repeat' : 'Mantra',
      trailing: '${count.clamp(0, repeats)}/$repeats',
    );
    if (count >= repeats) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          const Spacer(),
          MutedText(neutral ? 'Finished' : 'Good toy. It is in your head now.', size: 13),
          const Spacer(),
          PillButton(
            icon: Icons.replay_rounded,
            label: 'Again',
            onTap: () => c.data.put({
              'count': 0,
              'line': c.host.random.nextInt(lines.length),
            }),
          ),
        ],
      );
    }
    final share = running ? _held.inMilliseconds / _needed.inMilliseconds : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        header,
        const SizedBox(height: 6),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: neutral
                ? const MutedText('Hidden', size: 13)
                : Text(
                    lines[c.data.count('line') % lines.length],
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
          ),
        ),
        // Takes the press at once: holding must not drag the widget away.
        Listener(
          onPointerDown: _press,
          onPointerUp: _release,
          onPointerCancel: _release,
          child: RawGestureDetector(
            key: const ValueKey('hold'),
            behavior: HitTestBehavior.opaque,
            gestures: {
              EagerGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                    () => EagerGestureRecognizer(
                      allowedButtonsFilter: (b) => b == kPrimaryButton,
                    ),
                    (_) {},
                  ),
            },
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                height: 32,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: Colors.white.withValues(alpha: .07)),
                    FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: share.clamp(0, 1),
                      child: ColoredBox(color: accent.withValues(alpha: .6)),
                    ),
                    Center(
                      child: Text(
                        running
                            ? (neutral ? 'Hold' : 'Louder')
                            : _tooShort
                            ? 'Too short. Again.'
                            : (neutral ? 'Hold' : 'Hold and say it'),
                        maxLines: 1,
                        style: TextStyle(
                          color: accentLight(accent),
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
