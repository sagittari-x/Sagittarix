import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagittarix_core/lan_sync.dart';

/// Pairing without the network.
class _Service extends SyncService {
  _Service()
    : super(
        rules: const SyncRules(),
        prefsKey: 'sync',
        port: 47123,
        discoveryPort: 47124,
        discoveryTag: 'SAGITTTEST',
        appId: 'sagitt-test',
        canHost: false,
        readState: () => {},
      );

  @override
  Future<void> setDomAccess(bool value) async => domAccess = value;

  @override
  Future<String> startDomPairing() async {
    domAccess = true;
    return pairingCode = 'ABCD-1234';
  }
}

Future<void> _pairAndCancel(WidgetTester tester, _Service service) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: DomAccessPanel(
            service: service,
            pet: 'puppy',
            onNotify: (_) {},
          ),
        ),
      ),
    ),
  );
  await tester.runAsync(() async {
    await tester.tap(find.text('Give my Dom control'));
    // The panel lists the device's own addresses first.
    await Future<void>.delayed(const Duration(milliseconds: 500));
  });
  await tester.pumpAndSettle();
  expect(find.text('ABCD-1234'), findsOneWidget);
  await tester.tap(find.text('Cancel'));
  await tester.pumpAndSettle();
  // The pairing started in real time, so it also ends there.
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
}

void main() {
  testWidgets('cancelled pairing leaves no access open', (tester) async {
    final service = _Service();
    await _pairAndCancel(tester, service);
    expect(service.domAccess, isFalse);
    expect(service.pairingCode, isNull);
  });

  testWidgets('cancelled pairing keeps access that was already on', (
    tester,
  ) async {
    final service = _Service()..domAccess = true;
    await _pairAndCancel(tester, service);
    expect(service.domAccess, isTrue);
  });
}
