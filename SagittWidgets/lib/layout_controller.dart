// Which widgets are on the desktop and where. The only writer of the saved
// layout.
import 'dart:async';

import 'package:flutter/foundation.dart';

import 'grid.dart';
import 'layout_store.dart';
import 'modules/module.dart';

class LayoutController extends ChangeNotifier {
  LayoutController(
    this._store,
    this._grid,
    this.modules, {
    List<SavedPlacement> Function(GridSpec g)? layoutOfV1,
  }) {
    _saved = _known(
      _store.load() ?? (_store.fromV1 ? layoutOfV1?.call(_grid) : null),
    );
    _shown = _onThisScreen();
    if (_store.load() == null && _saved.isNotEmpty) {
      unawaited(_store.save(_plain(_saved)));
    }
  }

  final LayoutStore _store;

  /// Every module there is, in the order the settings panel lists them.
  final List<WidgetModule> modules;

  /// Added widgets, including those the current screen has no room for, and
  /// where they go on a screen that has no layout of its own yet.
  late List<Placement> _saved;
  late List<Placement> _shown;
  GridSpec _grid;

  GridSpec get grid => _grid;
  set grid(GridSpec g) {
    if (g.sameAs(_grid)) return;
    _grid = g;
    _shown = _onThisScreen();
    notifyListeners();
  }

  /// Widgets on the desktop right now.
  List<Placement> get placements => _shown;

  bool isAdded(String id) => _saved.any((p) => p.id == id);
  bool isShown(String id) => _shown.any((p) => p.id == id);

  /// False when there is no room; nothing changes then.
  bool add(WidgetModule m) {
    if (isAdded(m.id)) return true;
    final spot = freeCorner(_grid, m, _shown);
    if (spot == null) return false;
    _set([..._shown, spot]);
    return true;
  }

  void remove(String id) =>
      _set([for (final p in _shown) if (p.id != id) p], without: id);

  /// Moves a widget that is already on the desktop.
  void place(Placement p) => _set([
    for (final o in _shown) if (o.id != p.id) o,
    p,
  ]);

  /// Packs the added widgets into the top right corner, biggest first.
  void tidy() {
    final all = [for (final p in _saved) p.module]
      ..sort((a, b) => (b.cols * b.rows).compareTo(a.cols * a.rows));
    final out = <Placement>[];
    for (final m in all) {
      if (freeCorner(_grid, m, out) case final p?) out.add(p);
    }
    _set(out);
  }

  void _set(List<Placement> shown, {String? without}) {
    // Changes on a screen too small for the saved layout stay on that screen.
    final (first, rest) = _saved.every(_grid.fits)
        ? (shown, _saved)
        : (_saved, shown);
    _saved = [
      for (final p in first) if (p.id != without) p,
      for (final p in rest)
        if (p.id != without && !first.any((f) => f.id == p.id)) p,
    ];
    _shown = shown;
    unawaited(_store.save(_plain(_saved)));
    unawaited(_store.saveScreen(_screen, _plain(shown)));
    notifyListeners();
  }

  String get _screen => '${_grid.cols}x${_grid.rows}';

  /// The added widgets where they last were on a screen of this size, the
  /// others as in [_saved].
  List<Placement> _onThisScreen() {
    final own = _known(_store.load(_screen));
    return reflow(_grid, [
      for (final p in own) if (isAdded(p.id)) p,
      for (final p in _saved) if (!own.any((o) => o.id == p.id)) p,
    ]);
  }

  /// Without repeated widgets and those this version does not have.
  List<Placement> _known(List<SavedPlacement>? saved) {
    final seen = <String>{};
    return [
      for (final s in saved ?? const <SavedPlacement>[])
        if (modules.where((m) => m.id == s.id).firstOrNull case final m?)
          if (seen.add(s.id)) Placement(module: m, col: s.col, row: s.row),
    ];
  }

  static List<SavedPlacement> _plain(List<Placement> placements) => [
    for (final p in placements) (id: p.id, col: p.col, row: p.row),
  ];
}
