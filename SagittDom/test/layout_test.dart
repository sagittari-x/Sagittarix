import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_dom/app/dom_controller.dart';
import 'package:sagitt_dom/main.dart';
import 'package:sagitt_dom/screens/session_screen.dart';
import 'package:sagittarix_core/sagittarix_core.dart' show SagittarixColors;

const _phone = Size(411, 914);
const _landscape = Size(914, 411);

Future<DomController> _open(
  WidgetTester tester,
  Size size, {
  double font = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = font;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final dom = DomController();
  await tester.pumpWidget(SagittDomApp(controller: dom));
  await _settle(tester);
  return dom;
}

/// The backdrop never stops moving, so this only waits long enough.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 700));
}

Future<void> _go(WidgetTester tester, DomController dom, Section s) async {
  dom.go(s);
  await _settle(tester);
}

void _keyboard(WidgetTester tester, double height) =>
    tester.view.viewInsets = FakeViewPadding(bottom: height);

void main() {
  for (final (size, font) in [
    (const Size(320, 640), 1.0),
    (const Size(360, 640), 1.3),
    (_phone, 2.0),
    (_landscape, 1.0),
    (const Size(1280, 800), 1.0),
  ]) {
    testWidgets('every section fits $size at font $font', (tester) async {
      final dom = await _open(tester, size, font: font);
      for (final section in Section.values) {
        await _go(tester, dom, section);
        expect(tester.takeException(), isNull, reason: section.name);
      }
    });
  }

  testWidgets('the pairing fields stay visible above the keyboard', (
    tester,
  ) async {
    for (final (size, keyboard) in [
      (const Size(360, 640), 260.0),
      (_landscape, 200.0),
    ]) {
      final dom = await _open(tester, size);
      await _go(tester, dom, Section.connection);
      final byHand = find.text('Enter the address by hand');
      await tester.ensureVisible(byHand);
      await tester.pump();
      await tester.tap(byHand);
      _keyboard(tester, keyboard);
      await _settle(tester);
      final code = find.widgetWithText(TextField, 'Code');
      await tester.ensureVisible(code);
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(tester.getRect(code).bottom, lessThan(size.height - keyboard));
      expect(tester.getRect(code).height, greaterThan(30));
      _keyboard(tester, 0);
      await tester.tap(find.text('Cancel'));
      await _settle(tester);
    }
  });

  testWidgets('a new rule fits in phone landscape', (tester) async {
    final dom = await _open(tester, _landscape);
    await _go(tester, dom, Section.discipline);
    final add = find.byTooltip('New rule');
    await tester.ensureVisible(add);
    await tester.pump();
    await tester.tap(add);
    await _settle(tester);
    expect(find.text('Make it a rule'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('turning the phone keeps what was typed', (tester) async {
    final dom = await _open(tester, const Size(700, 1000));
    await _go(tester, dom, Section.suggestions);
    await tester.enterText(find.byType(TextField).first, 'Wear the plug');
    tester.view.physicalSize = const Size(1000, 700);
    await _settle(tester);
    expect(find.text('Wear the plug'), findsOneWidget);
  });

  testWidgets('a notice does not cover the navigation', (tester) async {
    final dom = await _open(tester, _phone);
    await _go(tester, dom, Section.session);
    final add = find.text('+ 1 h');
    await tester.ensureVisible(add);
    await tester.pump();
    await tester.tap(add);
    await _settle(tester);
    await tester.tap(find.text('Do it'));
    await _settle(tester);
    expect(find.byType(SnackBar), findsOneWidget);
    await tester.tap(find.text('Orders').last);
    await _settle(tester);
    expect(dom.section, Section.orders);
  });

  testWidgets('Stop stays where it is when a pattern starts', (tester) async {
    final dom = await _open(tester, _phone);
    await _go(tester, dom, Section.toy);
    final stop = find.text('Stop');
    await tester.ensureVisible(stop);
    await tester.pump();
    final before = tester.getCenter(stop);
    await tester.tap(find.text('Wave'));
    await tester.pump();
    expect(tester.getCenter(stop), before);
    await tester.tapAt(before);
    await tester.pump();
    expect(dom.activePattern, isNull);
    expect(dom.sub.toy!.level, 0);
  });

  testWidgets('a ritual needs a step to be saved and a yes to be deleted', (
    tester,
  ) async {
    final dom = await _open(tester, const Size(1280, 900));
    await _go(tester, dom, Section.rituals);
    final count = dom.rituals.length;
    final delete = find.byTooltip('Delete').first;
    await tester.ensureVisible(delete);
    await tester.pump();
    await tester.tap(delete);
    await _settle(tester);
    expect(dom.rituals, hasLength(count));
    await tester.tap(find.text('Keep it'));
    await _settle(tester);
    await tester.ensureVisible(find.text('New'));
    await tester.pump();
    await tester.tap(find.text('New'));
    await _settle(tester);
    final save = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Save'),
    );
    expect(save.onPressed, isNull);
  });

  testWidgets('letting them out ends the demo session', (tester) async {
    final dom = await _open(tester, _phone);
    expect(dom.sub.session!.releaseRequested, isTrue);
    dom.answerRelease(approve: true);
    expect(dom.sub.session, isNull);
  });

  test('a new release time is exact to the minute', () {
    final now = DateTime(2026, 6, 1, 12);
    final end = DateTime(2026, 6, 1, 20, 48, 31);
    expect(minutesToRelease(end, DateTime(2026, 6, 2, 20, 48), now), 24 * 60);
    expect(minutesToRelease(end, DateTime(2026, 6, 1, 9), now), isNull);
  });

  testWidgets('ritual cards are all as wide as the panel', (tester) async {
    final dom = await _open(tester, const Size(1000, 1400));
    await _go(tester, dom, Section.rituals);
    final widths = {
      for (final ritual in dom.rituals)
        tester
            .getSize(
              find
                  .ancestor(
                    of: find.text(ritual.name, skipOffstage: false),
                    matching: find.byType(Container, skipOffstage: false),
                  )
                  .first,
            )
            .width,
    };
    expect(dom.rituals.length, greaterThan(1));
    expect(widths, hasLength(1));
  });

  testWidgets('the calendar and the clock use the dialog colour', (
    tester,
  ) async {
    final dom = await _open(tester, const Size(427, 924));
    await _go(tester, dom, Section.session);
    final theme = Theme.of(tester.element(find.byType(SessionScreen)));
    expect(theme.datePickerTheme.backgroundColor, SagittarixColors.dialog);
    expect(theme.timePickerTheme.backgroundColor, SagittarixColors.dialog);
  });
}
