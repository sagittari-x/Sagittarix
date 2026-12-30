// The modules that work without any other app.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_widgets/modules/denial.dart';
import 'package:sagitt_widgets/modules/edge.dart';
import 'package:sagitt_widgets/modules/mantra.dart';
import 'package:sagitt_widgets/modules/module.dart';
import 'package:sagitt_widgets/modules/permission.dart';
import 'package:sagitt_widgets/modules/spiral.dart';
import 'package:sagittarix_core/trance.dart' show SpiralPainter;

import 'helpers.dart';

void main() {
  late TestClock clock;
  late WidgetsHost host;

  setUp(() async {
    await useTempDatabase();
    clock = TestClock(DateTime(2027, 1, 10, 20));
    host = await openHost(clock: clock.call);
  });

  ModuleData data(WidgetModule m) => host.store.module(m.id);

  testWidgets('everything fits while running, on wide and narrow grids', (tester) async {
    await data(spiralModule).put({'warned': true});
    Future<void> put(WidgetModule m, Map<String, Object?> v) => data(m).put(v);
    final states = <(WidgetModule, String?, Future<void> Function())>[
      (edgeModule, 'Start', () async {}),
      for (final a in ['yes', 'edge', 'ruin'])
        (permissionModule, null, () => put(permissionModule, {'answer': a, 'line': 1, 'until': null})),
      (
        permissionModule,
        null,
        () => put(permissionModule, {
          'answer': 'no',
          'until': clock.now.add(const Duration(hours: 1)).toUtc().toIso8601String(),
        }),
      ),
      (denialModule, 'I came', () => put(denialModule, {'since': '2026-01-01', 'record': 1234})),
      (mantraModule, null, () => put(mantraModule, {'count': 99, 'repeats': 100})),
      (mantraModule, null, () => put(mantraModule, {'count': 5, 'repeats': 5})),
      (spiralModule, 'Start', () async {}),
      (spiralModule, 'Start', () => put(spiralModule, {'warned': null})),
    ];
    for (final cell in const [Size(110, 80), Size(75, 75)]) {
      for (final (m, tap, prepare) in states) {
        await prepare();
        await showModule(tester, m, host, cell: cell);
        if (tap != null) await tester.tap(find.text(tap));
        await tester.pump();
        expect(tester.takeException(), isNull, reason: '${m.id} $cell');
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  group('Edge', () {
    final go = find.byKey(const ValueKey('go'));
    final off = find.byKey(const ValueKey('off'));
    final edgeButton = find.text("I'm on the edge");

    /// Seconds until [current] is gone.
    Future<int> lasts(WidgetTester tester, Finder current) async {
      var n = 0;
      while (current.evaluate().isNotEmpty) {
        await seconds(tester, 1);
        if (++n > 300) fail('phase never ends');
      }
      return n;
    }

    testWidgets('go and hands off take turns within the chosen limits', (tester) async {
      await data(edgeModule).put({'minutes': 60, 'go': 60, 'off': 20});
      await showModule(tester, edgeModule, host);
      await tester.tap(find.text('Start'));
      await tester.pump();
      final goes = <int>[], offs = <int>[];
      for (var i = 0; i < 15; i++) {
        goes.add(await lasts(tester, go));
        offs.add(await lasts(tester, off));
      }
      expect(goes.every((s) => s >= 20 && s <= 60), isTrue, reason: '$goes');
      expect(offs.every((s) => s >= 20 && s <= 40), isTrue, reason: '$offs');
      expect({...goes}.length > 1 && {...offs}.length > 1, isTrue);
    });

    testWidgets('an edge counts and forces a break; the goal ends it', (tester) async {
      await data(edgeModule).put({'goal': 2});
      await showModule(tester, edgeModule, host);
      await tester.tap(find.text('Start'));
      await tester.pump();
      await tester.tap(edgeButton);
      await tester.pump();
      expect(off, findsOneWidget);
      expect(find.textContaining('1/2'), findsOneWidget);
      expect(edgeButton, findsNothing, reason: 'no edges with hands off');
      await lasts(tester, off);
      await tester.tap(edgeButton);
      await tester.pump();
      expect(go, findsNothing);
      expect(off, findsNothing);
      expect(find.text('Start'), findsOneWidget);
      expect(find.textContaining('2 edges. No orgasm'), findsOneWidget);
    });

    testWidgets('ends when the time is up', (tester) async {
      await data(edgeModule).put({'minutes': 5});
      await showModule(tester, edgeModule, host);
      await tester.tap(find.text('Start'));
      await seconds(tester, 299);
      expect(find.text('Start'), findsNothing);
      await seconds(tester, 2);
      expect(find.text('Start'), findsOneWidget);
    });

    testWidgets('waits while hidden and ends on STOP without a verdict', (tester) async {
      await data(edgeModule).put({'minutes': 5});
      await showModule(tester, edgeModule, host);
      await tester.tap(find.text('Start'));
      await tester.pump();
      host.hidden.value = true;
      await seconds(tester, 400);
      host.hidden.value = false;
      await seconds(tester, 1);
      expect(find.text('Start'), findsNothing, reason: 'still running');
      await host.stop();
      await tester.pump();
      expect(find.text('Start'), findsOneWidget);
      expect(find.textContaining('No orgasm'), findsNothing);
    });

    testWidgets('neutral mode shows only go and pause', (tester) async {
      await host.store.setNeutral(true);
      await showModule(tester, edgeModule, host);
      await tester.tap(find.text('Start'));
      await tester.pump();
      expect(find.text('Go'), findsOneWidget);
      expect(find.text('INTERVALS'), findsOneWidget);
      expect(find.textContaining('dge'), findsNothing);
      await host.stop();
    });
  });

  group('Permission', () {
    const ask = 'May I cum?';

    testWidgets('0% never says yes and 100% always does', (tester) async {
      await showModule(tester, permissionModule, host);
      for (final chance in [0, 100]) {
        final seen = <Object?>{};
        for (var i = 0; i < 60; i++) {
          await data(permissionModule).put({'chance': chance, 'answer': null});
          await tester.pump();
          await tester.tap(find.text(ask));
          await tester.pump();
          seen.add(data(permissionModule)['answer']);
        }
        expect(seen, chance == 0 ? {'no', 'edge', 'ruin'} : {'yes'});
      }
    });

    testWidgets('a no locks the question, also after a restart', (tester) async {
      await data(permissionModule).put({'chance': 0, 'lock': 4});
      await showModule(tester, permissionModule, host);
      while (data(permissionModule)['answer'] != 'no') {
        await data(permissionModule).put({'answer': null});
        await tester.pump();
        await tester.tap(find.text(ask));
        await tester.pump();
      }
      expect(find.text(ask), findsNothing);
      expect(find.text('Ask again at 00:00'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      host = await openHost(clock: clock.call);
      await showModule(tester, permissionModule, host);
      expect(find.text(ask), findsNothing);

      clock.now = clock.now.add(const Duration(hours: 4, seconds: 1));
      await tester.pump(const Duration(seconds: 30));
      expect(find.text(ask), findsOneWidget);
    });

    testWidgets('a yes is cleared with Done', (tester) async {
      await data(permissionModule).put({'chance': 100});
      await showModule(tester, permissionModule, host);
      await tester.tap(find.text(ask));
      await tester.pump();
      expect(find.text(ask), findsNothing);
      await tester.tap(find.text('Done'));
      await tester.pump();
      expect(find.text(ask), findsOneWidget);
    });
  });

  group('Denial', () {
    testWidgets('counts calendar days and keeps the record', (tester) async {
      await showModule(tester, denialModule, host);
      expect(find.text('I came'), findsNothing);
      await tester.tap(find.text('Start'));
      await tester.pump();
      expect(find.text('0'), findsOneWidget);

      // 20:00 to 00:01 is already the next day.
      clock.now = DateTime(2027, 1, 11, 0, 1);
      await tester.pump(const Duration(minutes: 1));
      expect(find.text('1'), findsOneWidget);

      clock.now = DateTime(2027, 1, 19, 9);
      await tester.pump(const Duration(minutes: 1));
      expect(find.text('9'), findsOneWidget);

      await tester.tap(find.text('I came'));
      await tester.pump();
      await tester.tap(find.text('Keep it'));
      await tester.pump();
      expect(find.text('9'), findsOneWidget);

      await tester.tap(find.text('I came'));
      await tester.pump();
      await tester.tap(find.text('Yes, reset'));
      await tester.pump();
      expect(find.text('0'), findsOneWidget);
      expect(find.textContaining('Record 9'), findsOneWidget);
    });

    testWidgets('a summer time change does not lose a day', (tester) async {
      clock.now = DateTime(2027, 3, 27, 12);
      await showModule(tester, denialModule, host);
      await tester.tap(find.text('Start'));
      clock.now = DateTime(2027, 3, 29, 12);
      await tester.pump(const Duration(minutes: 1));
      expect(find.text('2'), findsOneWidget);
    });
  });

  group('Mantra', () {
    final hold = find.byKey(const ValueKey('hold'));

    Future<void> press(WidgetTester tester, Duration d) async {
      final g = await tester.startGesture(tester.getCenter(hold));
      for (var ms = 0; ms < d.inMilliseconds; ms += 100) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await g.up();
      await tester.pump();
    }

    setUp(() => data(mantraModule).put({'repeats': 5, 'hold': 3, 'lines': ['Mine.']}));

    testWidgets('only a full hold counts, once per press', (tester) async {
      await showModule(tester, mantraModule, host);
      expect(find.text('Mine.'), findsOneWidget);
      await press(tester, const Duration(seconds: 2));
      expect(find.textContaining('0/5'), findsOneWidget);
      await press(tester, const Duration(seconds: 9));
      expect(find.textContaining('1/5'), findsOneWidget);
    });

    testWidgets('STOP ends the hold but keeps the count', (tester) async {
      await showModule(tester, mantraModule, host);
      await press(tester, const Duration(milliseconds: 3200));
      final g = await tester.startGesture(tester.getCenter(hold));
      await tester.pump(const Duration(seconds: 1));
      await host.stop();
      await tester.pump(const Duration(seconds: 5));
      await g.up();
      await tester.pump();
      expect(find.textContaining('1/5'), findsOneWidget);
    });

    testWidgets('a finished set starts over', (tester) async {
      await data(mantraModule).put({'count': 4});
      await showModule(tester, mantraModule, host);
      await press(tester, const Duration(milliseconds: 3200));
      expect(hold, findsNothing);
      await tester.tap(find.text('Again'));
      await tester.pump();
      expect(find.textContaining('0/5'), findsOneWidget);
    });
  });

  group('Spiral', () {
    final spiral = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is SpiralPainter,
    );
    double turn(WidgetTester tester) =>
        (tester.widget<CustomPaint>(spiral).painter! as SpiralPainter).turn;

    setUp(() => data(spiralModule).put({'minutes': 5, 'lines': ['one', 'two', 'three']}));

    testWidgets('warns once before the first spiral', (tester) async {
      await showModule(tester, spiralModule, host);
      await tester.tap(find.text('Start'));
      await tester.pump();
      expect(spiral, findsNothing);
      expect(find.textContaining('epilepsy'), findsOneWidget);
      await tester.tap(find.text('I understand'));
      await tester.pump();
      expect(spiral, findsOneWidget);
      await host.stop();
      await tester.pump();
      expect(spiral, findsNothing);
      await tester.tap(find.text('Start'));
      await tester.pump();
      expect(spiral, findsOneWidget);
      await host.stop();
    });

    testWidgets('without animations it stands still, the lines still change', (tester) async {
      await data(spiralModule).put({'warned': true});
      await showModule(tester, spiralModule, host);
      await tester.tap(find.text('Start'));
      await tester.pump();
      final at = turn(tester);
      final seen = <String>{};
      for (var i = 0; i < 40; i++) {
        await seconds(tester, 1);
        for (final l in ['one', 'two', 'three']) {
          if (find.text(l).evaluate().isNotEmpty) seen.add(l);
        }
      }
      expect(turn(tester), at);
      expect(seen, hasLength(3));
      await seconds(tester, 270);
      expect(spiral, findsNothing, reason: 'five minutes are over');
    });

    testWidgets('turns with animations and waits in neutral mode', (tester) async {
      await data(spiralModule).put({'warned': true});
      await showModule(tester, spiralModule, host, motion: true);
      await tester.tap(find.text('Start'));
      await tester.pump();
      final at = turn(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(turn(tester), isNot(at));
      await host.store.setNeutral(true);
      await tester.pump();
      expect(spiral, findsNothing);
      await seconds(tester, 400);
      await host.store.setNeutral(false);
      await tester.pump();
      expect(spiral, findsOneWidget, reason: 'it only waited');
      await host.stop();
      await tester.pump();
    });
  });
}
