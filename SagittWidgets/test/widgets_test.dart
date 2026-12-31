import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_widgets/data/ecosystem.dart';
import 'package:sagitt_widgets/layout_store.dart';
import 'package:sagitt_widgets/modules/all.dart';
import 'package:sagitt_widgets/modules/module.dart';
import 'package:sagitt_widgets/ui/widget_shell.dart';
import 'package:sagittarix_core/dom_link.dart';
import 'package:sagittarix_core/widget_bridge.dart';

import 'helpers.dart';

class CountingEcosystem extends Ecosystem {
  CountingEcosystem(super.store);
  int rerolls = 0;
  int panics = 0;

  @override
  Future<void> reroll() async => rerolls++;

  @override
  Future<void> panic() async => panics++;
}

const _phrase = 'I am a good boy.';

const _withPhrase = EcosystemState(
  app: WidgetSnapshot(
    app: 'puppy',
    phrase: WidgetPhrase(id: 'a', text: _phrase),
    phrases: [WidgetPhrase(id: 'a', text: _phrase)],
  ),
  phraseText: _phrase,
);

WidgetModule mod(String id) => allModules.firstWhere((m) => m.id == id);

void main() {
  late CountingEcosystem eco;
  late WidgetsHost host;

  setUp(() async {
    await useTempDatabase();
    final store = await LayoutStore.open();
    eco = CountingEcosystem(store);
    host = WidgetsHost(store: store, eco: eco);
  });

  testWidgets('neutral phrase hides text', (tester) async {
    eco.value = _withPhrase;
    await host.store.setNeutral(true);
    await showModule(tester, mod('phrase'), host);
    expect(find.text(_phrase), findsNothing);
    expect(find.text('Hidden · hover to reveal'), findsOneWidget);
  });

  testWidgets('the timer keeps a hidden release time to itself', (tester) async {
    final now = DateTime.now();
    Future<void> show({required bool hidden}) async {
      eco.value = EcosystemState(
        app: WidgetSnapshot(
          app: 'puppy',
          status: SubStatus(
            name: '',
            app: SubApp.puppy,
            device: '',
            level: 1,
            xp: 0,
            xpForNext: 500,
            coins: 0,
            streak: 0,
            doneToday: 0,
            dailyGoal: 1,
            activity: '',
            counters: const {},
            session: LockSession(
              startedAt: now.subtract(const Duration(hours: 1)),
              plannedEnd: now.add(const Duration(hours: 3)),
              hiddenFromSub: hidden,
              events: const [],
            ),
          ).toJson(),
        ),
      );
      await showModule(tester, mod('timer'), host);
    }

    double ring() => tester
        .widget<CircularProgressIndicator>(find.byType(CircularProgressIndicator))
        .value!;

    await show(hidden: false);
    expect(find.textContaining(':'), findsOneWidget);
    expect(ring(), closeTo(.75, .01));

    await show(hidden: true);
    expect(find.textContaining(':'), findsNothing);
    expect(find.text('Time hidden'), findsOneWidget);
    expect(ring(), 1);
  });

  testWidgets('stop looks the same in both modes', (tester) async {
    Color stopColor() => tester.widget<Text>(find.text('STOP')).style!.color!;
    await showModule(tester, mod('panic'), host);
    final full = stopColor();
    await host.store.setNeutral(true);
    await tester.pump();
    expect(stopColor(), full);
    expect(full, panicColor);
    expect(panicColor, const Color(0xFFFF6B81));
  });

  testWidgets('stop reaches the app, tells the modules and answers the press', (tester) async {
    var told = 0;
    host.stopped.addListener(() => told++);
    host.summoned.value = 'inspection';
    await showModule(tester, mod('panic'), host);
    await tester.tap(find.text('STOP'));
    await tester.pump();
    expect((eco.panics, told), (1, 1));
    expect(host.summoned.value, isNull);
    expect(host.store.quietAfterStop(DateTime.now()), isTrue);
    expect(find.text('STOPPED'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('STOP'), findsOneWidget);
  });

  testWidgets('every module shows something without data, on wide and narrow grids', (tester) async {
    for (final m in allModules) {
      for (final neutral in [false, true]) {
        for (final cell in const [Size(110, 80), Size(76, 76)]) {
          await host.store.setNeutral(neutral);
          await showModule(tester, m, host, cell: cell);
          expect(tester.takeException(), isNull, reason: '${m.id} $neutral $cell');
          await tester.pumpWidget(const SizedBox());
        }
      }
    }
  });

  testWidgets('reroll button calls ecosystem.reroll', (tester) async {
    eco.value = _withPhrase;
    await showModule(tester, mod('phrase'), host);
    expect(find.text(_phrase), findsOneWidget);
    await tester.tap(find.text('Reroll'));
    expect(eco.rerolls, 1);
  });

  testWidgets('phrase uses the chosen text size', (tester) async {
    eco.value = _withPhrase;
    await host.store.module('phrase').put({'size': 24});
    await showModule(tester, mod('phrase'), host);
    expect(tester.widget<Text>(find.text(_phrase)).style!.fontSize, 24);
  });
}
