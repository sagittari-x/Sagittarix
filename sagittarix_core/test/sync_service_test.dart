import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sagittarix_core/lan_sync.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

const _rules = SyncRules(additiveKeys: ['xp']);

SyncService _service(
  String name,
  int port,
  bool hub,
  Map<String, dynamic> Function() read,
  void Function(Map<String, dynamic>) write,
) {
  final service = SyncService(
    rules: _rules,
    prefsKey: 'sync',
    port: port,
    discoveryPort: port + 1,
    discoveryTag: 'SAGITTTEST',
    appId: 'sagitt-test',
    canHost: hub,
    readState: read,
  );
  service
    ..deviceId = name
    ..deviceName = name
    ..apply = (state) async {
      write(state);
      return true;
    };
  return service;
}

void main() {
  late Directory dir;

  // The sync keeps its state in the shared database: never the user's own.
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sagittarix_sync_test');
    debugUseSagittarixDatabaseAt('${dir.path}${Platform.pathSeparator}t.db');
  });

  tearDown(() async {
    debugUseSagittarixDatabaseAt('${dir.path}${Platform.pathSeparator}x.db');
    try {
      await dir.delete(recursive: true);
    } catch (_) {
      // Windows may still hold the WAL files for a moment.
    }
  });

  test('the hub answers only its own neutral discovery tag', () async {
    HttpOverrides.global = null;
    final port = 47800 + DateTime.now().millisecond % 50 * 2;
    final hub = _service('pc', port, true, () => {}, (_) {});
    addTearDown(hub.stopHub);
    await hub.startHub();
    expect(hub.hubRunning, isTrue, reason: '${hub.hubError}');

    Future<String?> ask(String probe) async {
      final socket = await RawDatagramSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      final answer = socket
          .where((event) => event == RawSocketEvent.read)
          .map((_) => utf8.decode(socket.receive()!.data))
          .first
          .timeout(const Duration(seconds: 1), onTimeout: () => '');
      socket.send(utf8.encode(probe), InternetAddress.loopbackIPv4, port + 1);
      final text = await answer;
      socket.close();
      return text.isEmpty ? null : text;
    }

    expect(await ask('GOODBOY?'), isNull);
    expect(await ask('SAGITTTEST?'), startsWith('SAGITTTEST!'));
  });

  test('a phone pairs with a computer and both sync', () async {
    HttpOverrides.global = null;
    final port = 47900 + DateTime.now().millisecond % 50 * 2;
    var hubState = <String, dynamic>{'name': 'hub', 'xp': 10};
    var phoneState = <String, dynamic>{'name': 'hub', 'xp': 10};
    final hub = _service(
      'pc',
      port,
      true,
      () => hubState,
      (state) => hubState = state,
    );
    final phone = _service(
      'phone',
      port,
      false,
      () => phoneState,
      (state) => phoneState = state,
    );
    addTearDown(hub.stopHub);

    await hub.startHub();
    expect(hub.hubRunning, isTrue, reason: '${hub.hubError}');

    await expectLater(
      phone.pair('127.0.0.1:$port', 'WRONG-CODE0'),
      throwsA(isA<StateError>()),
    );

    final code = hub.startPairing();
    final remote = await phone.pair('127.0.0.1:$port', code.toLowerCase());
    expect(remote.name, 'pc');
    expect(hub.paired.single.id, 'phone');
    expect(hub.pairingCode, isNull);

    // The phone earns XP and renames: the hub gets both.
    phoneState = {'name': 'mine', 'xp': 15};
    phone.noteLocalChange(phoneState);
    expect(await phone.syncWith(remote), isNull);
    expect(hubState, {'name': 'mine', 'xp': 15});

    // Both earn more before the next sync: the totals add up.
    hubState = {'name': 'mine', 'xp': 20};
    hub.noteLocalChange(hubState);
    phoneState = {'name': 'mine', 'xp': 18};
    phone.noteLocalChange(phoneState);
    expect(await phone.syncWith(remote), isNull);
    expect(phoneState['xp'], 23);
    expect(hubState['xp'], 23);

    // A save that fails is never reported as synced.
    hub.apply = (state) async => false;
    phoneState = {'name': 'mine', 'xp': 30};
    phone.noteLocalChange(phoneState);
    expect(await phone.syncWith(remote), contains('could not save'));
    expect(hubState['xp'], 23);

    hub.apply = (state) async {
      hubState = state;
      return true;
    };
    phone.apply = (state) async => false;
    hubState = {'name': 'mine', 'xp': 35};
    hub.noteLocalChange(hubState);
    expect(await phone.syncWith(remote), contains('Could not save'));
    expect(remote.lastError, isNotNull);
  });
}
