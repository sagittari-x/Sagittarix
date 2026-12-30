// All widgets on the desktop: placed on the icon grid, dragged with snapping.
// Outside a drag the window is clipped to the widgets, so clicks next to
// them reach the desktop.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../data/ecosystem.dart';
import '../grid.dart';
import '../layout_controller.dart';
import '../modules/module.dart';
import 'widget_shell.dart';

class DesktopCanvas extends StatefulWidget {
  const DesktopCanvas({
    super.key,
    required this.host,
    required this.layout,
    required this.motion,
    this.onRegion,
    this.escapeDown,
  });

  final WidgetsHost host;
  final LayoutController layout;
  final ValueListenable<bool> motion;

  /// Gets the rectangles (logical px) the widgets take up; null while
  /// dragging means the whole window.
  final void Function(List<Rect>? rects)? onRegion;

  /// Polled during a drag: the window never takes keyboard focus on the
  /// desktop, so Esc is read from the system instead of key events.
  final bool Function()? escapeDown;

  @override
  State<DesktopCanvas> createState() => _DesktopCanvasState();
}

class _DesktopCanvasState extends State<DesktopCanvas> {
  /// Ids of the widget being dragged and the one showing its menu.
  String? _dragging;
  String? _menu;
  Offset _delta = Offset.zero;
  Timer? _escPoll;

  LayoutController get _layout => widget.layout;
  GridSpec get _g => _layout.grid;

  late final _changes = Listenable.merge([
    _layout,
    widget.host.store,
    widget.host.eco,
    widget.motion,
  ]);

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    _layout.addListener(_clip);
    _clip();
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _layout.removeListener(_clip);
    _escPoll?.cancel();
    super.dispose();
  }

  void _clip() => widget.onRegion?.call(
    _dragging != null
        ? null
        : [for (final p in _layout.placements) p.rectIn(_g)],
  );

  bool _onKey(KeyEvent e) {
    if (_dragging == null || e is! KeyDownEvent) return false;
    if (e.logicalKey != LogicalKeyboardKey.escape) return false;
    _cancel();
    return true;
  }

  void _start(String id) {
    setState(() {
      _dragging = id;
      _menu = null;
      _delta = Offset.zero;
    });
    _clip();
    if (widget.escapeDown case final down?) {
      _escPoll = Timer.periodic(const Duration(milliseconds: 50), (_) {
        if (down()) _cancel();
      });
    }
  }

  void _cancel() {
    if (_dragging == null) return;
    _escPoll?.cancel();
    _escPoll = null;
    setState(() => _dragging = null);
    _clip();
  }

  void _drop() {
    final old = _dragged;
    if (old == null) return _cancel(); // cancelled, or removed meanwhile
    final others = [
      for (final p in _layout.placements) if (p.id != old.id) p,
    ];
    final want = snap(_g, old.module, _target(old));
    final placed = others.any(want.overlaps) ? nearestFree(_g, want, others) : want;
    _cancel();
    if (placed != null) _layout.place(placed);
  }

  Placement? get _dragged => _dragging == null
      ? null
      : _layout.placements.where((p) => p.id == _dragging).firstOrNull;

  /// Top-left of the dragged widget's cell box (margin removed).
  Offset _target(Placement p) =>
      p.rectIn(_g).topLeft + _delta - const Offset(widgetMargin, widgetMargin);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _changes,
    builder: (context, _) {
      final host = widget.host;
      final neutral = host.neutral;
      final motion = widget.motion.value && host.store.motion && !neutral;
      final dragged = _dragged;
      return Stack(
        children: [
          if (dragged != null) ..._dragGuide(dragged, host.eco.value),
          for (final p in _layout.placements)
            AnimatedPositioned.fromRect(
              key: ValueKey(p.id),
              duration: p.id == _dragging || !motion
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
              curve: Curves.easeOutBack,
              rect: p.id == _dragging
                  ? p.rectIn(_g).shift(_delta)
                  : p.rectIn(_g),
              child: GestureDetector(
                dragStartBehavior: DragStartBehavior.down,
                onPanStart: (_) => _start(p.id),
                onPanUpdate: (d) {
                  if (_dragging == p.id) setState(() => _delta += d.delta);
                },
                onPanEnd: (_) => _drop(),
                onPanCancel: _cancel,
                onSecondaryTap: () => setState(() => _menu = p.id),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    buildModule(
                      p.module,
                      ModuleContext(
                        host: host,
                        data: host.store.module(p.id),
                        neutral: neutral,
                        motion: motion,
                      ),
                    ),
                    if (_menu == p.id) _menuOver(p.module),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );

  /// Settings and Remove, drawn on the widget itself: the window is clipped
  /// to the widgets, so a menu beside it would be cut off.
  Widget _menuOver(WidgetModule m) {
    final name = m.nameIn(neutral: widget.host.neutral);
    final roomy = m.cols * m.rows >= 4;
    void close() => setState(() => _menu = null);
    return MouseRegion(
      onExit: (_) => close(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: close,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xF20B0A12),
            borderRadius: BorderRadius.circular(roomy ? 20 : 16),
          ),
          child: Center(
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                PillButton(
                  icon: Icons.tune_rounded,
                  label: roomy ? 'Settings' : null,
                  hint: 'Settings of $name',
                  onTap: () {
                    close();
                    widget.host.panel.value = m.id;
                  },
                ),
                PillButton(
                  icon: Icons.close_rounded,
                  label: roomy ? 'Remove' : null,
                  hint: 'Remove $name',
                  onTap: () {
                    close();
                    _layout.remove(m.id);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Dashed cells around the widget, the target lit in the accent, and the
  /// size hint.
  List<Widget> _dragGuide(Placement p, EcosystemState s) {
    final accent = Color(s.app?.accent ?? SagittarixColors.defaultAccent.toARGB32());
    final target = snap(_g, p.module, _target(p));
    final cw = _g.cell.width, ch = _g.cell.height;
    final now = p.rectIn(_g).shift(_delta);
    return [
      for (var row = target.row - 2; row < target.row + p.module.rows + 2; row++)
        for (var col = target.col - 2; col < target.col + p.module.cols + 2; col++)
          if (col >= 0 && row >= 0 && col < _g.cols && row < _g.rows)
            Positioned(
              left: col * cw + 1,
              top: row * ch + 1,
              width: cw - 2,
              height: ch - 2,
              child: const _DashedCell(),
            ),
      Positioned.fromRect(
        rect: target.rectIn(_g),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: accent.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: accent.withValues(alpha: .7), width: 1.5),
            boxShadow: accentGlow(accent, .35, 24),
          ),
        ),
      ),
      Positioned(
        left: now.right - 40,
        top: now.bottom - 4,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xE60B0A12),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: accent.withValues(alpha: .5)),
          ),
          child: Text(
            '${p.module.cols} × ${p.module.rows} · snap to icon grid',
            style: const TextStyle(color: SagittarixColors.ink, fontSize: 11),
          ),
        ),
      ),
    ];
  }
}

class _DashedCell extends StatelessWidget {
  const _DashedCell();

  @override
  Widget build(BuildContext context) => const CustomPaint(painter: _DashPainter());
}

class _DashPainter extends CustomPainter {
  const _DashPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: .18)
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(10)));
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 8) {
        canvas.drawPath(metric.extractPath(d, d + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
