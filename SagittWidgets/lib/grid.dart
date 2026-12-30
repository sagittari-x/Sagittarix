// The desktop icon grid and where widgets sit on it. Positions are kept in
// cells, never pixels, so a DPI or resolution change keeps the layout.
import 'package:flutter/painting.dart';

import 'modules/module.dart';

/// Gap between a widget's edge and its cells' edge, in logical pixels.
const widgetMargin = 4.0;

class GridSpec {
  const GridSpec({required this.cell, required this.cols, required this.rows});

  factory GridSpec.fromArea(Rect area, Size cell) => GridSpec(
    cell: cell,
    cols: (area.width / cell.width).floor(),
    rows: (area.height / cell.height).floor(),
  );

  final Size cell;
  final int cols;
  final int rows;

  bool fits(Placement p) =>
      p.col >= 0 &&
      p.row >= 0 &&
      p.col + p.module.cols <= cols &&
      p.row + p.module.rows <= rows;

  bool sameAs(GridSpec o) => cols == o.cols && rows == o.rows && cell == o.cell;
}

class Placement {
  const Placement({required this.module, required this.col, required this.row});

  final WidgetModule module;
  final int col;
  final int row;

  String get id => module.id;

  Placement moved(int col, int row) =>
      Placement(module: module, col: col, row: row);

  Rect rectIn(GridSpec g) => Rect.fromLTWH(
    col * g.cell.width + widgetMargin,
    row * g.cell.height + widgetMargin,
    module.cols * g.cell.width - 2 * widgetMargin,
    module.rows * g.cell.height - 2 * widgetMargin,
  );

  bool overlaps(Placement o) =>
      col < o.col + o.module.cols &&
      o.col < col + module.cols &&
      row < o.row + o.module.rows &&
      o.row < row + module.rows;
}

/// The cell under a widget dropped with its top-left corner at [topLeft],
/// kept inside the grid.
Placement snap(GridSpec g, WidgetModule m, Offset topLeft) => Placement(
  module: m,
  col: (topLeft.dx / g.cell.width).round().clamp(0, (g.cols - m.cols).clamp(0, g.cols)),
  row: (topLeft.dy / g.cell.height).round().clamp(0, (g.rows - m.rows).clamp(0, g.rows)),
);

/// The free spot closest to [want] (in cells), or null when none is left.
Placement? nearestFree(GridSpec g, Placement want, List<Placement> others) {
  Placement? best;
  var bestDistance = 1 << 30;
  for (var row = 0; row + want.module.rows <= g.rows; row++) {
    for (var col = 0; col + want.module.cols <= g.cols; col++) {
      final d = (col - want.col).abs() + (row - want.row).abs();
      if (d >= bestDistance) continue;
      final p = want.moved(col, row);
      if (others.any(p.overlaps)) continue;
      best = p;
      bestDistance = d;
    }
  }
  return best;
}

/// Where a newly added widget goes: as close to the top right corner as the
/// widgets already there allow. Null when it does not fit anywhere.
Placement? freeCorner(GridSpec g, WidgetModule m, List<Placement> others) =>
    nearestFree(g, Placement(module: m, col: g.cols - m.cols, row: 0), others);

/// Fits a saved layout into [g]: clamps each widget inside and moves
/// collisions to the nearest free spot (earlier widgets keep their place).
/// Widgets that find no room are left out.
List<Placement> reflow(GridSpec g, List<Placement> saved) {
  final out = <Placement>[];
  for (final p in saved) {
    final clamped = p.moved(
      p.col.clamp(0, (g.cols - p.module.cols).clamp(0, g.cols)),
      p.row.clamp(0, (g.rows - p.module.rows).clamp(0, g.rows)),
    );
    final placed = g.fits(clamped) && !out.any(clamped.overlaps)
        ? clamped
        : nearestFree(g, clamped, out);
    if (placed != null) out.add(placed);
  }
  return out;
}
