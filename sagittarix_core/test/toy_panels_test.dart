import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagittarix_core/toys.dart';

class _FakeStore implements ToyPanelStore {
  _FakeStore({List<CustomToyPattern>? patterns}) : patterns = patterns ?? [];

  bool autoConnect = false;
  final prefs = <String, LovenseToyPrefs>{};

  @override
  List<CustomToyPattern> patterns;

  @override
  ToySettings get settings => ToySettings(
    devicesEnabled: true,
    deviceBackend: 'intiface',
    deviceMaxPower: 80,
    lovenseAddress: '',
    lovenseAutoConnect: autoConnect,
    toyPrefs: prefs,
  );

  @override
  void saveToyPrefs(String key, LovenseToyPrefs value) => prefs[key] = value;

  @override
  void saveAutoConnect(bool value) => autoConnect = value;

  @override
  void savePatterns(List<CustomToyPattern> value) => patterns = value;
}

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  testWidgets('patterns are listed and deleted through the store', (
    tester,
  ) async {
    final store = _FakeStore(
      patterns: [
        const CustomToyPattern(
          id: 'p',
          name: 'Pulse',
          stepMs: 400,
          levels: [0, 100],
        ),
      ],
    );
    await tester.pumpWidget(_host(ToyPatternsPanel(store: store)));
    expect(find.textContaining('Pulse · 2 steps · 400 ms'), findsOneWidget);

    await tester.tap(find.byTooltip('Delete'));
    expect(store.patterns, isEmpty);
  });

  testWidgets('a new pattern is drawn and saved', (tester) async {
    final store = _FakeStore();
    await tester.pumpWidget(_host(ToyPatternsPanel(store: store)));
    await tester.tap(find.text('New pattern'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Tease');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final saved = store.patterns.single;
    expect(saved.name, 'Tease');
    expect(saved.levels, hasLength(12));
    expect(saved.id, isNotEmpty);
  });

  testWidgets('the Lovense panel saves the auto-connect choice', (
    tester,
  ) async {
    final store = _FakeStore();
    final hub = LovenseHub(
      ToyHost(clientName: 'sagitt.test', settings: () => store.settings),
    );
    await tester.pumpWidget(_host(LovenseToysPanel(hub: hub, store: store)));
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(store.autoConnect, isTrue);
  });
}
