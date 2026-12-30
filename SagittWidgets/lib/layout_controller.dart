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
    final saved =
        _store.load() ?? (_store.fromV1 ? layoutOfV1?.call(_grid) : null);
    final seen = <String>{};
    _saved = [
      for (final s in saved ?? const <SavedPlacement>[])
        if (modules.where((m) => m.id == s.id).firstOrNull case final m?)
          if (seen.add(s.id)) Placement(module: m, col: s.col, row: s.row),
    ];
    _shown = reflow(_grid, _saved);
    if (_store.load() == null && _saved.isNotEmpty) _save();
  }

  final LayoutStore _store;

  /// Every module there is, in the order the settings panel lists them.
  final List<WidgetModule> modules;

  /// Added widgets, including those the current screen has no room for.
  late List<Placement> _saved;
  late List<Placement> _shown;
  GridSpec _grid;

  GridSpec get grid => _grid;
  set grid(GridSpec g) {
    if (g.sameAs(_grid)) return;
    _grid = g;
    _shown = reflow(g, _saved);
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

  void remove(String id) {
    _saved.removeWhere((p) => p.id == id);
    _set([for (final p in _shown) if (p.id != id) p]);
  }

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

  void _set(List<Placement> shown) {
    _saved = [
      ...shown,
      for (final p in _saved) if (!shown.any((s) => s.id == p.id)) p,
    ];
    _shown = shown;
    _save();
    notifyListeners();
  }

  void _save() => unawaited(
    _store.save([for (final p in _saved) (id: p.id, col: p.col, row: p.row)]),
  );
}
