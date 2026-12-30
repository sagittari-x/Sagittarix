import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_widgets/grid.dart';
import 'package:sagitt_widgets/layout_store.dart';
import 'package:sagitt_widgets/modules/all.dart';
import 'package:sagitt_widgets/modules/module.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

WidgetModule mod(String id) => allModules.firstWhere((m) => m.id == id);

const cell = Size(76, 76);
final grid = GridSpec(cell: cell, cols: 20, rows: 12);

Placement at(String id, int c, int r) => Placement(module: mod(id), col: c, row: r);

List<Placement> v1Layout(GridSpec g) => [for (final s in layoutOfV1(g)) at(s.id, s.col, s.row)];

void main() {
  test('sizes follow the design', () {
    expect([mod('phrase').cols, mod('phrase').rows], [4, 2]);
    expect([mod('tasks').cols, mod('tasks').rows], [3, 3]);
    expect([mod('panic').cols, mod('panic').rows], [1, 1]);
    expect([mod('slideshow').cols, mod('slideshow').rows], [2, 3]);
  });

  test('grid from work area counts whole cells', () {
    final g = GridSpec.fromArea(const Rect.fromLTWH(0, 0, 1920, 1040), const Size(110, 80));
    expect([g.cols, g.rows], [17, 13]);
  });

  test('snap rounds to nearest cell', () {
    final p = snap(grid, mod('phrase'), const Offset(10 * 76 + 31, 6 * 76 + 22));
    expect([p.col, p.row], [10, 6]);
  });

  test('snap clamps inside grid', () {
    final p = snap(grid, mod('phrase'), const Offset(19 * 76, 11 * 76));
    expect([p.col, p.row], [16, 10]);
  });

  test('rectIn applies 4 px margin', () {
    expect(at('progress', 1, 2).rectIn(grid),
        const Rect.fromLTWH(76 + 4, 152 + 4, 152 - 8, 152 - 8));
  });

  test('nearestFree skips occupied cells', () {
    final taken = at('progress', 10, 6);
    final p = nearestFree(grid, at('progress', 10, 6), [taken])!;
    expect(p.overlaps(taken), isFalse);
    expect((p.col - 10).abs() + (p.row - 6).abs(), 2);
  });

  test('nearestFree returns null when the grid is full', () {
    final tiny = GridSpec(cell: cell, cols: 2, rows: 2);
    expect(nearestFree(tiny, at('panic', 0, 0), [at('progress', 0, 0)]), isNull);
  });

  test('reflow after smaller screen keeps everything inside without overlaps', () {
    final saved = v1Layout(grid);
    final small = GridSpec(cell: cell, cols: 14, rows: 9);
    final out = reflow(small, saved);
    expect(out.length, saved.length);
    for (final p in out) {
      expect(p.col + p.module.cols <= small.cols && p.row + p.module.rows <= small.rows, isTrue);
      for (final o in out) {
        if (!identical(o, p)) expect(p.overlaps(o), isFalse);
      }
    }
  });

  test('the 1.0 layout fits with every widget', () {
    expect(reflow(grid, v1Layout(grid)), hasLength(7));
  });

  group('LayoutStore', () {
    late Directory dir;
    setUp(() async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      dir = await Directory.systemTemp.createTemp('widgets_layout');
      debugUseSagittarixDatabaseAt('${dir.path}${Platform.pathSeparator}t.db');
    });
    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      debugUseSagittarixDatabaseAt('${dir.path}${Platform.pathSeparator}x.db');
    });

    test('saves and loads placements and settings', () async {
      final store = await LayoutStore.open();
      expect(store.load(), isNull);
      await store.save([(id: 'timer', col: 3, row: 4)]);
      await store.setNeutral(true);
      await store.setSource('kitty');
      final again = await LayoutStore.open();
      expect(again.load()!.single, (id: 'timer', col: 3, row: 4));
      expect(again.neutral, isTrue);
      expect(again.source, 'kitty');
    });
  });
}
