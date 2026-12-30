// The glass card every desktop widget sits in, plus the small parts the
// widgets share (header, buttons, progress bar). Look: Figma "Widgety".
import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../modules/module.dart';

/// Panic is the same in every mode and accent.
const panicColor = Color(0xFFFF6B81);

/// Sagitt.Dom's own accent.
const domColor = Color(0xFFE11D48);

/// A module in its glass card.
Widget buildModule(WidgetModule m, ModuleContext c) => WidgetShell(
  module: m,
  accent: m.color ?? Color(c.s.app?.accent ?? SagittarixColors.defaultAccent.toARGB32()),
  neutral: c.neutral && !m.alwaysFull,
  motion: c.motion,
  child: m.build(c),
);

class WidgetShell extends StatefulWidget {
  const WidgetShell({
    super.key,
    required this.module,
    required this.accent,
    required this.neutral,
    required this.motion,
    required this.child,
  });

  final WidgetModule module;
  final Color accent;
  final bool neutral;
  final bool motion;
  final Widget child;

  @override
  State<WidgetShell> createState() => _WidgetShellState();
}

class _WidgetShellState extends State<WidgetShell> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final accent = widget.accent;
    final full = !widget.neutral;
    final cells = widget.module.cols * widget.module.rows;
    final small = cells == 1;
    final radius = BorderRadius.circular(small ? 16 : 20);
    final ms = Duration(milliseconds: widget.motion ? 180 : 0);
    return Theme(
      data: buildSagittarixTheme(accent),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: AnimatedContainer(
          duration: ms,
          curve: Curves.easeOut,
          transform: Matrix4.translationValues(0, _hover ? -3 : 0, 0),
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: full
                ? accentGlow(accent, _hover ? .32 : .2, 30)
                : const [BoxShadow(color: Color(0x66000000), blurRadius: 18)],
          ),
          child: FrostedPanel(
            radius: radius,
            tint: full
                ? Color.alphaBlend(accent.withValues(alpha: .07), const Color(0x9E0B0A12))
                : const Color(0xB3141218),
            border: Border.all(
              color: full
                  ? accent.withValues(alpha: _hover ? .6 : .4)
                  : Colors.white.withValues(alpha: _hover ? .16 : .1),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (full)
                  IgnorePointer(
                    child: SparkleField(
                      accent: accent,
                      count: (cells + 3).clamp(4, 9),
                      seed: widget.module.id.hashCode,
                      enabled: widget.motion,
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.all(small ? 8 : 14),
                  child: DefaultTextStyle.merge(
                    style: const TextStyle(color: SagittarixColors.ink),
                    child: widget.child,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Accent bar + caps label on the left, small muted text on the right.
class WidgetHeader extends StatelessWidget {
  const WidgetHeader(this.label, {super.key, this.trailing});

  final String label;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    const caps = TextStyle(
      fontSize: 10,
      fontWeight: FontWeight.w800,
      letterSpacing: 1.4,
      color: SagittarixColors.muted,
    );
    return Row(
      children: [
        Container(
          width: 3,
          height: 12,
          decoration: BoxDecoration(
            color: accent,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(label.toUpperCase(), style: caps, maxLines: 1)),
        if (trailing case final t?) Text(t, style: caps.copyWith(letterSpacing: .6)),
      ],
    );
  }
}

/// Pill button: filled with the accent (primary, breathing glow) or outline.
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.icon,
    this.label,
    required this.onTap,
    this.filled = false,
    this.motion = false,
    this.hint,
  });

  final IconData icon;
  final String? label;

  /// What an icon-only button does, for screen readers.
  final String? hint;
  final VoidCallback onTap;
  final bool filled;
  final bool motion;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final fg = filled ? Colors.white : accentLight(accent);
    Widget pill = Material(
      color: filled ? accent : Colors.white.withValues(alpha: .05),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: filled
            ? BorderSide.none
            : BorderSide(color: Colors.white.withValues(alpha: .14)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: label == null ? 7 : 11, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: fg, semanticLabel: hint),
              if (label case final l?) ...[
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    l,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: fg,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (filled) pill = NeonPulse(radius: 10, enabled: motion, child: pill);
    return pill;
  }
}

/// Thin rounded bar that slides to [value] (0..1).
class WidgetBar extends StatelessWidget {
  const WidgetBar(this.value, {super.key, required this.motion});

  final double value;
  final bool motion;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: SizedBox(
        height: 6,
        child: Stack(
          children: [
            Container(color: Colors.white.withValues(alpha: .08)),
            TweenAnimationBuilder<double>(
              tween: Tween(end: value.clamp(0, 1).toDouble()),
              duration: Duration(milliseconds: motion ? 600 : 0),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => FractionallySizedBox(
                widthFactor: v,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [accent, accentLight(accent)]),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Muted single line used for secondary facts and empty states.
class MutedText extends StatelessWidget {
  const MutedText(this.text, {super.key, this.size = 11});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(color: SagittarixColors.muted, fontSize: size),
  );
}

String hhmm(DateTime t) {
  final l = t.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

/// The one short thing a widget says loudest; shrinks to fit its width.
class BigLine extends StatelessWidget {
  const BigLine(this.text, {super.key, required this.neutral, this.color, this.size = 26});

  final String text;
  final bool neutral;

  /// Instead of the glowing accent.
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: size, fontWeight: FontWeight.w900, height: 1.15);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: neutral
          ? Text(text, style: style)
          : color == null
          ? NeonTitle(text, style: style)
          : Text(text, style: style.copyWith(color: color)),
    );
  }
}

String mmss(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
