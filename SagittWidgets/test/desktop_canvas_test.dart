import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_widgets/grid.dart';
import 'package:sagitt_widgets/layout_controller.dart';
import 'package:sagitt_widgets/modules/all.dart';
import 'package:sagitt_widgets/modules/module.dart';
import 'package:sagitt_widgets/ui/desktop_canvas.dart';

import 'helpers.dart';

const grid = GridSpec(cell: Size(110, 80), cols: 12, rows: 8);

void main() {
  late WidgetsHost host;
  late LayoutController layout;
  late List<List<Rect>?> regions;

  setUp(() async {
    await useTempDatabase();
    host = await openHost();
    await host.store.save(layoutOfV1(grid));
    layout = LayoutController(host.store, grid, allModules);
    regions = [];
  });

  Future<void> show(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          type: MaterialType.transparency,
          child: DesktopCanvas(
            host: host,
            layout: layout,
            motion: ValueNotifier(false),
            onRegion: regions.add,
          ),
        ),
      ),
    );
  }

  (int, int) saved(String id) {
    final p = host.store.load()!.firstWhere((p) => p.id == id);
    return (p.col, p.row);
  }

  testWidgets('drop snaps and saves', (tester) async {
    await show(tester);
    expect(regions.last, hasLength(7));
    // Panic starts at col 11, row 0 (the 1.0 layout).
    await tester.drag(find.text('STOP'), const Offset(-110, 400));
    await tester.pumpAndSettle();
    expect(saved('panic'), (10, 5));
    expect(regions.last, hasLength(7));
  });

  testWidgets('drop on occupied cell moves to nearest free', (tester) async {
    await show(tester);
    // Onto Progress (col 8, row 0): the nearest free cell is col 10, row 0.
    await tester.drag(find.text('STOP'), const Offset(-330, 0));
    await tester.pumpAndSettle();
    expect(saved('panic'), (10, 0));
  });

  testWidgets('escape cancels drag', (tester) async {
    await show(tester);
    final before = tester.getTopLeft(find.text('STOP'));
    final g = await tester.startGesture(tester.getCenter(find.text('STOP')));
    await g.moveBy(const Offset(-200, 200));
    await tester.pump();
    expect(regions.last, isNull, reason: 'whole window while dragging');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await g.up();
    await tester.pumpAndSettle();
    expect(saved('panic'), (11, 0));
    expect(tester.getTopLeft(find.text('STOP')), before);
    expect(regions.last, hasLength(7));
  });

  testWidgets('a smaller screen moves widgets back inside', (tester) async {
    await show(tester);
    layout.grid = const GridSpec(cell: Size(110, 80), cols: 9, rows: 7);
    await tester.pump();
    expect(regions.last, hasLength(7));
    for (final r in regions.last!) {
      expect(r.right <= 9 * 110 && r.bottom <= 7 * 80, isTrue, reason: '$r');
    }
  });

  testWidgets('an empty desktop covers nothing', (tester) async {
    for (final m in allModules) {
      layout.remove(m.id);
    }
    await show(tester);
    // Not null: that would put the window over every desktop icon.
    expect(regions.last, isEmpty);
  });

  testWidgets('right click offers settings and remove', (tester) async {
    await show(tester);
    await tester.tap(find.text('STOP'), buttons: kSecondaryButton);
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Settings of Stop'));
    await tester.pump();
    expect(host.panel.value, 'panic');

    await tester.tap(find.text('STOP'), buttons: kSecondaryButton);
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Remove Stop'));
    await tester.pump();
    expect(find.text('STOP'), findsNothing);
    expect(regions.last, hasLength(6));
    expect(host.store.quietAfterStop(DateTime.now()), isFalse);
  });
}
