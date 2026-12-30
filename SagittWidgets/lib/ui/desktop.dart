// Everything the window shows: the widgets and, when open, the settings
// panel. Decides which parts of the window exist for the mouse.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../host.dart';
import '../layout_controller.dart';
import 'desktop_canvas.dart';
import 'settings_panel.dart';

const _panelSize = Size(820, 560);

class Desktop extends StatefulWidget {
  const Desktop({
    super.key,
    required this.host,
    required this.layout,
    required this.motion,
    required this.onRegion,
    required this.system,
    this.escapeDown,
  });

  final WidgetsHost host;
  final LayoutController layout;
  final ValueListenable<bool> motion;

  /// Gets the rectangles (logical px) in use: empty means nothing at all,
  /// null the whole window (while something is being dragged).
  final void Function(List<Rect>? rects) onRegion;
  final SystemSettings system;
  final bool Function()? escapeDown;

  @override
  State<Desktop> createState() => _DesktopState();
}

class _DesktopState extends State<Desktop> {
  List<Rect>? _widgets = const [];
  Offset? _panelAt;
  bool _movingPanel = false;

  WidgetsHost get _host => widget.host;
  late final _state = Listenable.merge([_host.panel, _host.summoned, _host.hidden]);

  @override
  void initState() {
    super.initState();
    _state.addListener(_clip);
  }

  @override
  void dispose() {
    _state.removeListener(_clip);
    super.dispose();
  }

  Rect get _panelRect {
    final g = widget.layout.grid;
    final area = Size(g.cols * g.cell.width, g.rows * g.cell.height);
    final size = Size(
      _panelSize.width.clamp(0, area.width),
      _panelSize.height.clamp(0, area.height),
    );
    final at = _panelAt ?? (area - size as Offset) / 2;
    return Offset(
          at.dx.clamp(0, area.width - size.width),
          at.dy.clamp(0, area.height - size.height),
        ) &
        size;
  }

  void _clip() {
    final panel = _host.panel.value != null;
    final called = _host.summoned.value;
    final List<Rect>? widgets;
    if (_host.hidden.value) {
      widgets = const [];
    } else if (!panel && called != null && _widgets != null) {
      widgets = [
        for (final p in widget.layout.placements)
          if (p.id == called) p.rectIn(widget.layout.grid),
      ];
    } else {
      widgets = _widgets;
    }
    widget.onRegion(
      _movingPanel || widgets == null ? null : [...widgets, if (panel) _panelRect],
    );
  }

  void _movePanel(Offset delta) => setState(() {
    _panelAt = _panelRect.topLeft + delta;
    if (!_movingPanel) {
      _movingPanel = true;
      _clip();
    }
  });

  void _panelMoved() {
    setState(() => _movingPanel = false);
    _clip();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_state, widget.layout]),
    builder: (context, _) => Stack(
      children: [
        // Kept alive while hidden: what runs in a widget only waits.
        Visibility(
          visible: !_host.hidden.value,
          maintainState: true,
          child: DesktopCanvas(
            host: _host,
            layout: widget.layout,
            motion: widget.motion,
            escapeDown: widget.escapeDown,
            onRegion: (rects) {
              _widgets = rects;
              _clip();
            },
          ),
        ),
        if (_host.panel.value case final page?)
          Positioned.fromRect(
            rect: _panelRect,
            child: SettingsPanel(
              host: _host,
              layout: widget.layout,
              system: widget.system,
              page: page,
              onMove: _movePanel,
              onMoved: _panelMoved,
            ),
          ),
      ],
    ),
  );
}
