import 'dart:convert';
import 'dart:io';

import 'package:boy_trainer/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Lovense commands expire and a safe stop blocks new ones', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    HttpOverrides.global = null;
    final commands = <Map<String, dynamic>>[];
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      final body = jsonDecode(await utf8.decoder.bind(request).join());
      commands.add(Map<String, dynamic>.from(body as Map));
      request.response.write(
        jsonEncode({
          'code': 200,
          'data': {'toys': '{}'},
        }),
      );
      await request.response.close();
    });
    Future<void> settle([int ms = 80]) =>
        Future<void>.delayed(Duration(milliseconds: ms));
    List<Map<String, dynamic>> sent() =>
        commands.where((c) => c['command'] == 'Function').toList();

    debugReleaseSafeStop();
    await debugConnectLovense('http://127.0.0.1:${server.port}');
    debugLovenseVibrate(.5);
    await settle();
    expect(sent().single['action'], 'Vibrate:10');
    expect(sent().single['timeSec'], 3);

    // The same level is not repeated at once, but is renewed while driven.
    debugLovenseVibrate(.5);
    await settle();
    expect(sent(), hasLength(1));
    await settle(800);
    debugLovenseVibrate(.5);
    await settle();
    expect(sent(), hasLength(2));

    debugSafeStop();
    await settle();
    expect(sent().last['action'], 'Stop');
    final afterStop = sent().length;
    debugLovenseVibrate(.8);
    await settle();
    expect(sent(), hasLength(afterStop));

    debugReleaseSafeStop();
    debugLovenseVibrate(.8);
    await settle();
    expect(sent().last['action'], 'Vibrate:16');
  });

  test('each toy gets its own limit and functions', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    HttpOverrides.global = null;
    final commands = <Map<String, dynamic>>[];
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      final body = jsonDecode(await utf8.decoder.bind(request).join());
      commands.add(Map<String, dynamic>.from(body as Map));
      request.response.write(
        jsonEncode({
          'code': 200,
          'data': {
            'toys': jsonEncode({
              'a': {
                'id': 'a',
                'name': 'nora',
                'status': 1,
                'battery': 80,
                'fullFunctionNames': ['Vibrate', 'Rotate'],
              },
              'b': {
                'id': 'b',
                'name': 'lush',
                'status': 1,
                'battery': 60,
                'fullFunctionNames': ['Vibrate'],
              },
            }),
          },
        }),
      );
      await request.response.close();
    });
    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 80));

    debugReleaseSafeStop();
    debugUseAppData(
      LocalAppData.fromJson({
        'lovense_toy_prefs': {
          'a': {
            'max_power': 25,
            'disabled_functions': ['Rotate'],
          },
          'b': {'enabled': false},
        },
      }),
    );
    addTearDown(() => debugUseAppData(const LocalAppData()));
    await debugConnectLovense('http://127.0.0.1:${server.port}');
    debugLovenseVibrate(.8);
    await settle();
    final sent = commands.where((c) => c['command'] == 'Function').single;
    expect(sent['toy'], 'a');
    expect(sent['action'], 'Vibrate:5');
    expect(sent['timeSec'], 3);
  });

  test(
    'reported motors are driven separately and refusals fall back',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      HttpOverrides.global = null;
      final commands = <Map<String, dynamic>>[];
      var refuseMotors = false;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        final body = Map<String, dynamic>.from(
          jsonDecode(await utf8.decoder.bind(request).join()) as Map,
        );
        commands.add(body);
        final refused =
            refuseMotors && '${body['action']}'.contains('Vibrate1');
        request.response.write(
          jsonEncode({
            'code': refused ? 404 : 200,
            'data': {
              'toys': jsonEncode({
                'e': {
                  'id': 'e',
                  'name': 'edge',
                  'status': 1,
                  'fullFunctionNames': ['Vibrate1', 'Vibrate2'],
                },
              }),
            },
          }),
        );
        await request.response.close();
      });
      Future<void> settle() =>
          Future<void>.delayed(const Duration(milliseconds: 80));
      String last() =>
          '${commands.lastWhere((c) => c['command'] == 'Function')['action']}';

      debugReleaseSafeStop();
      debugUseAppData(
        LocalAppData.fromJson({
          'lovense_toy_prefs': {
            'e': {
              'motor_power': [100, 50],
            },
          },
        }),
      );
      addTearDown(() => debugUseAppData(const LocalAppData()));
      await debugConnectLovense('http://127.0.0.1:${server.port}');
      debugLovenseVibrate(.5);
      await settle();
      expect(last(), 'Vibrate1:10,Vibrate2:5');

      refuseMotors = true;
      debugLovenseVibrate(.6);
      await settle();
      debugLovenseVibrate(.6);
      await settle();
      expect(last(), 'Vibrate:12');
    },
  );

  test('toy settings and own patterns survive saving', () {
    final data = LocalAppData.fromJson({
      'lovense_auto_connect': true,
      'lovense_toy_prefs': {
        'a': {'name': 'Mine', 'max_power': 40},
      },
      'custom_toy_patterns': [
        {
          'id': 'p',
          'name': 'Wave',
          'step_ms': 500,
          'levels': [0, 100],
        },
      ],
    });
    final again = LocalAppData.fromJson(
      jsonDecode(jsonEncode(data.toJson())) as Map<String, dynamic>,
    );
    expect(again.lovenseAutoConnect, isTrue);
    expect(again.lovenseToyPrefs['a']!.name, 'Mine');
    expect(again.lovenseToyPrefs['a']!.maxPower, 40);
    expect(again.customToyPatterns.single.at(.6, 1), 1);
  });

  testWidgets('the Lovense panel manages toys and patterns', (tester) async {
    HttpOverrides.global = null;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    tester.view.physicalSize = const Size(1000, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'good_boy_app_state_v1': jsonEncode({
        'onboarded': true,
        'devices_enabled': true,
        'device_backend': 'lovense',
      }),
    });
    final server = (await tester.runAsync(() async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        await utf8.decoder.bind(request).join();
        request.response.write(
          jsonEncode({
            'code': 200,
            'data': {
              'toys': jsonEncode({
                'a': {
                  'id': 'a',
                  'name': 'nora',
                  'nickName': 'Bedside',
                  'status': 1,
                  'battery': 80,
                  'version': '3',
                  'fullFunctionNames': ['Vibrate', 'Rotate'],
                },
              }),
            },
          }),
        );
        await request.response.close();
      });
      return server;
    }))!;
    debugReleaseSafeStop();
    await tester.pumpWidget(const GoodBoyApp());
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => debugConnectLovense('http://127.0.0.1:${server.port}'),
    );
    await tester.tap(find.text('SECTIONS'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Slut Settings').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Devices').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Bedside'));
    await tester.pumpAndSettle();
    expect(find.text('Bedside'), findsOneWidget);
    expect(find.text('80%'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'Rotate'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilterChip, 'Rotate'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('New pattern'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New pattern'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Mine');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Mine · 12 steps'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final preferences = await SharedPreferences.getInstance();
    final state = jsonDecode(
      preferences.getString('good_boy_app_state_v1')!,
    ) as Map<String, dynamic>;
    expect(state['lovense_toy_prefs']['a']['disabled_functions'], ['Rotate']);
    expect((state['custom_toy_patterns'] as List).single['name'], 'Mine');

    await tester.runAsync(() async {
      await debugDisconnectLovense();
      await server.close(force: true);
    });
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('training tiles match and a training drives the toy', (
    tester,
  ) async {
    HttpOverrides.global = null;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    tester.view.physicalSize = const Size(1000, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'good_boy_app_state_v1': jsonEncode({
        'onboarded': true,
        'devices_enabled': true,
        'device_backend': 'lovense',
      }),
    });
    final commands = <Map<String, dynamic>>[];
    final server = (await tester.runAsync(() async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        final body = jsonDecode(await utf8.decoder.bind(request).join());
        commands.add(Map<String, dynamic>.from(body as Map));
        request.response.write(
          jsonEncode({
            'code': 200,
            'data': {'toys': '{}'},
          }),
        );
        await request.response.close();
      });
      return server;
    }))!;
    debugReleaseSafeStop();
    await tester.pumpWidget(const GoodBoyApp());
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => debugConnectLovense('http://127.0.0.1:${server.port}'),
    );
    await tester.tap(find.text('SECTIONS'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sissy Academy').first);
    await tester.pumpAndSettle();

    double tileHeight(String title) => tester
        .getSize(
          find
              .ancestor(
                of: find.text(title),
                matching: find.byWidgetPredicate(
                  (w) => w is SizedBox && w.height == 292,
                ),
              )
              .first,
        )
        .height;
    expect(tileHeight('Keep the Beat'), tileHeight('Mantra'));

    await tester.ensureVisible(find.text('Hold Challenge'));
    await tester.pumpAndSettle();
    final start = find.descendant(
      of: find
          .ancestor(
            of: find.text('Hold Challenge'),
            matching: find.byWidgetPredicate(
              (w) => w is SizedBox && w.height == 292,
            ),
          )
          .first,
      matching: find.text('Start'),
    );
    await tester.tap(start);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Steady'));
    await tester.pumpAndSettle();
    // Network replies arrive in real time, the app's timers in test time.
    Future<void> exchange() async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.tap(find.text('Start'));
    await exchange();
    expect(
      commands.where((c) => '${c['action']}'.startsWith('Vibrate:')),
      isNotEmpty,
    );
    await tester.tap(find.text('Pause'));
    await exchange();
    expect(commands.last['action'], 'Stop');
    await tester.runAsync(() async {
      await debugDisconnectLovense();
      await server.close(force: true);
    });
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
  });
}
