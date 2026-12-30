import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_widgets/grid.dart';
import 'package:sagitt_widgets/layout_controller.dart';
import 'package:sagitt_widgets/layout_store.dart';
import 'package:sagitt_widgets/modules/module.dart';
import 'package:sagitt_widgets/ui/desktop.dart';
import 'package:sagitt_widgets/ui/settings_panel.dart';

import 'helpers.dart';

const _grid = GridSpec(cell: Size(100, 100), cols: 14, rows: 8);
const _length = NumberSetting('len', 'Length', min: 5, max: 60, fallback: 20, unit: ' min');
const _lines = TextsSetting('lines', 'Your lines', fallback: ['built in']);

WidgetModule _fake(String id, {int cols = 2, int rows = 2, List<ModuleSetting> settings = const []}) =>
    WidgetModule(
      id: id,
      name: 'Module $id',
      neutralName: 'Plain $id',
      about: 'About $id.',
      icon: Icons.circle,
      cols: cols,
      rows: rows,
      settings: settings,
      build: (c) => Text('body $id'),
    );

void main() {
  late WidgetsHost host;
  late LayoutController layout;
  late List<List<Rect>?> regions;
  late bool autostart;
  late SavedHotKey? asked;

  setUp(() async {
    await useTempDatabase();
    host = await openHost();
    layout = LayoutController(host.store, _grid, [
      _fake('a', settings: const [_length, _lines]),
      _fake('b'),
      _fake('huge', cols: 14, rows: 8),
    ]);
    regions = [];
    autostart = false;
    asked = null;
  });

  Future<void> show(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          type: MaterialType.transparency,
          child: Desktop(
            host: host,
            layout: layout,
            motion: ValueNotifier(false),
            onRegion: regions.add,
            system: (
              startsWithWindows: () async => autostart,
              setStartWithWindows: (on) async => autostart = on,
              setHideKey: (k) async {
                asked = k;
                return k.modifiers.contains('alt'); // others are "taken"
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, String page) async {
    host.panel.value = page;
    await tester.pumpAndSettle();
  }

  Finder row(String id) => find.byKey(ValueKey('module:$id'));
  Finder toggle(String id) => find.descendant(of: row(id), matching: find.byType(Switch));

  group('window region', () {
    testWidgets('nothing added and no panel covers nothing', (tester) async {
      await show(tester);
      expect(regions.last, isEmpty);
    });

    testWidgets('the panel adds its own rectangle and takes it away', (tester) async {
      layout.add(layout.modules[0]);
      await show(tester);
      expect(regions.last, hasLength(1));
      await open(tester, panelWidgets);
      expect(regions.last, hasLength(2));
      expect(regions.last!.last, tester.getRect(find.byType(SettingsPanel)));
      host.panel.value = null;
      await tester.pumpAndSettle();
      expect(regions.last, hasLength(1));
      expect(find.byType(SettingsPanel), findsNothing);
    });

    testWidgets('dragging the panel moves its rectangle and keeps it on screen', (tester) async {
      await show(tester);
      await open(tester, panelWidgets);
      final before = regions.last!.single;
      await tester.drag(find.text('SagittWidgets'), const Offset(60, 40));
      await tester.pumpAndSettle();
      expect(regions.last!.single, before.shift(const Offset(60, 40)));
      await tester.drag(find.text('SagittWidgets'), const Offset(3000, 3000));
      await tester.pumpAndSettle();
      final r = regions.last!.single;
      expect(r.right <= 1400 && r.bottom <= 800, isTrue, reason: '$r');
    });

    testWidgets('a call shows only the calling widget', (tester) async {
      layout
        ..add(layout.modules[0])
        ..add(layout.modules[1]);
      await show(tester);
      host.summoned.value = 'b';
      await tester.pump();
      expect(regions.last, [layout.placements.last.rectIn(_grid)]);
      host.summoned.value = null;
      await tester.pump();
      expect(regions.last, hasLength(2));
    });

    testWidgets('hidden widgets stay hidden behind an open panel', (tester) async {
      layout.add(layout.modules[0]);
      await show(tester);
      host.hidden.value = true;
      await open(tester, panelWidgets);
      expect(regions.last, hasLength(1));
      expect(find.text('body a'), findsNothing);
      expect(find.byType(SettingsPanel), findsOneWidget);
    });
  });

  group('panel', () {
    testWidgets('escape and the X close it', (tester) async {
      await show(tester);
      await open(tester, panelWidgets);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      expect(host.panel.value, isNull);
      await open(tester, panelWidgets);
      await tester.tap(find.bySemanticsLabel('Close'));
      expect(host.panel.value, isNull);
    });

    testWidgets('escape closes it from inside a text field too', (tester) async {
      await show(tester);
      await open(tester, 'a');
      await tester.tap(find.byType(TextField));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      expect(host.panel.value, isNull);
    });

    testWidgets('a switch adds and removes the widget', (tester) async {
      await show(tester);
      await open(tester, panelWidgets);
      await tester.tap(toggle('a'));
      await tester.pumpAndSettle();
      expect(find.text('body a'), findsOneWidget);
      await tester.tap(toggle('a'));
      await tester.pumpAndSettle();
      expect(find.text('body a'), findsNothing);
    });

    testWidgets('switches have names for screen readers', (tester) async {
      await show(tester);
      await open(tester, panelWidgets);
      expect(find.bySemanticsLabel('Show Module a'), findsOneWidget);
      await open(tester, panelGeneral);
      expect(find.bySemanticsLabel('Neutral mode'), findsWidgets);
    });

    testWidgets('says when there is no room and changes nothing', (tester) async {
      layout.add(layout.modules[1]);
      await show(tester);
      await open(tester, panelWidgets);
      expect(find.text('No room on the desktop'), findsNothing);
      await tester.tap(toggle('huge'));
      await tester.pumpAndSettle();
      expect(find.text('No room on the desktop'), findsOneWidget);
      expect(tester.widget<Switch>(toggle('huge')).value, isFalse);
      expect(layout.placements, hasLength(1));
    });

    testWidgets('a slider saves the number', (tester) async {
      await show(tester);
      await open(tester, 'a');
      expect(find.text('20 min'), findsOneWidget);
      await tester.drag(find.byType(Slider), const Offset(1000, 0));
      await tester.pumpAndSettle();
      expect(find.text('60 min'), findsOneWidget);
      expect(host.store.module('a').number(_length), 60);
    });

    testWidgets('own lines are saved, empty means the built-in ones', (tester) async {
      await show(tester);
      await open(tester, 'a');
      final field = find.byType(TextField);
      await tester.enterText(field, 'one\n\n  two  ');
      expect(host.store.module('a').texts(_lines), ['one', 'two']);
      await tester.enterText(field, '   ');
      expect(host.store.module('a').texts(_lines), ['built in']);
      await tester.enterText(field, 'mine');
      await tester.pump();
      await tester.tap(find.text('Restore'));
      await tester.pump();
      expect(tester.widget<TextField>(field).controller!.text, 'built in');
      expect(host.store.module('a')['lines'], isNull);
    });

    testWidgets('neutral mode shows plain names and no texts', (tester) async {
      await host.store.setNeutral(true);
      await show(tester);
      await open(tester, 'a');
      expect(find.text('Plain a'), findsWidgets);
      expect(find.textContaining('Module'), findsNothing);
      expect(find.text('About a.'), findsNothing);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('STOP in the panel works without any widget', (tester) async {
      await show(tester);
      await open(tester, panelWidgets);
      await tester.tap(find.text('STOP'));
      await tester.pump();
      expect(host.store.quietAfterStop(DateTime.now()), isTrue);
      expect(find.text('STOPPED'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('general settings are applied at once', (tester) async {
      await show(tester);
      await open(tester, panelGeneral);
      Future<void> flip(String label) async {
        await tester.tap(
          find.descendant(of: find.byKey(ValueKey(label)), matching: find.byType(Switch)),
        );
        await tester.pumpAndSettle();
      }

      await flip('Start with Windows');
      expect(autostart, isTrue);
      await flip('Animations');
      expect(host.store.motion, isFalse);
      await flip('Neutral mode');
      expect(host.store.neutral, isTrue);
      await tester.tap(find.text('Kitty'));
      await tester.pumpAndSettle();
      expect(host.store.source, 'kitty');
    });

    testWidgets('tidy up packs the widgets again', (tester) async {
      layout
        ..add(layout.modules[0])
        ..place(layout.placements.single.moved(0, 5));
      await show(tester);
      await open(tester, panelGeneral);
      await tester.tap(find.text('Tidy up the layout'));
      await tester.pumpAndSettle();
      expect((layout.placements.single.col, layout.placements.single.row), (12, 0));
    });

    testWidgets('records a new hide shortcut and says when it is taken', (tester) async {
      await show(tester);
      await open(tester, panelGeneral);
      await tester.tap(find.text('Ctrl+Alt+H'));
      await tester.pump();
      expect(find.text('Press the new shortcut'), findsOneWidget);
      // Escape only cancels the recording.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(host.panel.value, panelGeneral);
      expect(find.text('Ctrl+Alt+H'), findsOneWidget);

      await tester.tap(find.text('Ctrl+Alt+H'));
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(asked?.modifiers, ['control']);
      expect(find.text('Another app uses Ctrl+J'), findsOneWidget);
    });
  });
}
