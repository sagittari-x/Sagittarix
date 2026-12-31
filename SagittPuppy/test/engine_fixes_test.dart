import 'dart:convert';
import 'dart:io';

import 'package:boy_trainer/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _key = 'good_boy_app_state_v1';

Future<Map<String, dynamic>> _saved() async {
  final preferences = await SharedPreferences.getInstance();
  return jsonDecode(preferences.getString(_key)!) as Map<String, dynamic>;
}

String _ago(Duration d) => DateTime.now().subtract(d).toIso8601String();

/// Starts the app on [state], runs [body] and lets the short timers run out.
void _appTest(
  String description,
  Map<String, Object?> Function() state,
  Future<void> Function(WidgetTester) body,
) => testWidgets(description, (tester) async {
  SharedPreferences.setMockInitialValues({
    _key: jsonEncode({'onboarded': true, ...state()}),
  });
  await tester.pumpWidget(const GoodBoyApp());
  await tester.pumpAndSettle();
  await body(tester);
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 10));
});

Future<void> _ticks(WidgetTester tester, [int seconds = 3]) async {
  for (var i = 0; i < seconds; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized()
            .platformDispatcher
            .accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
  });
  tearDown(() {
    TestWidgetsFlutterBinding.instance.platformDispatcher
        .clearAccessibilityFeaturesTestValue();
  });

  const task = {'id': 'a', 'title': 'Plain task', 'duration_minutes': 30};

  _appTest(
    'no task starts by itself when that is switched off',
    () => {
      'auto_next_task': false,
      'tasks': [task],
    },
    (tester) async {
      await _ticks(tester);
      expect((await _saved())['assigned_task_id'] ?? '', '');
      expect(find.text('Plain task'), findsNothing);
    },
  );

  final now = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  Map<String, Object?> scheduled(String id) => {
    'id': id,
    'title': 'Scheduled $id',
    'schedule_days': [1, 2, 3, 4, 5, 6, 7],
    'schedule_time': '${two(now.hour)}:${two(now.minute)}',
  };

  _appTest(
    'a scheduled task waits for the one that is running',
    () => {
      'assigned_task_id': 'a',
      'task_started_at': _ago(const Duration(minutes: 1)),
      'tasks': [task, scheduled('s1'), scheduled('s2')],
    },
    (tester) async {
      await _ticks(tester);
      expect((await _saved())['assigned_task_id'], 'a');
    },
  );

  _appTest(
    'two scheduled tasks do not replace each other',
    () => {
      'auto_next_task': false,
      'tasks': [scheduled('s1'), scheduled('s2')],
    },
    (tester) async {
      await _ticks(tester);
      final first = (await _saved())['assigned_task_id'];
      final started = (await _saved())['task_started_at'];
      expect(first, startsWith('s'));
      await _ticks(tester, 4);
      expect((await _saved())['assigned_task_id'], first);
      expect((await _saved())['task_started_at'], started);
    },
  );

  testWidgets('a pause stops the clock of the running task', (tester) async {
    SharedPreferences.setMockInitialValues({
      _key: jsonEncode({
        'onboarded': true,
        'xp': 50,
        'global_pause': true,
        // Paused for an hour, 4:52 of the 30 minutes in. A whole minute
        // could show as 24:59.
        'paused_at': _ago(const Duration(hours: 1)),
        'assigned_task_id': 'a',
        'task_started_at': _ago(
          const Duration(hours: 1, minutes: 4, seconds: 52),
        ),
        'tasks': [task],
      }),
    });
    await tester.pumpWidget(const GoodBoyApp());
    await tester.pumpAndSettle();
    expect(find.textContaining('00:25:0'), findsOneWidget);
    expect(find.textContaining('paused'), findsWidgets);
    await debugSave((data) => data.copyWith(globalPause: false));
    await _ticks(tester);
    var state = await _saved();
    expect(state['assigned_task_id'], 'a');
    expect(state['xp'], 50);
    expect(state['paused_at'], isNull);
    final started = DateTime.parse(state['task_started_at'] as String);
    expect(DateTime.now().difference(started).inMinutes, 4);
    await debugSave((data) => data.copyWith(globalPause: true));
    await tester.pumpAndSettle();
    state = await _saved();
    expect(state['paused_at'], isNotNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
  });

  _appTest(
    'an open editor does not undo what happened meanwhile',
    () => {
      'xp': 50,
      'profile_name': 'Old name',
      'tasks': [task],
    },
    (tester) async {
      final context = tester.element(find.byType(Scaffold).first);
      debugEditTask(context, 'a');
      await tester.pumpAndSettle();
      await debugSave((data) => data.copyWith(xp: 77));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Save').last);
      await tester.pumpAndSettle();
      expect((await _saved())['xp'], 77);
    },
  );

  _appTest(
    'an expired task cannot be undone into expiring again',
    () => {
      'xp': 50,
      'auto_next_task': false,
      'assigned_task_id': 'a',
      'task_started_at': _ago(const Duration(hours: 2)),
      'tasks': [task],
    },
    (tester) async {
      await _ticks(tester);
      expect(find.textContaining('Task expired'), findsOneWidget);
      expect(find.text('Undo'), findsNothing);
    },
  );

  _appTest(
    'two changes made at once are both kept',
    () => {
      'xp': 50,
      'coins': 5,
      'tasks': [task],
    },
    (tester) async {
      // What a rule with a punishment and extra time does.
      final first = debugSave((data) => data.copyWith(xp: 60));
      final second = debugSave((data) => data.copyWith(coins: 9));
      await tester.pumpAndSettle();
      expect(await first, isTrue);
      expect(await second, isTrue);
      final state = await _saved();
      expect((state['xp'], state['coins']), (60, 9));
    },
  );

  test('a copy of a task keeps every setting', () {
    final original = TaskItem.fromJson({
      ...task,
      ...scheduled('a'),
      'proof': 'timer',
      'proof_minutes': 4,
      'next_task_id': 'b',
      'toy_pattern': 'wave',
      'toy_minutes': 3,
    });
    final copy = debugDuplicateTask(original).toJson();
    expect(copy['id'], isNot('a'));
    expect(copy['title'], 'Scheduled a (copy)');
    expect(
      copy
        ..remove('id')
        ..remove('title'),
      original.toJson()
        ..remove('id')
        ..remove('title'),
    );
  });

  test('challenges, activity and net XP follow the 4:00 day', () {
    Map<String, Object?> record(DateTime at, [String outcome = 'completed']) => {
      'task_id': 'a',
      'title': 'Task',
      'outcome': outcome,
      'recorded_at': at.toIso8601String(),
      'xp_awarded': outcome == 'completed' ? 20 : 0,
      'penalty_xp': outcome == 'completed' ? 0 : 5,
    };
    final data = LocalAppData.fromJson({
      'history': [
        record(DateTime(2026, 6, 10, 20)),
        record(DateTime(2026, 6, 11, 0, 30)),
        record(DateTime(2026, 6, 11, 3), 'skipped'),
        record(DateTime(2026, 6, 11, 5)),
      ],
    });
    final night = debugPeriods(data, DateTime(2026, 6, 11, 3, 30));
    expect((night.today, night.netXp), (2, 35));
    expect(debugPeriods(data, DateTime(2026, 6, 11, 6)).today, 1);
    expect(night.active, {DateTime(2026, 6, 10), DateTime(2026, 6, 11)});
  });

  // The clocks change on 25 October where summer time is used.
  test('a clock change does not break the weekly streak', () {
    final data = LocalAppData.fromJson({
      'weekly_goal': 1,
      'history': [
        for (var i = 0; i < 13; i++)
          {
            'task_id': 'a',
            'title': 'Task',
            'outcome': 'completed',
            'recorded_at': DateTime(2026, 9, 7 + 7 * i, 12).toIso8601String(),
            'xp_awarded': 10,
          },
      ],
    });
    expect(debugPeriods(data, DateTime(2026, 11, 30, 13)).weeklyStreak, 13);
  });

  test('the state from before a restore can be restored again', () async {
    final dir = await Directory.systemTemp.createTemp('backups');
    addTearDown(() => dir.delete(recursive: true));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => dir.path,
        );
    final backups = (await debugBackupDirectory())!;
    for (var day = 10; day < 20; day++) {
      File('${backups.path}/good_boy_auto_2026-12-$day.json').writeAsStringSync('{}');
    }
    final at = DateTime(2026, 12, 15, 9, 5).millisecondsSinceEpoch;
    File(
      '${backups.path}/good_boy_before_restore_$at.json',
    ).writeAsStringSync('{}');
    // A new, still empty app is not worth a backup.
    await debugAutoBackup(LocalAppData.fromJson({}));
    expect(backups.listSync(), hasLength(11));
    await debugAutoBackup(LocalAppData.fromJson({'onboarded': true}));
    final labels = await debugBackupLabels();
    expect(labels, contains('Before restore · 2026-12-15 09:05'));
    expect(labels, hasLength(8)); // seven daily ones and this
    expect(labels[labels.length - 1], '2026-12-14');
  });
}
