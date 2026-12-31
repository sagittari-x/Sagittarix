import 'dart:convert';
import 'dart:io';

import 'package:sagitt_kitty/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagittarix_core/toys.dart';
import 'package:sagittarix_core/widget_bridge.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _appKey = 'kitty_app_state_v1';

/// Widget classes of the manifest; the plugin refuses any other name.
final _declared = RegExp(r'<receiver\s+android:name="([^"]+)"')
    .allMatches(
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
    )
    .map((m) => m[1]!.startsWith('.') ? 'com.sagittarix.sagitt_kitty${m[1]}' : m[1]!)
    .toSet();

void main() {
  const channel = MethodChannel('home_widget');
  late Map<String, Object?> stored;
  late List<String> updated;

  setUp(() {
    stored = {};
    updated = [];
    ToySafety.active = false;
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      final args = Map<String, Object?>.from(call.arguments as Map? ?? {});
      switch (call.method) {
        case 'saveWidgetData':
          stored['${args['id']}'] = args['data'];
          return true;
        case 'getWidgetData':
          return stored['${args['id']}'];
        case 'updateWidget':
          final name =
              '${args['qualifiedAndroidName'] ?? 'com.sagittarix.sagittKitty.${args['android']}'}';
          if (!_declared.contains(name)) throw PlatformException(code: '-3');
          updated.add(name);
          return true;
      }
      return null;
    });
    Map<String, Object?> phrase(String id) => {
      'id': id,
      'text': 'Phrase $id',
      'enabled': true,
      'minimum_level': 1,
    };
    SharedPreferences.setMockInitialValues({
      _appKey: jsonEncode({
        'onboarded': true,
        'phrases': [phrase('a'), phrase('b')],
        'current_phrase_id': 'a',
      }),
    });
  });

  Future<void> run(WidgetTester tester, Future<void> Function() body) async {
    await tester.pumpWidget(const KittyApp());
    await tester.pumpAndSettle();
    await body();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
  }

  void tap(String what) =>
      stored[homeWidgetTapKey] = '$what|${DateTime.now().millisecondsSinceEpoch}';

  Future<void> comeBack(WidgetTester tester) async {
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pumpAndSettle();
  }

  testWidgets('every widget gets the state', (tester) async {
    await run(tester, () async {
      final state = jsonDecode(stored[homeWidgetStateKey]! as String) as Map;
      expect((state['phrase'] as Map)['id'], 'a');
      expect(state['private'], false);
      expect(state['days'], hasLength(3));
      expect(updated, containsAll(homeWidgetClasses));
      expect(updated, contains('com.sagittarix.sagitt_kitty.KittyWidgetProvider'));
    });
  });

  testWidgets('a task done today counts today', (tester) async {
    SharedPreferences.setMockInitialValues({
      _appKey: jsonEncode({
        'onboarded': true,
        'daily_goal': 1,
        'history': [
          {
            'task_id': 'x',
            'title': 'Task',
            'outcome': 'completed',
            'recorded_at': DateTime.now().toIso8601String(),
            'xp_awarded': 10,
          },
        ],
      }),
    });
    await run(tester, () async {
      expect(find.textContaining('1 of 1 daily tasks done'), findsOneWidget);
      final state = jsonDecode(stored[homeWidgetStateKey]! as String) as Map;
      final today = (state['days'] as List).first as Map;
      expect((today['done'], today['streak']), (1, 1));
    });
  });

  testWidgets('STOP stops the toys, also when it starts the app', (tester) async {
    tap('stop');
    await run(tester, () async {
      expect(ToySafety.active, isTrue);
      expect(stored[homeWidgetTapKey], isNull);
    });
  });

  testWidgets('STOP works once, in the running app too', (tester) async {
    await run(tester, () async {
      expect(ToySafety.active, isFalse);
      tap('stop');
      await comeBack(tester);
      expect(ToySafety.active, isTrue);
      await comeBack(tester);
      expect(ToySafety.active, isFalse);
    });
  });

  testWidgets('a phrase chosen on the widget becomes the current one', (tester) async {
    await run(tester, () async {
      stored[homeWidgetPhraseKey] = 'b';
      await comeBack(tester);
      final prefs = await SharedPreferences.getInstance();
      final saved = jsonDecode(prefs.getString(_appKey)!) as Map;
      expect(saved['current_phrase_id'], 'b');
      expect(stored[homeWidgetPhraseKey], isNull);
      final state = jsonDecode(stored[homeWidgetStateKey]! as String) as Map;
      expect((state['phrase'] as Map)['id'], 'b');
    });
  });

  testWidgets('a widget opens its section', (tester) async {
    await run(tester, () async {
      tap('progress');
      await comeBack(tester);
      expect(find.text('Progress & Counters'), findsWidgets);
    });
  });
}
