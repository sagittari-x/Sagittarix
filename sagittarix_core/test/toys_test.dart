import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagittarix_core/toys.dart';

ToySettings _noToys() => const ToySettings(
  devicesEnabled: false,
  deviceBackend: 'intiface',
  deviceMaxPower: 50,
  lovenseAddress: '',
  lovenseAutoConnect: false,
  toyPrefs: {},
);

class _StopsOnClose extends StatefulWidget {
  const _StopsOnClose(this.hub);

  final ToyHub hub;

  @override
  State<_StopsOnClose> createState() => _StopsOnCloseState();
}

class _StopsOnCloseState extends State<_StopsOnClose> {
  @override
  void dispose() {
    widget.hub.stopAll();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}

/// A stand-in for Lovense Remote's Game Mode API.
class _FakeLovense {
  _FakeLovense(this._server, {required this.toys}) {
    _server.listen((request) async {
      headers.add(request.headers.value('X-platform') ?? '');
      final body = jsonDecode(await utf8.decoder.bind(request).join());
      commands.add(Map<String, dynamic>.from(body as Map));
      request.response.write(
        jsonEncode({
          'code': 200,
          'data': {'toys': jsonEncode(toys)},
        }),
      );
      await request.response.close();
    });
  }

  static Future<_FakeLovense> start({
    Map<String, Object?> toys = const {},
  }) async => _FakeLovense(
    await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    toys: toys,
  );

  final HttpServer _server;
  final Map<String, Object?> toys;
  final headers = <String>[];
  final commands = <Map<String, dynamic>>[];

  String get url => 'http://127.0.0.1:${_server.port}';

  List<Map<String, dynamic>> get functions =>
      commands.where((c) => c['command'] == 'Function').toList();

  Future<void> close() => _server.close(force: true);
}

ToySettings _settings({
  int maxPower = 100,
  Map<String, LovenseToyPrefs> prefs = const {},
}) => ToySettings(
  devicesEnabled: true,
  deviceBackend: 'lovense',
  deviceMaxPower: maxPower,
  lovenseAddress: '',
  lovenseAutoConnect: false,
  toyPrefs: prefs,
);

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 80));

void main() {
  setUp(() => HttpOverrides.global = null);

  test('introduces itself with the app name', () async {
    final fake = await _FakeLovense.start();
    addTearDown(fake.close);
    final hub = LovenseHub(
      ToyHost(clientName: 'sagitt.test', settings: _settings),
    );
    await hub.connect(fake.url);
    expect(hub.connected, isTrue);
    expect(fake.headers, everyElement('sagitt.test'));
    await hub.disconnect();
  });

  test('sends nothing while the app holds a safe stop', () async {
    final fake = await _FakeLovense.start();
    addTearDown(fake.close);
    var stopped = false;
    final hub = LovenseHub(
      ToyHost(
        clientName: 'sagitt.test',
        settings: _settings,
        stopped: () => stopped,
      ),
    );
    await hub.connect(fake.url);
    stopped = true;
    hub.vibrate(.5);
    await _settle();
    expect(fake.functions, isEmpty);

    stopped = false;
    hub.vibrate(.5);
    await _settle();
    expect(fake.functions.single['action'], 'Vibrate:10');
    await hub.disconnect();
  });

  test('reads toy settings from the app on every command', () async {
    final fake = await _FakeLovense.start(
      toys: {
        'a': {
          'id': 'a',
          'name': 'lush',
          'status': 1,
          'battery': 80,
          'fullFunctionNames': ['Vibrate'],
        },
      },
    );
    addTearDown(fake.close);
    var settings = _settings();
    final hub = LovenseHub(
      ToyHost(clientName: 'sagitt.test', settings: () => settings),
    );
    await hub.connect(fake.url);
    hub.vibrate(1);
    await _settle();
    expect(fake.functions.last['action'], 'Vibrate:20');

    settings = _settings(prefs: {'a': const LovenseToyPrefs(maxPower: 50)});
    expect(hub.lovenseToys.single.prefs.maxPower, 50);
    hub.toyPrefsChanged('a');
    hub.vibrate(1);
    await _settle();
    expect(fake.functions.last['action'], 'Vibrate:10');
    await hub.disconnect();
  });

  test('warns about a low battery once, and not while locked', () async {
    Map<String, Object?> toyWith(int battery) => {
      'a': {
        'id': 'a',
        'name': 'lush',
        'status': 1,
        'battery': battery,
        'fullFunctionNames': ['Vibrate'],
      },
    };
    final notices = <String>[];
    var locked = true;
    ToyHub? hub;
    final lowFake = await _FakeLovense.start(toys: toyWith(10));
    addTearDown(lowFake.close);
    final lovense = LovenseHub(
      ToyHost(
        clientName: 'sagitt.test',
        settings: _settings,
        quiet: () => locked,
        notify: notices.add,
      ),
    );
    hub = lovense;
    await hub.connect(lowFake.url);
    expect(notices, isEmpty);

    locked = false;
    lovense.scan();
    await _settle();
    lovense.scan();
    await _settle();
    expect(notices, ['Toy battery is low: 10%']);
    await hub.disconnect();
  });

  test('Intiface motor settings use their own key', () {
    const device = IntifaceDevice(index: 0, name: 'Lush 3', vibrators: [0]);
    expect(intifaceMotorKey(device), 'intiface:Lush 3');
    final settings = _settings(
      prefs: {
        'intiface:Lush 3': const LovenseToyPrefs(motorPower: [40]),
      },
    );
    expect(settings.prefsFor(intifaceMotorKey(device)).powerOfMotor(0), 40);
    expect(settings.prefsFor('unknown').powerOfMotor(0), 100);
  });

  testWidgets('a screen that stops its toy while it closes raises no error', (
    tester,
  ) async {
    final hub = IntifaceHub(ToyHost(clientName: 'test', settings: _noToys));
    var builds = 0;
    Widget host(Widget child) => Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        children: [
          AnimatedBuilder(
            animation: hub,
            builder: (_, _) {
              builds++;
              return const SizedBox();
            },
          ),
          child,
        ],
      ),
    );
    await tester.pumpWidget(host(_StopsOnClose(hub)));
    await tester.pumpWidget(host(const SizedBox()));
    expect(tester.takeException(), isNull);
    final before = builds;
    await tester.pump();
    expect(builds, before + 1);
  });
}
