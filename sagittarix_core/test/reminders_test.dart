import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagittarix_core/reminders.dart';

Widget _card(
  Reminder reminder, {
  void Function(Reminder)? onOpen,
  VoidCallback? onAnother,
  VoidCallback? onDismiss,
}) => MaterialApp(
  home: Scaffold(
    body: ReminderCard(
      state: PopupState(reminder, window: false),
      seconds: 6,
      onOpen: onOpen ?? (_) {},
      onAnother: onAnother ?? () {},
      onDismiss: onDismiss ?? () {},
    ),
  ),
);

void main() {
  test('each kind has its own icon', () {
    final icons = {
      for (final kind in ReminderKind.values) Reminder(kind, 't', 'b').icon,
    };
    expect(icons, hasLength(ReminderKind.values.length));
  });

  testWidgets('a phrase card offers another phrase and opens', (tester) async {
    Reminder? opened;
    var another = 0;
    const reminder = Reminder(ReminderKind.phrase, 'App', 'Good girl.');
    await tester.pumpWidget(
      _card(reminder, onOpen: (r) => opened = r, onAnother: () => another++),
    );
    expect(find.text('APP'), findsOneWidget);
    expect(find.text('Good girl.'), findsOneWidget);
    await tester.tap(find.text('Another'));
    await tester.tap(find.text('Open'));
    expect(another, 1);
    expect(opened, same(reminder));
    await tester.pumpAndSettle(const Duration(seconds: 7));
  });

  testWidgets('a task card has no shuffle and closes by itself', (
    tester,
  ) async {
    var dismissed = 0;
    await tester.pumpWidget(
      _card(
        const Reminder(ReminderKind.newTask, 'New task', 'Kneel.'),
        onDismiss: () => dismissed++,
      ),
    );
    expect(find.text('Another'), findsNothing);
    await tester.pump(const Duration(seconds: 7));
    expect(dismissed, 1);
  });
}
