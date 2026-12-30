import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sagittarix_core/lan_sync.dart';

final _rules = SyncRules(
  localOnlyKeys: const {'device_url'},
  listIds: {'tasks': (e) => '${e['id']}'},
  listTimeFields: const {'history': 'at'},
  setKeys: const {'unlocked'},
  groups: const [
    ['assigned', 'started_at'],
  ],
  counterDayKey: 'day',
  dailyCounters: const ['slipped'],
  additiveKeys: const ['xp'],
);

Map<String, dynamic> _merge(
  Map<String, dynamic>? base,
  Map<String, dynamic> local,
  Map<String, dynamic> remote, {
  bool localNewer = true,
}) => syncMerge(_rules, base, local, remote, localNewer: localNewer);

void main() {
  group('merge', () {
    test('device-only settings never travel', () {
      final out = _merge(null, {'device_url': 'a'}, {'device_url': 'b'});
      expect(out.containsKey('device_url'), isFalse);
    });

    test('the side that changed since the base wins', () {
      final base = {'name': 'old'};
      expect(_merge(base, {'name': 'old'}, {'name': 'new'})['name'], 'new');
      expect(_merge(base, {'name': 'mine'}, {'name': 'old'})['name'], 'mine');
      expect(
        _merge(base, {'name': 'a'}, {'name': 'b'}, localNewer: false)['name'],
        'b',
      );
    });

    test('a record deleted on one side stays deleted', () {
      final base = {
        'tasks': [
          {'id': '1'},
          {'id': '2'},
        ],
      };
      final out = _merge(
        base,
        {
          'tasks': [
            {'id': '1'},
          ],
        },
        {
          'tasks': [
            {'id': '1'},
            {'id': '2'},
            {'id': '3'},
          ],
        },
      );
      expect([for (final t in out['tasks'] as List) t['id']], ['1', '3']);
    });

    test('sets only grow and grouped fields move together', () {
      final out = _merge(
        {'assigned': 'x', 'started_at': '1'},
        {
          'unlocked': ['a'],
          'assigned': 'x',
          'started_at': '1',
        },
        {
          'unlocked': ['b'],
          'assigned': 'y',
          'started_at': '2',
        },
      );
      expect(out['unlocked'], unorderedEquals(['a', 'b']));
      expect([out['assigned'], out['started_at']], ['y', '2']);
    });

    test('same-day counters and totals add both sides\' changes', () {
      final out = _merge(
        {'day': 'd1', 'slipped': 1, 'xp': 100},
        {'day': 'd1', 'slipped': 3, 'xp': 150},
        {'day': 'd1', 'slipped': 2, 'xp': 120},
      );
      expect(out['slipped'], 4);
      expect(out['xp'], 170);
    });

    test('a newer counter day replaces the older one', () {
      final out = _merge(
        {'day': 'd1', 'slipped': 1},
        {'day': 'd2', 'slipped': 1},
        {'day': 'd1', 'slipped': 5},
      );
      expect([out['day'], out['slipped']], ['d2', 1]);
    });
  });

  group('crypto and pairing', () {
    test('a sealed payload opens with the same key only', () async {
      final key = randomSyncBytes(32);
      final sealed = await syncSeal(key, {'hello': 'world'});
      expect(await syncOpen(key, sealed), {'hello': 'world'});
      await expectLater(
        syncOpen(randomSyncBytes(32), sealed),
        throwsA(anything),
      );
    });

    test('pairing codes survive spaces, dashes and case', () async {
      final code = newPairingCode();
      expect(code, matches(RegExp(r'^[A-Z2-9]{5}-[A-Z2-9]{5}$')));
      final salt = randomSyncBytes(16);
      expect(
        await pairingKey(code.toLowerCase().replaceAll('-', ' '), salt),
        await pairingKey(code, salt),
      );
    });

    test('only recent timestamps are fresh', () {
      expect(isFreshSyncTimestamp(DateTime.now().toIso8601String()), isTrue);
      expect(
        isFreshSyncTimestamp(
          DateTime.now().subtract(const Duration(hours: 1)).toIso8601String(),
        ),
        isFalse,
      );
      expect(isFreshSyncTimestamp('nonsense'), isFalse);
    });
  });

  test('stored remotes and devices survive saving and loading', () {
    final info = SyncRemoteInfo(
      id: 'r',
      name: 'PC',
      kind: 'lan',
      address: '10.0.0.2:47123',
      secret: base64Encode(randomSyncBytes(32)),
      base: {'xp': 1},
      lastSyncAt: DateTime(2026, 11, 19),
    );
    final again = SyncRemoteInfo.fromJson(
      jsonDecode(jsonEncode(info.toJson())) as Map<String, dynamic>,
    );
    expect(
      [again.name, again.address, again.base],
      [
        'PC',
        info.address,
        {'xp': 1},
      ],
    );
    expect(again.lastSyncAt, DateTime(2026, 11, 19));

    final device = PairedDevice.fromJson(
      jsonDecode(jsonEncode(PairedDevice('d', 'Phone', 'k').toJson()))
          as Map<String, dynamic>,
    );
    expect([device.id, device.name, device.secret], ['d', 'Phone', 'k']);
  });

  test('the LAN remote pulls, pushes and reports conflicts', () async {
    HttpOverrides.global = null;
    final key = randomSyncBytes(32);
    var version = 1;
    var state = <String, dynamic>{'xp': 5};
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      final body = jsonDecode(await utf8.decoder.bind(request).join()) as Map;
      final payload = await syncOpen(key, body['box'] as String) as Map;
      Object? reply;
      if (request.uri.path == '/pull') {
        reply = {
          'state': state,
          'version': version,
          'modified_at': DateTime(2026).toIso8601String(),
          'name': 'Hub',
        };
      } else if (payload['if_version'] != version) {
        request.response.statusCode = HttpStatus.conflict;
        request.response.write('{}');
        await request.response.close();
        return;
      } else {
        state = Map<String, dynamic>.from(payload['state'] as Map);
        reply = {'version': ++version};
      }
      request.response.write(jsonEncode({'box': await syncSeal(key, reply)}));
      await request.response.close();
    });

    final remote = SyncRemoteInfo(
      id: 'r',
      name: 'Hub',
      kind: 'lan',
      address: '127.0.0.1:${server.port}',
      secret: base64Encode(key),
    ).remote('phone');

    final snapshot = await remote.pull();
    expect(
      [snapshot.state, snapshot.version, snapshot.name],
      [
        {'xp': 5},
        1,
        'Hub',
      ],
    );
    expect(await remote.push({'xp': 9}, 1), 2);
    expect(state, {'xp': 9});
    await expectLater(remote.push({'xp': 1}, 1), throwsA(isA<SyncConflict>()));
  });
}
