import 'dart:convert';

import 'package:sagitt_kitty/main.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _key = 'kitty_app_state_v1';
const _phone = Size(411, 914);
const _landscape = Size(914, 411);
const _redmi = Size(427, 924);

Future<Map<String, dynamic>> _saved() async {
  final preferences = await SharedPreferences.getInstance();
  return jsonDecode(preferences.getString(_key)!) as Map<String, dynamic>;
}

/// Starts the app on [state] on a phone of [size] and runs [body].
void _appTest(
  String description,
  Future<void> Function(WidgetTester) body, {
  Size size = _phone,
  double font = 1,
  Map<String, Object?> state = const {},
}) => testWidgets(description, (tester) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = font;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  SharedPreferences.setMockInitialValues({
    _key: jsonEncode({'onboarded': true, 'auto_next_task': false, ...state}),
  });
  await tester.pumpWidget(const KittyApp());
  await tester.pumpAndSettle();
  await body(tester);
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 10));
});

Future<void> _open(WidgetTester tester, String section, [String? tab]) async {
  await tester.tap(find.text('SECTIONS'));
  await tester.pumpAndSettle();
  await _tap(tester, find.widgetWithText(ChoiceChip, section));
  if (tab != null) await _tap(tester, find.text(tab).first);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// Fields above each other keep a gap: labels sit on their top border.
void _expectFieldGaps(WidgetTester tester) {
  final fields = [
    for (final e in find.byType(InputDecorator).evaluate())
      tester.getRect(find.byElementPredicate((other) => other == e)),
  ]..sort((a, b) => a.top.compareTo(b.top));
  expect(fields.length, greaterThan(1));
  for (final a in fields) {
    for (final b in fields.where((b) => b.top > a.top)) {
      if (b.left < a.right && a.left < b.right) {
        expect(b.top - a.bottom, greaterThanOrEqualTo(8), reason: '$a $b');
      }
    }
  }
}

String _ago(Duration d) => DateTime.now().subtract(d).toIso8601String();

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
  });
  tearDown(() {
    TestWidgetsFlutterBinding.instance.platformDispatcher
        .clearAccessibilityFeaturesTestValue();
  });

  for (final (size, font) in [(const Size(320, 640), 1.3), (_landscape, 1.0)]) {
    _appTest(
      'every section can be reached on $size at font $font',
      size: size,
      font: font,
      (tester) async {
        for (final section in ['Tasks & Rewards', 'Slut Settings']) {
          await _open(tester, section);
          expect(tester.takeException(), isNull, reason: section);
          expect(find.byType(ChoiceChip), findsNothing);
        }
      },
    );
  }

  _appTest('back closes the menu, then returns to the Dashboard', (
    tester,
  ) async {
    await _open(tester, 'Tasks & Rewards');
    expect(find.text('Import task JSON'), findsOneWidget);
    await tester.tap(find.text('SECTIONS'));
    await tester.pumpAndSettle();
    await _back(tester);
    expect(find.widgetWithText(ChoiceChip, 'Slut Settings'), findsNothing);
    expect(find.text('Import task JSON'), findsOneWidget);
    await _back(tester);
    expect(find.text('Import task JSON'), findsNothing);
    expect(find.text('Dashboard'), findsOneWidget);
  });

  _appTest('a shop reward says what is missing and closes cleanly', (
    tester,
  ) async {
    await _open(tester, 'Tasks & Rewards', 'Shop');
    await _tap(tester, find.text('New reward').first);
    await _tap(tester, find.text('Save'));
    expect(find.text('Give it a name.'), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 420);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  _appTest('a new punishment fits above the keyboard', (tester) async {
    await _open(tester, 'Tasks & Rewards', 'Rewards & Punishments');
    await _tap(tester, find.textContaining('Punishments ('));
    await _tap(tester, find.text('Add punishment'));
    tester.view.viewInsets = const FakeViewPadding(bottom: 420);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Give it a name.'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  _appTest(
    'the task editor stays usable in landscape with the keyboard',
    size: _landscape,
    (tester) async {
      await _open(tester, 'Tasks & Rewards');
      await _tap(tester, find.text('Create task').first);
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await _tap(tester, find.text('Save task'));
      // The missing title is brought back into view.
      final error = find.text('Required').first;
      expect(tester.getRect(error).top, greaterThan(0));
      expect(tester.getRect(error).bottom, lessThan(411 - 200));
      await _tap(tester, find.text('Cancel'));
    },
  );

  _appTest('a bad import is explained inside its dialog', (tester) async {
    await _open(tester, 'Tasks & Rewards');
    await _tap(tester, find.text('Import task JSON'));
    await tester.enterText(find.byType(TextField).last, '{}');
    await _tap(tester, find.text('Import'));
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Expected a JSON array.'),
      ),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField).last, '[{');
    await _tap(tester, find.text('Import'));
    expect(find.textContaining('This is not valid JSON.'), findsOneWidget);
    await _tap(tester, find.text('Cancel'));
  });

  _appTest(
    'the bars use their whole width',
    size: const Size(700, 900),
    state: {
      'sessions': [
        {
          'id': 's',
          'mode': 'Cage',
          'started_at': _ago(const Duration(hours: 1)),
        },
      ],
    },
    (tester) async {
      double right(String label) => tester
          .getRect(
            find.ancestor(
              of: find.text(label),
              matching: find.bySubtype<ButtonStyleButton>(),
            ),
          )
          .right;
      // 8 padding, and 16 margin + 16 padding.
      expect(right('PROFILE'), closeTo(700 - 8, 1));
      expect(right('END SESSION'), closeTo(700 - 32, 1));
    },
  );

  _appTest('the profile card is there on a phone', (tester) async {
    await tester.tap(find.text('PROFILE'));
    await tester.pumpAndSettle();
    expect(find.text('Add photo'), findsOneWidget);
    await _tap(tester, find.text('Edit profile'));
    expect(find.text('Save profile'), findsOneWidget);
    await _tap(tester, find.text('Cancel'));
  });

  _appTest(
    'disabling every shown task can be undone',
    state: {
      'tasks': [
        {'id': 'a', 'title': 'One'},
        {'id': 'b', 'title': 'Two'},
      ],
    },
    (tester) async {
      await _open(tester, 'Tasks & Rewards');
      await _tap(tester, find.text('Disable shown'));
      expect(((await _saved())['tasks'] as List).first['enabled'], isFalse);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(((await _saved())['tasks'] as List).first['enabled'], isTrue);
    },
  );

  _appTest(
    'stopping the time tracker keeps the XP that was ready',
    state: {
      'time_tracker_started_at': _ago(const Duration(hours: 2)),
      'time_tracker_interval_minutes': 60,
      'time_tracker_xp_per_interval': 10,
    },
    (tester) async {
      await _open(tester, 'Progress & Counters');
      await _tap(tester, find.text('Stop tracker'));
      final saved = await _saved();
      expect(saved['xp'], 20);
      expect(saved['time_tracker_started_at'], isNull);
    },
  );

  _appTest(
    'a long reward fits its history row',
    state: {
      'history': [
        {
          'task_id': 'a',
          'title': 'Kneel',
          'outcome': 'completed',
          'xp_awarded': 0,
          'recorded_at': _ago(const Duration(hours: 1)),
          'reward': 'An hour without the cage and a very long bath after it',
        },
      ],
    },
    (tester) async {
      await _open(tester, 'Progress & Counters');
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.text('Kneel').last).width, greaterThan(40));
    },
  );

  _appTest(
    'a task row leaves room for its text on a narrow screen',
    size: const Size(320, 640),
    state: {
      'tasks': [
        {
          'id': 'a',
          'title': 'Kneel and wait until you are told',
          'description': 'On the floor',
        },
      ],
    },
    (tester) async {
      await _open(tester, 'Tasks & Rewards');
      expect(
        tester.getSize(find.text('Kneel and wait until you are told')).width,
        greaterThan(180),
      );
      await _open(tester, 'Slut Trophies');
      expect(tester.takeException(), isNull);
    },
  );

  _appTest('starter content can be added later', (tester) async {
    await _open(tester, 'Slut Settings');
    await _tap(tester, find.widgetWithText(ActionChip, 'Local data'));
    // The packs are read from the bundled files.
    Future<void> add() async {
      await _tap(tester, find.text('Add starter content'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pumpAndSettle();
    }

    await add();
    await _tap(tester, find.text('Add it'));
    final saved = await _saved();
    expect(saved['tasks'] as List, isNotEmpty);
    expect(saved['phrases'] as List, isNotEmpty);
    final count = (saved['tasks'] as List).length;
    await add();
    expect(find.text('Add it'), findsNothing);
    expect((await _saved())['tasks'] as List, hasLength(count));
  });

  _appTest(
    'a running session counts in the hours and its lock card fits',
    size: const Size(320, 640),
    font: 1.3,
    state: {
      'daily_goal': 1,
      'history': [
        {
          'task_id': 'a',
          'title': 'Kneel',
          'outcome': 'completed',
          'recorded_at': DateTime.now().toIso8601String(),
          'xp_awarded': 0,
        },
      ],
      'sessions': [
        {
          'id': 's',
          'mode': 'Cage',
          'started_at': _ago(const Duration(hours: 5, minutes: 5)),
          'lock': {
            'planned_end': DateTime.now()
                .add(const Duration(hours: 9))
                .toIso8601String(),
            'pin_hash': 'x',
            'pin_salt': 'y',
          },
        },
      ],
    },
    (tester) async {
      await _open(tester, 'Denial Sessions');
      await tester.ensureVisible(find.text('Keyholder rules'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('5 h'), findsNWidgets(2));
      await _open(tester, 'Progress & Counters');
      expect(find.text('1 day'), findsOneWidget);
    },
  );

  for (final goal in [1, 3, 5]) {
    _appTest(
      'Extreme and back to Hard keeps a daily goal of $goal',
      state: {'daily_goal': goal},
      (tester) async {
        await _open(tester, 'Slut Settings');
        await _tap(tester, find.widgetWithText(ActionChip, 'Tasks & goals'));
        await _tap(tester, find.text('Extreme mode'));
        expect((await _saved())['daily_goal'], goal < 3 ? 3 : goal);
        await _tap(tester, find.text('Extreme mode'));
        expect((await _saved())['daily_goal'], goal);
      },
    );
  }

  _appTest('the screen stays on during a training run', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final awake = <Object?>[];
    const channel = MethodChannel('sagittarix_core/shared');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      if (call.method == 'keepScreenOn') awake.add(call.arguments);
      return null;
    });
    await _open(tester, 'Kitten Academy');
    await _tap(tester, find.text('Start').at(1));
    await _tap(tester, find.text('Start'));
    expect(awake, [true]);
    await _tap(tester, find.text('Pause'));
    expect(awake, [true, false]);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      null,
    );
    debugDefaultTargetPlatformOverride = null;
  });

  _appTest('forms keep their fields apart', size: _redmi, (tester) async {
    await _open(tester, 'Tasks & Rewards');
    await _tap(tester, find.text('Create task').first);
    _expectFieldGaps(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Shop'));
    await _tap(tester, find.text('New reward').first);
    _expectFieldGaps(tester);
  });

  _appTest('the lock rules keep their fields apart', size: _redmi, (
    tester,
  ) async {
    await _open(tester, 'Denial Sessions');
    await _tap(tester, find.text('Start session').first);
    await _tap(tester, find.text('Keyholder rules'));
    _expectFieldGaps(tester);
  });

  _appTest('the goal form keeps its fields apart', size: _redmi, (
    tester,
  ) async {
    await _open(tester, 'Kitten Academy');
    await _tap(tester, find.text('Add goal'));
    _expectFieldGaps(tester);
  });

  _appTest('hour lists are as wide as the other settings', size: _redmi, (
    tester,
  ) async {
    await _open(tester, 'Slut Settings');
    double width(String title) => tester
        .getSize(
          find.descendant(
            of: find
                .ancestor(of: find.text(title), matching: find.byType(Column))
                .first,
            matching: find.byType(InputDecorator),
          ),
        )
        .width;
    expect(width('Active from'), width('Week starts on'));
  });
}
