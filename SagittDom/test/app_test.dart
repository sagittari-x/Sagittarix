import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_dom/app/dom_controller.dart';
import 'package:sagitt_dom/main.dart';

Future<DomController> _pumpApp(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = DomController();
  await tester.pumpWidget(SagittDomApp(controller: controller));
  await tester.pump(const Duration(milliseconds: 600));
  return controller;
}

Future<void> _go(WidgetTester tester, DomController dom, Section s) async {
  dom.go(s);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  testWidgets('every section opens on a desktop-sized window', (tester) async {
    final dom = await _pumpApp(tester, const Size(1440, 900));
    expect(find.text('Sagitt.Dom'), findsOneWidget);
    expect(find.text('Pup Rex'), findsWidgets);
    for (final section in Section.values) {
      await _go(tester, dom, section);
      expect(find.text(section.title), findsWidgets, reason: section.name);
      expect(tester.takeException(), isNull, reason: section.name);
    }
  });

  testWidgets('the phone layout has the bottom navigation', (tester) async {
    final dom = await _pumpApp(tester, const Size(400, 860));
    expect(find.text('More'), findsOneWidget);
    await tester.tap(find.text('Orders').last);
    await tester.pump(const Duration(milliseconds: 600));
    expect(dom.section, Section.orders);
  });

  testWidgets('orders, time and the toy change the demo', (tester) async {
    final dom = await _pumpApp(tester, const Size(1440, 900));
    final task = dom.library[2];
    dom.assign(task);
    expect(dom.sub.task?.task.id, task.id);
    expect(dom.sub.task?.byDom, isTrue);

    final end = dom.sub.session!.plannedEnd!;
    dom.changeLockTime(60, 'Begging');
    expect(dom.sub.session!.plannedEnd, end.add(const Duration(hours: 1)));
    expect(dom.sub.session!.events.first.byDom, isTrue);

    dom.setToyLevel(1);
    expect(dom.sub.toy!.level, dom.sub.toy!.limit); // never above their cap

    dom.answerRelease(approve: false);
    expect(dom.sub.session!.releaseRequested, isFalse);
    expect(dom.history.first.text, 'You refused early release');
  });

  test('the queue moves tasks to their new place', () {
    final dom = DomController();
    dom.queue = [dom.library[0], dom.library[1], dom.library[2]];
    dom.moveInQueue(0, 2);
    expect(dom.queue.map((t) => t.id), ['t2', 't3', 't1']);
  });
}
