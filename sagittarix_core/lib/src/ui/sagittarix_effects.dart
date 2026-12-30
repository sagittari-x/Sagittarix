// Shared Sagittarix effects: glass, neon and motion, modelled on Good Boy
// (living glow backdrop, cards lifting on hover, breathing neon, staggered entry).
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import 'sagittarix_theme.dart';

/// Whether animations are on (app setting + system setting).
/// Set in `MaterialApp.builder`.
bool sagittarixMotion = true;

/// Animation duration – zero when animations are off.
Duration sxMs(int milliseconds) =>
    sagittarixMotion ? Duration(milliseconds: milliseconds) : Duration.zero;

/// Fade-and-scale page transition (e.g. into the viewer).
Route<T> sagittarixFadeRoute<T>(Widget page) => PageRouteBuilder<T>(
  transitionDuration: sxMs(280),
  reverseTransitionDuration: sxMs(220),
  pageBuilder: (_, _, _) => page,
  transitionsBuilder: (_, animation, _, child) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: ScaleTransition(
        scale: Tween(begin: .97, end: 1.0).animate(curved),
        child: child,
      ),
    );
  },
);

// ---------------------------------------------------------------------------
// Backdrop

/// Living backdrop: slowly drifting accent glows and twinkling particles.
class SagittarixBackdrop extends StatefulWidget {
  const SagittarixBackdrop({
    super.key,
    required this.child,
    this.particles = true,
    this.overContent = false,
  });

  final Widget child;
  final bool particles;

  /// Also draws a fainter copy above [child], for screens whose images would
  /// otherwise hide the backdrop. It never intercepts taps.
  final bool overContent;

  @override
  State<SagittarixBackdrop> createState() => _SagittarixBackdropState();
}

class _SagittarixBackdropState extends State<SagittarixBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 40),
  );

  void _sync() {
    if (sagittarixMotion && !_clock.isAnimating) {
      _clock.repeat();
    } else if (!sagittarixMotion && _clock.isAnimating) {
      _clock.stop();
    }
  }

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant SagittarixBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _sync();
    final accent = Theme.of(context).colorScheme.primary;
    return DecoratedBox(
      decoration: const BoxDecoration(color: SagittarixColors.bg),
      child: CustomPaint(
        painter: _BackdropPainter(accent, _clock, widget.particles),
        foregroundPainter: widget.overContent
            ? _BackdropPainter(accent, _clock, widget.particles, strength: .6)
            : null,
        child: RepaintBoundary(child: widget.child),
      ),
    );
  }
}

class _BackdropPainter extends CustomPainter {
  _BackdropPainter(this.accent, this.clock, this.particles, {this.strength = 1})
    : super(repaint: clock);

  final Color accent;
  final Animation<double> clock;
  final bool particles;
  final double strength;

  static final _dots = sparkleDots(44);

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.value;
    final a = t * math.pi * 2;

    void glow(Offset center, double radius, double alpha) {
      final rect = Rect.fromCircle(center: center, radius: radius);
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = RadialGradient(
            colors: [
              accent.withValues(alpha: alpha * strength),
              accent.withValues(alpha: 0),
            ],
          ).createShader(rect),
      );
    }

    glow(
      Offset(
        size.width * (.2 + .08 * math.sin(a)),
        size.height * (-.05 + .07 * math.cos(a)),
      ),
      size.width * .55,
      .20,
    );
    glow(
      Offset(
        size.width * (1.0 + .05 * math.cos(a * 2)),
        size.height * (.5 + .14 * math.sin(a)),
      ),
      size.width * .4,
      .09,
    );
    glow(
      Offset(size.width * (.55 + .18 * math.sin(a + 2)), size.height * 1.05),
      size.width * .35,
      .07,
    );

    if (particles) paintSparkles(canvas, size, t, accent, _dots, strength);
  }

  @override
  bool shouldRepaint(covariant _BackdropPainter old) =>
      old.accent != accent ||
      old.clock != clock ||
      old.particles != particles ||
      old.strength != strength;
}

/// One particle: (x, y, radius, phase, speed), x/y/phase normalised.
typedef SparkleDot = (double, double, double, double, double);

