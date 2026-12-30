import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_widgets/grid.dart';
import 'package:sagitt_widgets/layout_controller.dart';
import 'package:sagitt_widgets/layout_store.dart';
import 'package:sagitt_widgets/modules/all.dart';
import 'package:sagitt_widgets/modules/module.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import 'helpers.dart';

const _big = GridSpec(cell: Size(110, 80), cols: 24, rows: 12);
const _small = GridSpec(cell: Size(110, 80), cols: 5, rows: 3);
const _v1 = {'phrase', 'progress', 'panic', 'timer', 'tasks', 'domLink', 'slideshow'};

WidgetModule _module(String id) => allModules.firstWhere((m) => m.id == id);

void main() {
  setUp(useTempDatabase);

  Future<LayoutController> open([GridSpec g = _big]) async => LayoutController(
    await LayoutStore.open(),
    g,
    allModules,
    layoutOfV1: layoutOfV1,
  );
  Set<String> shown(LayoutController c) => {for (final p in c.placements) p.id};

  test('module ids are unique and keep the names 1.0 saved', () {
    final ids = [for (final m in allModules) m.id];
    expect(ids.toSet(), hasLength(ids.length));
    expect(ids, containsAll(_v1));
  });

  test('a new installation starts empty', () async {
    expect((await open()).placements, isEmpty);
  });

  test('an update from 1.0 without a saved layout keeps its seven widgets', () async {
    await openSagittarixComponent('widgets', name: 'SagittWidgets', version: 1);
    expect(shown(await open()), _v1);
    // And still after the next start, when the version is already 2.
    expect(shown(await open()), _v1);
  });

  test('an update from 1.0 with a saved layout keeps that layout', () async {
    final old = await openSagittarixComponent('widgets', name: 'SagittWidgets', version: 1);
    await old.setString('layout', '{"placements":[{"kind":"timer","col":3,"row":4}]}');
    final p = (await open()).placements.single;
    expect((p.id, p.col, p.row), ('timer', 3, 4));
  });

  test('unknown and repeated widgets in a saved layout are skipped', () async {
    final store = await LayoutStore.open();
    await store.save([
      (id: 'timer', col: 0, row: 0),
      (id: 'timer', col: 5, row: 5),
      (id: 'from_the_future', col: 1, row: 1),
    ]);
    expect((await open()).placements, hasLength(1));
  });

  test('add puts the widget near the top right corner and saves it', () async {
    final c = await open();
    expect(c.add(_module('phrase')), isTrue);
    expect((c.placements.single.col, c.placements.single.row), (20, 0));
    expect(c.add(_module('timer')), isTrue);
    expect(c.placements[0].overlaps(c.placements[1]), isFalse);
    expect(shown(await open()), {'phrase', 'timer'});
  });

  test('add without room changes nothing', () async {
    final c = await open(_small);
    expect(c.add(_module('phrase')), isTrue);
    expect(c.add(_module('tasks')), isFalse);
    expect(c.isAdded('tasks'), isFalse);
    expect(shown(c), {'phrase'});
  });

  test('remove keeps the settings of the widget', () async {
    final store = await LayoutStore.open();
    final c = LayoutController(store, _big, allModules)..add(_module('timer'));
    await store.module('timer').put({'x': 7});
    c.remove('timer');
    expect(c.placements, isEmpty);
    expect((await LayoutStore.open()).module('timer').count('x'), 7);
    // An emptied desktop stays empty; it is not a new installation.
    expect((await open()).placements, isEmpty);
    expect((await LayoutStore.open()).load(), isEmpty);
  });

  test('a widget without room on a smaller screen comes back', () async {
    final c = await open();
    c
      ..add(_module('tasks'))
      ..add(_module('phrase'));
    c.grid = _small;
    expect(c.placements, hasLength(1));
    expect(c.isAdded('tasks') && c.isAdded('phrase'), isTrue);
    // Moving the visible one must not drop the other.
    c.place(c.placements.single.moved(0, 0));
    c.grid = _big;
    expect(shown(c), {'tasks', 'phrase'});
  });

  test('tidy keeps the same widgets, without overlaps', () async {
    final c = await open();
    for (final m in allModules) {
      c.add(m);
    }
    final before = shown(c);
    c
      ..place(c.placements.first.moved(0, 9))
      ..tidy();
    expect(shown(c), before);
    for (final a in c.placements) {
      expect(_big.fits(a), isTrue);
      expect(c.placements.where((b) => b.id != a.id).any(a.overlaps), isFalse);
    }
  });
}
