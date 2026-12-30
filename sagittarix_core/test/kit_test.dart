import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: child)),
);

void main() {
  tearDown(() {
    sagittarixMotion = true;
    sagittarixAccent = SagittarixColors.defaultAccent;
  });

  test('durations collapse while animations are off', () {
    expect(sagittarixMs(300), const Duration(milliseconds: 300));
    sagittarixMotion = false;
    expect(sagittarixMs(300), Duration.zero);
  });

  test('the glow follows the current accent', () {
    sagittarixAccent = const Color(0xFFFF4FA3);
    expect(sagittarixGlow().single.color.toARGB32() & 0xFFFFFF, 0xFF4FA3);
  });

  testWidgets('pill tabs report the tapped option', (tester) async {
    String? picked;
    await tester.pumpWidget(
      _host(
        PillTabs<String>(
          value: 'a',
          options: const {'a': 'Places', 'b': 'Objects'},
          onChanged: (value) => picked = value,
        ),
      ),
    );
    await tester.tap(find.text('Objects'));
    expect(picked, 'b');
  });

  testWidgets('a page intro and an empty state show their texts', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        Column(
          children: [
            const PageIntro(
              eyebrow: 'EYEBROW',
              title: 'Title',
              description: 'Description',
            ),
            GlassEmptyState(
              title: 'Nothing yet',
              message: 'Add something.',
              actionLabel: 'Add',
              onAction: () {},
            ),
          ],
        ),
      ),
    );
    expect(find.text('EYEBROW'), findsOneWidget);
    expect(find.text('Nothing yet'), findsOneWidget);
    expect(find.text('Add'), findsOneWidget);
  });

  testWidgets('SparkleField paints nothing when disabled or motion off', (
    tester,
  ) async {
    const accent = Color(0xFF8B5CF6);
    await tester.pumpWidget(_host(const SparkleField(accent: accent)));
    expect(tester.binding.hasScheduledFrame, isTrue);

    await tester.pumpWidget(
      _host(const SparkleField(accent: accent, enabled: false)),
    );
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(
      find.descendant(
        of: find.byType(SparkleField),
        matching: find.byType(CustomPaint),
      ),
      findsNothing,
    );

    sagittarixMotion = false;
    await tester.pumpWidget(_host(const SparkleField(accent: accent)));
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