/// A fixed, repeatable particle field.
List<SparkleDot> sparkleDots(int count, {int seed = 0}) => [
  for (var i = 0; i < count; i++)
    () {
      final r = math.Random(i * 7919 + 29 + seed * 104729);
      return (
        r.nextDouble(),
        r.nextDouble(),
        .6 + r.nextDouble() * 1.6,
        r.nextDouble(),
        .4 + r.nextDouble() * .8,
      );
    }(),
];

/// Rising, twinkling dots; [t] runs 0..1 over one 40 s cycle.
void paintSparkles(
  Canvas canvas,
  Size size,
  double t,
  Color accent,
  List<SparkleDot> dots,
  double strength,
) {
  final a = t * math.pi * 2;
  final dot = Paint();
  for (final (x, y, radius, phase, speed) in dots) {
    final yy = (y - t * speed * 2) % 1.0;
    final twinkle = .5 + .5 * math.sin(a * 6 + phase * math.pi * 2);
    final center = Offset(
      (x + .015 * math.sin(a * 2 + phase * 6)) * size.width,
      yy * size.height,
    );
    dot.color = accent.withValues(alpha: .06 * twinkle * strength);
    canvas.drawCircle(center, radius * 3.2, dot);
    dot.color = accent.withValues(alpha: (.12 + .4 * twinkle) * strength);
    canvas.drawCircle(center, radius, dot);
  }
}

/// The backdrop's particles on their own, for small surfaces (widgets).
/// Repaints at ~30 fps; paints nothing while disabled or motion is off.
class SparkleField extends StatefulWidget {
  const SparkleField({
    super.key,
    required this.accent,
    this.count = 8,
    this.seed = 0,
    this.enabled = true,
  });

  final Color accent;
  final int count;
  final int seed;
  final bool enabled;

  @override
  State<SparkleField> createState() => _SparkleFieldState();
}

class _SparkleFieldState extends State<SparkleField>
    with SingleTickerProviderStateMixin {
  late final _t = ValueNotifier<double>(0);
  late final _ticker = createTicker(_onTick);
  late var _dots = sparkleDots(widget.count, seed: widget.seed);
  Duration _last = Duration.zero;

  bool get _on => widget.enabled && sagittarixMotion;

  void _onTick(Duration elapsed) {
    if (elapsed - _last < const Duration(milliseconds: 33)) return;
    _last = elapsed;
    _t.value = (elapsed.inMicroseconds / 40e6) % 1.0;
  }

  void _sync() {
    if (_on && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    } else if (!_on && _ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void didUpdateWidget(covariant SparkleField old) {
    super.didUpdateWidget(old);
    if (old.count != widget.count || old.seed != widget.seed) {
      _dots = sparkleDots(widget.count, seed: widget.seed);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _sync();
    if (!_on) return const SizedBox.expand();
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _SparklePainter(widget.accent, _t, _dots),
      ),
    );
  }
}

class _SparklePainter extends CustomPainter {
  _SparklePainter(this.accent, this.t, this.dots) : super(repaint: t);

  final Color accent;
  final ValueNotifier<double> t;
  final List<SparkleDot> dots;

  @override
  void paint(Canvas canvas, Size size) =>
      paintSparkles(canvas, size, t.value, accent, dots, 1);

  @override
  bool shouldRepaint(covariant _SparklePainter old) =>
      old.accent != accent || old.dots != dots;
}

// ---------------------------------------------------------------------------
// Glass

/// Glass card – the basic Sagittarix building block.
/// A tappable card lifts on hover and lights a neon border.
class GlassBox extends StatefulWidget {
  const GlassBox({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = SagittarixShapes.radius,
    this.blur = false,
    this.glow = false,
    this.fill,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius radius;

  /// Blur whatever is behind the card (frosted glass).
  final bool blur;

  /// Constant neon glow (e.g. when the card has something new).
  final bool glow;
  final Color? fill;
  final VoidCallback? onTap;

  @override
  State<GlassBox> createState() => _GlassBoxState();
}

class _GlassBoxState extends State<GlassBox> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final interactive = widget.onTap != null;
    final lit = interactive && _hover;

    Widget box = AnimatedContainer(
      duration: sxMs(180),
      curve: Curves.easeOutCubic,
      transform: Matrix4.translationValues(
        0,
        lit && sagittarixMotion ? -3 : 0,
        0,
      ),
      decoration: BoxDecoration(
        color:
            widget.fill ??
            (lit ? const Color(0x14FFFFFF) : SagittarixColors.glass),
        borderRadius: widget.radius,
        border: Border.all(
          color: lit
              ? accent.withValues(alpha: .55)
              : widget.glow
              ? accent.withValues(alpha: .4)
              : SagittarixColors.glassBorder,
        ),
        boxShadow: lit
            ? accentGlow(accent, .28, 28)
            : widget.glow
            ? accentGlow(accent, .2, 30)
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: widget.radius,
          onTap: widget.onTap,
          child: Padding(padding: widget.padding, child: widget.child),
        ),
      ),
    );

    if (widget.blur) {
      box = Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: widget.radius,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: const SizedBox.expand(),
              ),
            ),
          ),
          box,
        ],
      );
    }
    if (interactive) {
      box = MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: box,
      );
    }
    return box;
  }
}

