import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_widgets/modules/inspection.dart';
import 'package:sagitt_widgets/modules/module.dart';

import 'helpers.dart';

void main() {
  late TestClock clock;
  late WidgetsHost host;
  late bool busy;

  setUp(() async {
    await useTempDatabase();
    busy = false;
    clock = TestClock(DateTime(2027, 1, 10, 12));
    host = await openHost(clock: clock.call, busy: () => busy);
  });

  ModuleData data() => host.store.module('inspection');
  List<DateTime> plan() => [
    for (final t in data()['times'] as List) DateTime.parse('$t').toLocal(),
  ];

  /// Moves the clock to [t] and lets the widget notice.
  Future<void> goTo(WidgetTester tester, DateTime t) async {
    clock.now = t;
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
  }

  Future<void> show(WidgetTester tester) async {
    await showModule(tester, inspectionModule, host);
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('plans the calls inside the hours, apart from each other', (tester) async {
    await data().put({'from': 18, 'to': 19, 'count': 6});
    await show(tester);
    final times = plan();
    expect(times, hasLength(6));
    for (final t in times) {
      expect(t.isBefore(DateTime(2027, 1, 10, 18)), isFalse);
      expect(t.isBefore(DateTime(2027, 1, 10, 19)), isTrue);
    }
    for (var i = 1; i < 6; i++) {
      expect(times[i].difference(times[i - 1]).inSeconds, greaterThan(180));
    }
  });

  testWidgets('hours may run past midnight', (tester) async {
    await data().put({'from': 22, 'to': 2, 'count': 6});
    clock.now = DateTime(2027, 1, 10, 23);
    await show(tester);
    final times = plan();
    expect(times.first.isBefore(DateTime(2027, 1, 10, 22)), isFalse);
    expect(times.last.isBefore(DateTime(2027, 1, 11, 2)), isTrue);
    // At 01:00 it is still last evening's plan.
    clock.now = DateTime(2027, 1, 11, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(plan(), times);
    clock.now = DateTime(2027, 1, 11, 12);
    await tester.pump(const Duration(seconds: 1));
    expect(plan(), isNot(times));
  });

  testWidgets('a restart keeps the plan', (tester) async {
    await show(tester);
    final before = plan();
    await tester.pumpWidget(const SizedBox());
    host = await openHost(clock: clock.call, seed: 99);
    await show(tester);
    expect(plan(), before);
  });

  testWidgets('calls above other windows, discreetly first; Done passes', (tester) async {
    await data().put({'lines': ['Show me everything.']});
    await show(tester);
    await goTo(tester, plan().first);
    expect(host.summoned.value, 'inspection');
    expect(find.text("You're being called"), findsOneWidget);
    expect(find.text('Show me everything.'), findsNothing);
    await tester.tap(find.text('Report'));
    await tester.pump();
    expect(find.text('Show me everything.'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pump();
    expect(host.summoned.value, isNull);
    expect((data().count('passed'), data().count('missed')), (1, 0));
    // The same call does not come back.
    await tester.pump(const Duration(seconds: 1));
    expect(host.summoned.value, isNull);
  });

  testWidgets('no answer in time counts as missed', (tester) async {
    await data().put({'seconds': 20});
    await show(tester);
    final at = plan().first;
    await goTo(tester, at);
    await goTo(tester, at.add(const Duration(seconds: 19)));
    expect(host.summoned.value, 'inspection');
    await goTo(tester, at.add(const Duration(seconds: 21)));
    expect(host.summoned.value, isNull);
    expect((data().count('passed'), data().count('missed')), (0, 1));
  });

  testWidgets('waking up later does not call for an old time', (tester) async {
    await show(tester);
    await goTo(tester, plan().first.add(const Duration(minutes: 3)));
    expect(host.summoned.value, isNull);
    expect(data().count('missed'), 0);
  });

  testWidgets('stays silent when it would be a bad moment', (tester) async {
    final silencers = <String, Future<void> Function()>{
      'busy': () async => busy = true,
      'hidden': () async => host.hidden.value = true,
      'neutral': () => host.store.setNeutral(true),
      'stopped': host.stop,
    };
    var day = 10;
    for (final MapEntry(:key, :value) in silencers.entries) {
      clock.now = DateTime(2027, 1, day++, 12);
      busy = false;
      host.hidden.value = false;
      await host.store.setNeutral(false);
      await show(tester);
      await value();
      for (final t in plan()) {
        await goTo(tester, t);
        expect(host.summoned.value, isNull, reason: key);
      }
      expect(data().count('missed'), 0, reason: key);
    }
    // STOP is for that day only.
    clock.now = DateTime(2027, 1, 20, 12);
    await tester.pump(const Duration(seconds: 1));
    await goTo(tester, plan().first);
    expect(host.summoned.value, 'inspection');
    await host.stop();
    await tester.pump();
  });

  testWidgets('a STOP before midnight still holds after it', (tester) async {
    await data().put({'from': 22, 'to': 4, 'count': 6});
    clock.now = DateTime(2027, 1, 10, 23, 50);
    await show(tester);
    await host.stop();
    for (final t in plan().where((t) => t.day == 11)) {
      await goTo(tester, t);
      expect(host.summoned.value, isNull, reason: '$t');
    }
  });

  testWidgets('a call fits, on wide and narrow grids', (tester) async {
    for (final (i, cell) in const [Size(110, 80), Size(75, 75)].indexed) {
      clock.now = DateTime(2027, 1, 10 + i, 12);
      await showModule(tester, inspectionModule, host, cell: cell);
      await tester.pump(const Duration(seconds: 1));
      await goTo(tester, plan().first);
      await tester.tap(find.text('Report'));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: '$cell');
      await tester.tap(find.text('Done'));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('STOP, hiding or removing it takes a call back for free', (tester) async {
    Future<void> called(DateTime day) async {
      clock.now = day;
      await show(tester);
      await goTo(tester, plan().first);
      expect(host.summoned.value, 'inspection');
    }

    await called(DateTime(2027, 1, 10, 12));
    host.hidden.value = true;
    await tester.pump(const Duration(seconds: 1));
    expect(host.summoned.value, isNull);
    host.hidden.value = false;

    await called(DateTime(2027, 1, 11, 12));
    await host.stop();
    await tester.pump();
    expect(host.summoned.value, isNull);
    expect(find.text('Report'), findsNothing);

    await called(DateTime(2027, 1, 12, 12));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(host.summoned.value, isNull);
    expect((data().count('passed'), data().count('missed')), (0, 0));
  });
}
