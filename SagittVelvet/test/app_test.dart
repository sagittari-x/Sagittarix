import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_velvet/app/scope.dart';
import 'package:sagitt_velvet/data/demo_repository.dart';
import 'package:sagitt_velvet/main.dart';
import 'package:sagitt_velvet/models/models.dart';
import 'package:sagitt_velvet/screens/app_shell.dart';

const _settled = Duration(seconds: 2);

Future<DemoRepository> _start(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = DemoRepository(
    simulate: false,
    settings: const VelvetSettings(animations: false),
  );
  await tester.pumpWidget(SagittVelvetApp(repository: repo));
  await tester.pump();
  await tester.tap(find.text('Enter the demo'));
  await tester.pump();
  await tester.pump(_settled);
  return repo;
}

ShellController _shell(WidgetTester tester) =>
    tester.element(find.byType(AppShell)).readShell;

Future<void> _visitAllSections(WidgetTester tester) async {
  final shell = _shell(tester);
  for (final section in Section.values) {
    shell.go(section);
    await tester.pump();
    await tester.pump(_settled);
    expect(tester.takeException(), isNull, reason: section.label);
  }
}

void main() {
  testWidgets('every section lays out on a desktop browser', (tester) async {
    await _start(tester, const Size(1440, 900));
    expect(find.text('Sagitt.Velvet', findRichText: true), findsOneWidget);
    await _visitAllSections(tester);
  });

  testWidgets('every section lays out on a phone', (tester) async {
    await _start(tester, const Size(390, 844));
    await _visitAllSections(tester);
  });

  testWidgets('searching updates the grid without a reload', (tester) async {
    await _start(tester, const Size(1440, 1400));
    expect(find.text('Scarlett, 29'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Marcel');
    await tester.pump();
    await tester.pump(_settled);
    expect(find.text('Marcel, 36'), findsOneWidget);
    expect(find.text('Scarlett, 29'), findsNothing);
  });

  testWidgets('a chat opens, sends and returns on a phone', (tester) async {
    final repo = await _start(tester, const Size(390, 844));
    await _shell(tester).openChat('p0');
    await tester.pump();
    await tester.pump(_settled);
    expect(find.text('Write a message'), findsOneWidget);
    expect(repo.unreadMessages, 0);

    await tester.enterText(find.byType(TextField), 'See you there');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    await tester.pump(_settled);
    expect(find.text('See you there'), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pump();
    await tester.pump(_settled);
    expect(find.text('Write a message'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a profile opens with its private gallery locked', (
    tester,
  ) async {
    await _start(tester, const Size(1440, 1000));
    await tester.tap(find.text('Scarlett, 29'));
    await tester.pump();
    await tester.pump(_settled);
    expect(find.text('Send a message'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Request access'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Request access'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });
}