/// Strongly blurred panel (navigation, toolbars).
class FrostedPanel extends StatelessWidget {
  const FrostedPanel({
    super.key,
    required this.child,
    this.border = const Border(),
    this.radius = BorderRadius.zero,
    this.tint = const Color(0x8C0B0A12),
  });

  final Widget child;
  final Border border;
  final BorderRadius radius;
  final Color tint;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: radius,
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tint,
          border: border,
          borderRadius: radius,
        ),
        child: child,
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Neon

/// Slowly breathing accent glow around a primary action.
class NeonPulse extends StatefulWidget {
  const NeonPulse({
    super.key,
    required this.child,
    this.radius = 12,
    this.enabled = true,
    this.intensity = 1,
  });

  final Widget child;
  final double radius;
  final bool enabled;
  final double intensity;

  @override
  State<NeonPulse> createState() => _NeonPulseState();
}

class _NeonPulseState extends State<NeonPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.enabled && sagittarixMotion;
    if (on && !_c.isAnimating) _c.repeat(reverse: true);
    if (!on && _c.isAnimating) _c.stop();
    if (!widget.enabled) return widget.child;
    final accent = Theme.of(context).colorScheme.primary;
    final k = widget.intensity;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final v = sagittarixMotion ? Curves.easeInOut.transform(_c.value) : .5;
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: (.22 + .33 * v) * k),
                blurRadius: (12 + 20 * v) * k,
                spreadRadius: (1 + 2 * v) * k,
              ),
            ],
          ),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

/// Heading with an accent gradient and soft neon glow.
class NeonTitle extends StatelessWidget {
  const NeonTitle(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final base = (style ?? Theme.of(context).textTheme.headlineMedium)!;
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (rect) => LinearGradient(
        colors: [SagittarixColors.ink, accentLight(accent), accent],
        stops: const [0, .6, 1],
      ).createShader(rect),
      child: Text(
        text,
        style: base.copyWith(
          shadows: [
            Shadow(color: accent.withValues(alpha: .55), blurRadius: 18),
          ],
        ),
      ),
    );
  }
}

/// Thin glowing accent line (e.g. under a heading).
class NeonLine extends StatelessWidget {
  const NeonLine({super.key, this.width = 42});

  final double width;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Container(
      width: width,
      height: 3,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(3),
        gradient: LinearGradient(colors: [accent, accentLight(accent)]),
        boxShadow: accentGlow(accent, .7, 10),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Motion

/// Staggered entry: fades in while sliding up.
/// [order] delays the start by 60 ms per position.
class Reveal extends StatelessWidget {
  const Reveal({
    super.key,
    required this.child,
    this.order = 0,
    this.offset = 22,
  });

  final Widget child;
  final int order;
  final double offset;

  @override
  Widget build(BuildContext context) {
    if (!sagittarixMotion) return child;
    final delay = order.clamp(0, 12) * 60;
    final total = delay + 480;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(delay / total, 1, curve: Curves.easeOutCubic),
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, (1 - v) * offset),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
