import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sagittarix_core/dom_link.dart';
import 'package:sagittarix_core/lan_sync.dart';

SubStatus _status(DateTime now) => SubStatus(
  name: 'Mia',
  app: SubApp.kitty,
  device: 'Phone',
  level: 4,
  xp: 1200,
  xpForNext: 1500,
  coins: 80,
  streak: 6,
  doneToday: 2,
  dailyGoal: 3,
  activity: 'Training · Edging',
  counters: const {'slipped': 1, 'needy': 4},
  task: ActiveTask(
    const SubTask(
      id: 't1',
      title: 'Edge three times and stop',
      description: 'No orgasm. Hands off after the third.',
      category: 'Tease & Edge',
      intensity: 4,
      minutes: 30,
      xp: 40,
    ),
    now.subtract(const Duration(minutes: 5)),
    penalty: '+60 min denial',
  ),
  session: LockSession(
    startedAt: now.subtract(const Duration(days: 2)),
    plannedEnd: now.add(const Duration(days: 1)),
    hiddenFromSub: true,
    events: [LockEvent(now, 120, 'Skipped a task')],
  ),
  toy: const ToyState(
    connected: true,
    name: 'Lush 3',
    backend: 'Lovense',
    limit: .7,
    level: .2,
  ),
  recent: [HistoryEntry(now, HistoryKind.done, 'Edge three times')],
  week: const SubWeek(done: 9, skipped: 1, lockedMinutes: 600),
  at: now,
);

void main() {
  test('status survives a JSON round trip', () {
    final now = DateTime(2026, 11, 19, 20, 15);
    final back = SubStatus.fromJson(_status(now).toJson());
    expect(back.app, SubApp.kitty);
    expect(back.counters, {'slipped': 1, 'needy': 4});
    expect(back.task!.task.title, 'Edge three times and stop');
    expect(back.task!.penalty, '+60 min denial');
    expect(back.session!.plannedEnd, now.add(const Duration(days: 1)));
    expect(back.session!.hiddenFromSub, isTrue);
    expect(back.session!.penaltyMinutes, 120);
    expect(back.toy!.limit, .7);
    expect(back.recent.single.kind, HistoryKind.done);
    expect(back.week!.obedience, 90);
    expect(back.week!.lockedMinutes, 600);
  });

  test('a Dom pairs with a Dom code and reads the status, nothing more', () async {
    HttpOverrides.global = null;
    final port = 47950 + DateTime.now().millisecond % 20 * 2;
    final now = DateTime.now();
    var state = <String, dynamic>{'xp': 1200};
    final hub = SyncService(
      rules: const SyncRules(),
      prefsKey: 'sync',
      port: port,
      discoveryPort: port + 1,
      discoveryTag: 'SAGITTTEST',
      appId: 'sagitt-test',
      canHost: false, // a phone: the hub runs only for the Dom
      readState: () => state,
    )
      ..deviceId = 'sub-phone'
      ..deviceName = 'Mia'
      ..apply = (value) async {
        state = value;
        return true;
      }
      ..readSubStatus = () => _status(now).toJson();
    addTearDown(hub.stopHub);
    final address = '127.0.0.1:$port';

    // A plain sync code does not make anyone a Dom.
    final syncCode = hub.startPairing();
    await hub.startHub();
    await expectLater(
      DomLink.pair(
        app: SubApp.kitty,
        address: address,
        code: syncCode,
        deviceId: 'dom-1',
        deviceName: 'Sir',
      ),
      throwsA(isA<DomLinkError>()),
    );
    hub.paired.clear();

    final code = await hub.startDomPairing();
    expect(hub.domAccess, isTrue);
    expect(hub.hubRunning, isTrue, reason: '${hub.hubError}');
    final link = await DomLink.pair(
      app: SubApp.kitty,
      address: address,
      code: code,
      deviceId: 'dom-1',
      deviceName: 'Sir',
    );
    expect(link.name, 'Mia');
    expect(hub.pairedDoms.single.name, 'Sir');
    expect(hub.pairedSyncDevices, isEmpty);

    final status = await DomLink.status(link, 'dom-1');
    expect(status.name, 'Mia');
    expect(status.session!.hiddenFromSub, isTrue);

    // The Dom never gets the full state.
    final asSync = SyncRemoteInfo(
      id: link.hubId,
      name: link.name,
      kind: 'lan',
      address: address,
      secret: link.secret,
    ).remote('dom-1');
    await expectLater(asSync.pull(), throwsA(anything));

    // Dom control off: no status.
    await hub.setDomAccess(false);
    await hub.startHub(); // still up for the test; access is what counts
    await expectLater(
      DomLink.status(link, 'dom-1'),
      throwsA(
        isA<DomLinkError>().having((e) => e.unpaired, 'unpaired', isFalse),
      ),
    );

    // Nobody gets to push a huge body at the hub before being checked.
    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    final big = await client.postUrl(Uri.parse('http://$address/status'));
    big.write('{"device":"x","box":"${'A' * (300 << 10)}"}');
    final refused = await big.close();
    expect(refused.statusCode, 413);
    await refused.drain<void>();

    // Unpaired: the Dom learns they are out.
    await hub.setDomAccess(true);
    hub.removePaired(hub.pairedDoms.single);
    await expectLater(
      DomLink.status(link, 'dom-1'),
      throwsA(
        isA<DomLinkError>().having((e) => e.unpaired, 'unpaired', isTrue),
      ),
    );
  });
}
