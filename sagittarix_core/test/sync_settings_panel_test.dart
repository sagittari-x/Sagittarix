import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagittarix_core/lan_sync.dart';

SyncService _service({required bool hub}) => SyncService(
  rules: const SyncRules(),
  prefsKey: 'sync',
  port: 47123,
  discoveryPort: 47124,
  discoveryTag: 'SAGITTTEST',
  appId: 'sagitt-test',
  canHost: hub,
  readState: () => {},
)..deviceName = 'Desk';

Widget _host(SyncService service) => MaterialApp(
  home: Scaffold(
    body: SingleChildScrollView(
      child: SyncSettingsPanel(
        service: service,
        appName: 'sagitt.test',
        hasLocalData: () => false,
        onNotify: (_) {},
      ),
    ),
  ),
);

void main() {
  testWidgets('a desktop offers the hub and names the app', (tester) async {
    await tester.pumpWidget(_host(_service(hub: true)));
    expect(find.text('Sync between devices'), findsOneWidget);
    expect(
      find.text('Let other devices sync with this computer'),
      findsOneWidget,
    );
    expect(find.textContaining('sagitt.test is open'), findsOneWidget);
    expect(find.text('Sync with another computer'), findsOneWidget);
  });

  testWidgets('a phone only syncs with a computer', (tester) async {
    await tester.pumpWidget(_host(_service(hub: false)));
    expect(
      find.text('Let other devices sync with this computer'),
      findsNothing,
    );
    expect(find.text('Sync with your computer'), findsOneWidget);
  });

  testWidgets('renaming the device updates the service', (tester) async {
    final service = _service(hub: false);
    await tester.pumpWidget(_host(service));
    await tester.enterText(find.byType(TextField).first, 'Pocket');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    expect(service.deviceName, 'Pocket');
  });
}
