import 'package:flutter/material.dart';

import 'sagittarix_theme.dart';

// Building blocks of the Sagittarix "dark glass + neon accent" look, shared
// by the apps: surfaces, tags, page intros, empty states, pill tabs,
// dropdowns and a pulsing glow.

/// Current neon accent; the app sets it from its saved settings.
Color sagittarixAccent = SagittarixColors.defaultAccent;

/// A soft glow in the current accent.
List<BoxShadow> sagittarixGlow([double alpha = .35, double blur = 24]) =>
    accentGlow(sagittarixAccent, alpha, blur);

/// [milliseconds] while animations are on, otherwise no time at all.
Duration sagittarixMs(int milliseconds) =>
    sagittarixMotion ? Duration(milliseconds: milliseconds) : Duration.zero;

/// The frosted glass panel decoration.
BoxDecoration sagittarixGlass({
  BorderRadius radius = SagittarixShapes.radius,
  Color? fill,
}) => BoxDecoration(
  color: fill ?? SagittarixColors.glass,
  borderRadius: radius,
  border: Border.all(color: SagittarixColors.glassBorder),
);

class GlassSurface extends StatelessWidget {
  const GlassSurface({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: sagittarixGlass(),
    padding: const EdgeInsets.all(20),
    child: child,
  );
}

class AccentTag extends StatelessWidget {
  const AccentTag({super.key, required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: sagittarixAccent.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: sagittarixAccent.withValues(alpha: .45)),
    ),
    child: Text(
      label.toUpperCase(),
      style: TextStyle(
        color: accentLight(sagittarixAccent),
        fontSize: 10,
        fontWeight: FontWeight.w800,
        letterSpacing: .6,
      ),
    ),
  );
}

class PageIntro extends StatelessWidget {
  const PageIntro({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.description,
    this.action,
  });

  final String eyebrow;
  final String title;
  final String description;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    runSpacing: 14,
    children: [
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 650),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              eyebrow,
              style: TextStyle(
                color: accentLight(sagittarixAccent),
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 6),
            Text(title, style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 6),
            Text(
              description,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: SagittarixColors.muted),
            ),
          ],
        ),
      ),
      ?action,
    ],
  );
}

class GlassEmptyState extends StatelessWidget {
  const GlassEmptyState({
    super.key,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 5),
          Text(message, textAlign: TextAlign.center),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 14),
            OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    ),
  );
}

/// A slow breathing accent glow around a primary action.
class Pulse extends StatefulWidget {
  const Pulse({super.key, required this.child, this.radius = 12});

  final Widget child;
  final double radius;

  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void initState() {
    super.initState();
    if (sagittarixMotion) _c.repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, child) {
      final v = Curves.easeInOut.transform(_c.value);
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.radius),
          boxShadow: [
            BoxShadow(
              color: sagittarixAccent.withValues(alpha: .25 + .35 * v),
              blurRadius: 14 + 22 * v,
              spreadRadius: 1 + 2 * v,
            ),
          ],
        ),
        child: child,
      );
    },
    child: widget.child,
  );
}

/// Pill-shaped single-choice tabs in the glass style.
class PillTabs<T> extends StatelessWidget {
  const PillTabs({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: SagittarixColors.glass,
      // Still a pill in one row, a neat box once the tabs need two.
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: SagittarixColors.glassBorder),
    ),
    child: Wrap(
      alignment: WrapAlignment.center,
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final entry in options.entries)
          _PillTab(
            label: entry.value,
            selected: entry.key == value,
            onTap: () => onChanged(entry.key),
          ),
      ],
    ),
  );
}

class _PillTab extends StatelessWidget {
  const _PillTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: sagittarixMs(180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? sagittarixAccent : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            boxShadow: selected ? sagittarixGlow(.4, 16) : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected
                  ? SagittarixColors.onAccent
                  : const Color(0xFFC9C4DA),
              fontSize: 13,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Compact dropdown in a glass pill.
class GlassDropdown<T> extends StatelessWidget {
  const GlassDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.expanded = false,
  });

  final T value;
  final Map<T, String> items;
  final ValueChanged<T> onChanged;

  /// Fills the given width and shortens long labels.
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final pill = Container(
      padding: const EdgeInsets.only(left: 14, right: 6),
      decoration: BoxDecoration(
        color: SagittarixColors.glass,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: SagittarixColors.glassBorder),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: items.containsKey(value) ? value : items.keys.first,
          isExpanded: true,
          dropdownColor: SagittarixColors.menu,
          borderRadius: BorderRadius.circular(14),
          icon: const Icon(
            Icons.expand_more_rounded,
            color: SagittarixColors.muted,
          ),
          style: const TextStyle(
            color: SagittarixColors.ink,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
          items: [
            for (final entry in items.entries)
              DropdownMenuItem(
                value: entry.key,
                child: Text(entry.value, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (next) {
            if (next != null) onChanged(next);
          },
        ),
      ),
    );
    // As wide as its longest entry, but never wider than there is room for.
    return expanded ? pill : IntrinsicWidth(child: pill);
  }
}

class StripePainter extends CustomPainter {
  const StripePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0x0AFFFFFF)
      ..strokeWidth = 9;
    for (var x = -size.height; x < size.width + size.height; x += 22) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant StripePainter oldDelegate) => false;
}

/// Icon + text + action in a row; stacked vertically on narrow screens.
class ResponsiveRow extends StatelessWidget {
  const ResponsiveRow({
    super.key,
    required this.leading,
    required this.body,
    required this.action,
  });

  final Widget leading;
  final Widget body;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width < 640) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          leading,
          const SizedBox(height: 10),
          body,
          const SizedBox(height: 14),
          action,
        ],
      );
    }
    return Row(
      children: [
        leading,
        const SizedBox(width: 18),
        Expanded(child: body),
        const SizedBox(width: 12),
        action,
      ],
    );
  }
}
