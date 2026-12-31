import 'dart:convert';
import 'dart:io';

import 'package:boy_trainer/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagittarix_core/sagittarix_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _selectSection(WidgetTester tester, String label) async {
  final phraseTab = label == 'Dirty Talk';
  if (phraseTab) label = 'Tasks & Rewards';
  final sectionMenu = find.text('SECTIONS');
  if (sectionMenu.evaluate().isNotEmpty) {
    await tester.tap(sectionMenu);
    await tester.pumpAndSettle();
  }
  await tester.tap(find.text(label).first);
  await tester.pumpAndSettle();
  if (phraseTab) {
    await tester.tap(find.text('Dirty Talk'));
    await tester.pumpAndSettle();
  }
}

/// A returning user with no data yet (a brand-new one gets the welcome dialog).
final _emptyState = {
  'good_boy_app_state_v1': jsonEncode({'onboarded': true}),
};

/// [testWidgets] for the whole app: afterwards the app is closed and its
/// short timers (reminder planning, snackbars) are allowed to run out.
void _appTest(String description, Future<void> Function(WidgetTester) body) {
  testWidgets(description, (tester) async {
    await body(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
  });
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(_emptyState);
    // The shell's backdrop and glowing buttons animate forever, so
    // pumpAndSettle could never finish. Run with reduced motion, which the
    // app honours through MediaQuery.disableAnimations.
    TestWidgetsFlutterBinding.ensureInitialized()
            .platformDispatcher
            .accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
  });

  tearDown(() {
    TestWidgetsFlutterBinding.instance.platformDispatcher
        .clearAccessibilityFeaturesTestValue();
  });

  _appTest('starts on an empty home and opens the task library', (
    tester,
  ) async {
    await tester.pumpWidget(const GoodBoyApp());

    await tester.pumpAndSettle();

    expect(find.text('Your task list is empty'), findsOneWidget);

    await _selectSection(tester, 'Tasks & Rewards');

    expect(find.text('No sissy tasks yet'), findsOneWidget);
    expect(find.text('Import sissy task JSON'), findsOneWidget);
  });

  _appTest('reopening preserves an active task timer', (tester) async {
    final start = DateTime.now().subtract(const Duration(minutes: 2));
    SharedPreferences.setMockInitialValues({
      'good_boy_app_state_v1': jsonEncode({
        'assigned_task_id': 'a',
        'task_started_at': start.toIso8601String(),
        'tasks': [
          {'id': 'a', 'title': 'Existing task', 'duration_minutes': 30},
          {'id': 'b', 'title': 'Other task', 'duration_minutes': 30},
        ],
      }),
    });
    await tester.pumpWidget(const GoodBoyApp());
    await tester.pumpAndSettle();
    final preferences = await SharedPreferences.getInstance();
    final state = jsonDecode(
      preferences.getString('good_boy_app_state_v1')!,
    ) as Map<String, dynamic>;
    expect(state['assigned_task_id'], 'a');
    expect(DateTime.parse(state['task_started_at'] as String), start);
    expect(find.text('Existing task'), findsOneWidget);
  });

  _appTest('settings can cancel and resume automatic scheduling', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'good_boy_app_state_v1': jsonEncode({
        'tasks': [
          {'id': 'task', 'title': 'Timed task'},
        ],
      }),
    });
    await tester.pumpWidget(const GoodBoyApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip sissy task'));
    await tester.pumpAndSettle();
    await _selectSection(tester, 'Slut Settings');
    await tester.tap(find.text('Tasks & goals'));
    await tester.pumpAndSettle();
    final toggle = find.widgetWithText(
      SwitchListTile,
      'Automatically start the next task',
    );
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    final preferences = await SharedPreferences.getInstance();
    var state = jsonDecode(
      preferences.getString('good_boy_app_state_v1')!,
    ) as Map<String, dynamic>;
    expect(state['auto_next_task'], false);
    expect(state['next_task_at'], isNull);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    state = jsonDecode(
      preferences.getString('good_boy_app_state_v1')!,
    ) as Map<String, dynamic>;
    expect(state['auto_next_task'], true);
    expect(state['next_task_at'], isNotNull);
    expect(tester.takeException(), isNull);
  });

  _appTest('imports and completes a task, then reloads its local record', (
    tester,
  ) async {
    await tester.pumpWidget(const GoodBoyApp());
    await tester.pumpAndSettle();
    await _selectSection(tester, 'Tasks & Rewards');

    await tester.ensureVisible(find.text('Import sissy task JSON'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import sissy task JSON'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField),
      '[{"title":"Focus block","xp":75,"cooldown_hours":24}]',
    );
    await tester.tap(find.text('Import').last);
    await tester.pumpAndSettle();

    await _selectSection(tester, 'Dashboard');
    expect(find.text('Focus block'), findsOneWidget);
    await tester.ensureVisible(find.text('Complete task'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Complete task'));
    await tester.pumpAndSettle();
    expect(find.text('75 / 500'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const GoodBoyApp());
    await tester.pumpAndSettle();
    expect(find.text('75 / 500'), findsOneWidget);

    await _selectSection(tester, 'Progress & Counters');
    expect(find.text('Focus block'), findsOneWidget);
    expect(find.textContaining('COMPLETED'), findsWidgets);
  });

  _appTest('wide desktop navigation renders without framework errors', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const GoodBoyApp());
    await tester.pumpAndSettle();
    const task = "TODAY'S MAIN EVENT";
    expect(find.text(task), findsOneWidget);
    expect(find.text('PROFILE'), findsOneWidget);
    expect(
      tester.getCenter(find.text('Dashboard').first).dx,
      lessThan(tester.getCenter(find.text(task)).dx),
    );
    expect(
      tester.getCenter(find.text('PROFILE')).dx,
      greaterThan(tester.getCenter(find.text(task)).dx),
    );
    expect(tester.takeException(), isNull);

    await _selectSection(tester, 'Tasks & Rewards');
    expect(find.text('No sissy tasks yet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [1440.0, 400.0]) {
    _appTest('every main section renders at $width px', (tester) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const GoodBoyApp());
      await tester.pumpAndSettle();

      final background = find.byKey(const ValueKey('workspace-background'));
      expect(background, findsOneWidget);
      expect(
        find.descendant(of: background, matching: find.byType(CustomPaint)),
        findsWidgets,
      );

      for (final section in [
        'Tasks & Rewards',
        'Progress & Counters',
        'Slut Trophies',
        'Sissy Academy',
        'Library',
        'Chastity Sessions',
        'Slut Settings',
        'Dashboard',
      ]) {
        await _selectSection(tester, section);
        expect(find.text(section), findsWidgets);
        expect(tester.takeException(), isNull, reason: section);
      }
    });
  }

  _appTest('profile card details save and persist locally', (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const GoodBoyApp());
    await tester.pumpAndSettle();
    expect(find.text('PROFILE'), findsOneWidget);
    expect(find.text('Add photo'), findsOneWidget);

    await tester.tap(find.text('Edit card'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Riley');
    await tester.enterText(find.byType(TextField).at(1), 'Trainer');
    await tester.enterText(
      find.byType(TextField).at(2),
      'Focused on structured adult training.',
    );
    await tester.tap(find.text('Save profile'));
    await tester.pumpAndSettle();

    expect(find.text('Riley'), findsOneWidget);
    expect(find.text('TRAINER'), findsOneWidget);
    expect(find.text('Focused on structured adult training.'), findsOneWidget);

    final preferences = await SharedPreferences.getInstance();
    final savedState = jsonDecode(
      preferences.getString('good_boy_app_state_v1')!,
    ) as Map<String, dynamic>;
    expect(savedState['profile_name'], 'Riley');
    expect(savedState['profile_title'], 'Trainer');
    expect(
      savedState['profile_about'],
      'Focused on structured adult training.',
    );
  });

  _appTest('daily counters persist after an app restart', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const GoodBoyApp());
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Add 1').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add 1').first);
    await tester.pumpAndSettle();
    expect(find.text('1 today'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const GoodBoyApp());
    await tester.pumpAndSettle();
    expect(find.text('1 today'), findsOneWidget);
  });

  _appTest('manual time tracker awards completed intervals up to its cap', (
    tester,
  ) async {
    final startedAt = DateTime.now().subtract(const Duration(minutes: 11));
    SharedPreferences.setMockInitialValues({
      'good_boy_app_state_v1': jsonEncode({
        'xp': 0,
        'tasks': [],
        'history': [],
        'time_awards': [],
        'time_tracker_started_at': startedAt.toIso8601String(),
        'time_tracker_last_claim_at': startedAt.toIso8601String(),
        'time_tracker_interval_minutes': 5,
        'time_tracker_xp_per_interval': 10,
        'time_tracker_daily_xp_cap': 15,
      }),
    });

    await tester.pumpWidget(const GoodBoyApp());
    await tester.pumpAndSettle();
    await _selectSection(tester, 'Progress & Counters');
    await tester.ensureVisible(find.text('Claim 15 XP'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Claim 15 XP'));
    await tester.pumpAndSettle();

    final preferences = await SharedPreferences.getInstance();
    final savedState = jsonDecode(
      preferences.getString('good_boy_app_state_v1')!,
    ) as Map<String, dynamic>;
    expect(savedState['xp'], 15);
    expect(find.textContaining('XP today'), findsOneWidget);
    expect(
      find.textContaining('+15 XP for 2 completed interval(s)'),
      findsOneWidget,
    );
  });

  _appTest('phrase JSON import, editing, export, and persistence work', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const GoodBoyApp());
    await tester.pumpAndSettle();
    await _selectSection(tester, 'Dirty Talk');

    await tester.tap(find.text('Import phrases'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField),
      '[{"id":"ignored","text":"Original phrase","minimum_level":1}]',
    );
    await tester.tap(find.text('Import').last);
    await tester.pumpAndSettle();
    expect(find.text('Original phrase'), findsOneWidget);

    await tester.tap(find.byType(PopupMenuButton<String>).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Edited phrase');
    await tester.tap(find.text('Update dirty phrase'));
    await tester.pumpAndSettle();
    expect(find.text('Edited phrase'), findsOneWidget);

    await tester.tap(find.text('Export phrases'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Edited phrase'), findsWidgets);
    expect(find.text('Copy JSON'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const GoodBoyApp());
    await tester.pumpAndSettle();
    await _selectSection(tester, 'Dirty Talk');
    expect(find.text('Edited phrase'), findsOneWidget);
  });

  _appTest('optional streak bonus applies after seven daily goals', (
    tester,
  ) async {
    final today = DateTime.now();
    final history = List.generate(8, (index) {
      final day = today.subtract(Duration(days: 7 - index));
      return {
        'task_id': 'prior-$index',
        'title': 'Prior task $index',
        'outcome': 'completed',
        'recorded_at': day.toIso8601String(),
        'xp_awarded': 20,
      };
    });
    SharedPreferences.setMockInitialValues({
      'good_boy_app_state_v1': jsonEncode({
        'xp': 200,
        'history': history,
        'tasks': [
          {'id': 'assigned', 'title': 'Streak task', 'xp': 100},
        ],
        'assigned_task_id': 'assigned',
        'streak_bonus_enabled': true,
        'daily_goal': 1,
      }),
    });

    await tester.pumpWidget(const GoodBoyApp());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Complete task'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Complete task'));
    await tester.pumpAndSettle();

    final preferences = await SharedPreferences.getInstance();
    final savedState = jsonDecode(
      preferences.getString('good_boy_app_state_v1')!,
    ) as Map<String, dynamic>;
    expect(savedState['xp'], 310);
    // The trophy this task unlocks is announced first, then the result.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('+110 XP (includes 10% streak bonus)'),
      findsOneWidget,
    );
  });

  _appTest('skipping costs the XP penalty and schedules the next task', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'good_boy_app_state_v1': jsonEncode({
        'xp': 100,
        'tasks': [
          {
            'id': 'task',
            'title': 'Timed task',
            'xp': 40,
            'penalty_xp': 25,
            'duration_minutes': 30,
            'reward': 'Personal reward',
          },
        ],
      }),
    });
    await tester.pumpWidget(const GoodBoyApp());
    await tester.pumpAndSettle();
    expect(find.text('Timed task'), findsOneWidget);
    // The running countdown, e.g. 00:29:59.
    expect(find.textContaining(RegExp(r'^00:[0-9]{2}:[0-9]{2}$')), findsOneWidget);
    await tester.ensureVisible(find.text('Skip sissy task'));
    await tester.pumpAndSettle();
    final before = DateTime.now();
    await tester.tap(find.text('Skip sissy task'));
    await tester.pumpAndSettle();
    final preferences = await SharedPreferences.getInstance();
    final state = jsonDecode(
      preferences.getString('good_boy_app_state_v1')!,
    ) as Map<String, dynamic>;
    expect(state['xp'], 75);
    expect(state['assigned_task_id'], '');
    expect(state['task_started_at'], isNull);
    final record = (state['history'] as List).single as Map;
    expect(record['outcome'], 'skipped');
    expect(record['xp_awarded'], 0);
    expect(record['penalty_xp'], 25);
    expect(record['reward'], '');
    final scheduled = DateTime.parse(state['next_task_at'] as String);
    expect(
      scheduled.difference(before),
      greaterThanOrEqualTo(const Duration(minutes: 5)),
    );
    expect(
      scheduled.difference(DateTime.now()),
      lessThanOrEqualTo(const Duration(minutes: 15)),
    );
  });

  _appTest('Hard draws every intensity from level 1', (tester) async {
    SharedPreferences.setMockInitialValues({
      'good_boy_app_state_v1': jsonEncode({
        'onboarded': true,
        'maximum_intensity': 3,
        'tasks': [
          {
            'id': 'hard',
            'title': 'Hardest task',
            'intensity': 5,
            'min_level': 4,
          },
        ],
      }),
    });
    await tester.pumpWidget(const GoodBoyApp());
    await tester.pumpAndSettle();
    expect(find.text('Hardest task'), findsWidgets);
  });

  _appTest('Extreme mode can be switched on and back to Hard', (tester) async {
    await tester.pumpWidget(const GoodBoyApp());
    await tester.pumpAndSettle();
    await _selectSection(tester, 'Slut Settings');
    Future<Map<String, dynamic>> toggle() async {
      await tester.ensureVisible(find.text('Extreme mode'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Extreme mode'));
      await tester.pumpAndSettle();
      final preferences = await SharedPreferences.getInstance();
      return jsonDecode(preferences.getString('good_boy_app_state_v1')!)
          as Map<String, dynamic>;
    }

    final extreme = await toggle();
    expect(extreme['play_profile'], 'extreme');
    expect(extreme['punish_expired'], isTrue);
    expect(extreme['punish_missed_day'], isTrue);
    expect(extreme['daily_goal'], 3);
    final hard = await toggle();
    expect(hard['play_profile'], 'hard');
    expect(hard['punish_expired'], isFalse);
    expect(hard['punish_missed_day'], isFalse);
    expect(hard['daily_goal'], 1);
  });

  _appTest('the childlike starter task is never drawn', (tester) async {
    SharedPreferences.setMockInitialValues({
      'good_boy_app_state_v1': jsonEncode({
        'onboarded': true,
        'tasks': [
          {'id': 'x', 'title': 'Sucking your thumb task', 'intensity': 4},
        ],
      }),
    });
    await tester.pumpWidget(const GoodBoyApp());
    await tester.pumpAndSettle();
    expect(find.text('Sucking your thumb task'), findsNothing);
  });

  _appTest('alternative reward replaces XP and is saved in history', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'good_boy_app_state_v1': jsonEncode({
        'xp': 100,
        'auto_next_task': false,
        'assigned_task_id': 'task',
        'tasks': [
          {
            'id': 'task',
            'title': 'Timed task',
            'xp': 40,
            'reward': 'Personal reward',
          },
        ],
      }),
    });

    await tester.pumpWidget(const GoodBoyApp());
    await tester.pumpAndSettle();
    final button = find.text('Complete for Personal reward');
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    final preferences = await SharedPreferences.getInstance();
    final state = jsonDecode(
      preferences.getString('good_boy_app_state_v1')!,
    ) as Map<String, dynamic>;
    expect(state['xp'], 100);
    expect(state['next_task_at'], isNull);
    final record = (state['history'] as List).single as Map;
    expect(record['outcome'], 'completed');
    expect(record['reward'], 'Personal reward');
    expect(record['xp_awarded'], 0);
    expect(find.text('Spin the task wheel'), findsOneWidget);
  });

  _appTest('XP can be chosen instead of an alternative reward', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'good_boy_app_state_v1': jsonEncode({
        'xp': 100,
        'auto_next_task': false,
        'assigned_task_id': 'task',
        'tasks': [
          {
            'id': 'task',
            'title': 'Timed task',
            'xp': 40,
            'reward': 'Personal reward',
          },
        ],
      }),
    });
    await tester.pumpWidget(const GoodBoyApp());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Complete for XP'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Complete for XP'));
    await tester.pumpAndSettle();
    final preferences = await SharedPreferences.getInstance();
    final state = jsonDecode(
      preferences.getString('good_boy_app_state_v1')!,
    ) as Map<String, dynamic>;
    expect(state['xp'], 140);
    final record = (state['history'] as List).single as Map;
    expect(record['reward'], '');
    expect(record['xp_awarded'], 40);
  });

  _appTest('expired task applies bounded penalty once on startup', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'good_boy_app_state_v1': jsonEncode({
        'xp': 15,
        'assigned_task_id': 'task',
        'task_started_at': DateTime.now()
            .subtract(const Duration(minutes: 5))
            .toIso8601String(),
        'auto_next_task': false,
        'tasks': [
          {
            'id': 'task',
            'title': 'Timed task',
            'duration_minutes': 1,
            'penalty_xp': 50,
          },
        ],
      }),
    });
    await tester.pumpWidget(const GoodBoyApp());
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    final preferences = await SharedPreferences.getInstance();
    final state = jsonDecode(
      preferences.getString('good_boy_app_state_v1')!,
    ) as Map<String, dynamic>;
    expect(state['xp'], 0);
    expect(state['assigned_task_id'], '');
    final record = (state['history'] as List).single as Map;
    expect(record['outcome'], 'expired');
    expect(record['penalty_xp'], 15);
    expect(record['xp_awarded'], 0);
  });

  _appTest('due scheduled assignment activates while the shell is running', (
    tester,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    final data = LocalAppData.fromJson({
      'tasks': [
        {'id': 'task', 'title': 'Next task'},
      ],
      'next_task_at': DateTime.now()
          .subtract(const Duration(seconds: 1))
          .toIso8601String(),
    });
    await tester.pumpWidget(
      MaterialApp(
        home: GoodBoyShell(preferences: prefsStore(preferences), initialData: data),
      ),
    );
    await tester.pumpAndSettle();
    // The shell checks for due tasks once a second.
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    final state = jsonDecode(
      preferences.getString('good_boy_app_state_v1')!,
    ) as Map<String, dynamic>;
    expect(state['assigned_task_id'], 'task');
    expect(state['task_started_at'], isNotNull);
    expect(state['next_task_at'], isNull);
    expect(find.text('Next task'), findsOneWidget);
  });

  _appTest('a folder shared by another app becomes a Library source', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // Never the real database; flutter test runs as Android, so the other
    // app's folder arrives through the provider bridge.
    final dir = Directory.systemTemp.createTempSync('puppy_shared');
    debugUseSagittarixDatabaseAt('${dir.path}${Platform.pathSeparator}t.db');
    const channel = MethodChannel('sagittarix_core/shared');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final shared = SharedCollection(
      owner: 'browser',
      ownerName: 'sagitt.browser',
      id: 'wallpapers',
      name: 'Wallpapers',
      updatedAt: DateTime.utc(2026),
      items: const [
        SharedMediaItem(
          id: 'a',
          url: 'https://img.test/a.jpg',
          previewUrl: 'https://img.test/pa.jpg',
          isVideo: false,
        ),
        SharedMediaItem(
          id: 'b',
          url: 'https://img.test/b.mp4',
          previewUrl: 'https://img.test/pb.jpg',
          isVideo: true,
        ),
      ],
    );
    messenger.setMockMethodCallHandler(channel, (call) async {
      return call.method == 'readOthers'
          ? [jsonEncode(shared.toJson())]
          : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const GoodBoyApp());
    await tester.pumpAndSettle();
    await _selectSection(tester, 'Library');
    await tester.tap(find.text('Add from apps'));
    await tester.pumpAndSettle();
    expect(find.text('2 files · from sagitt.browser'), findsOneWidget);
    await tester.tap(find.text('Wallpapers'));
    await tester.pumpAndSettle();

    final preferences = await SharedPreferences.getInstance();
    final state =
        jsonDecode(preferences.getString('good_boy_app_state_v1')!)
            as Map<String, dynamic>;
    expect(state['library_folders'], [shared.ref]);
    expect(find.textContaining('from sagitt.browser'), findsOneWidget);
    expect(find.text('2 files'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
