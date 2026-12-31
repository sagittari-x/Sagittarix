import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sagittarix_core/dom_link.dart';
import 'package:sagittarix_core/widget_bridge.dart';

const _task = SubTask(
  id: 't1',
  title: 'Kneel',
  description: '',
  category: '',
  intensity: 1,
  minutes: 30,
  xp: 10,
);

void main() {
  final day = DateTime(2026, 12, 31, 4); // the app's day starts at 4:00
  final next = DateTime(2027, 1, 1, 4);
  final now = DateTime(2026, 12, 31, 12);

  Map<String, dynamic> state({
    bool private = false,
    ActiveTask? task,
    LockSession? session,
    List<HistoryEntry> recent = const [],
  }) {
    final s = WidgetSnapshot(
      app: 'puppy',
      phrase: const WidgetPhrase(id: 'a', text: 'Phrase a'),
      phrases: const [
        WidgetPhrase(id: 'a', text: 'Phrase a'),
        WidgetPhrase(id: 'b', text: 'Phrase b', weight: 2),
      ],
      status: SubStatus(
        name: 'Rex',
        app: SubApp.puppy,
        device: '',
        level: 3,
        xp: 700,
        xpForNext: 1500,
        coins: 0,
        streak: 5,
        doneToday: 2,
        dailyGoal: 3,
        activity: '',
        counters: const {},
        task: task,
        session: session,
        recent: recent,
        queue: const [_task],
      ).toJson(),
    );
    return jsonDecode(
          homeWidgetState(s, private: private, streaks: [(day, 5), (next, 0)]),
        )
        as Map<String, dynamic>;
  }

  LockSession session({DateTime? end, bool hidden = false}) => LockSession(
    startedAt: now,
    plannedEnd: end,
    hiddenFromSub: hidden,
    events: const [],
  );

  test('the counters of the next day are known in advance', () {
    expect(state()['days'], [
      {'from': day.millisecondsSinceEpoch, 'done': 2, 'streak': 5},
      {'from': next.millisecondsSinceEpoch, 'done': 0, 'streak': 0},
    ]);
  });

  test('today lists what is done since the day started, then what waits', () {
    final s = state(
      task: ActiveTask(_task, now),
      recent: [
        HistoryEntry(now, HistoryKind.done, 'Done now'),
        HistoryEntry(now, HistoryKind.skipped, 'Skipped'),
        HistoryEntry(DateTime(2026, 12, 31, 3), HistoryKind.done, 'Last night'),
      ],
    );
    expect(s['rows'], [
      {'text': 'Done now', 'done': true},
      {'text': 'Kneel · 30 min', 'done': false},
      {'text': 'Kneel', 'done': false},
    ]);
  });

  test('the timer counts a session before a task', () {
    final end = now.add(const Duration(hours: 5));
    final task = ActiveTask(_task, now);
    expect(state()['timer'], isNull);
    expect(state(task: task)['timer'], {
      'label': 'Task',
      'start': now.millisecondsSinceEpoch,
      'end': now.add(const Duration(minutes: 30)).millisecondsSinceEpoch,
      'hidden': false,
    });
    expect(
      state(task: task, session: session(end: end))['timer'],
      containsPair('end', end.millisecondsSinceEpoch),
    );
  });

  test('an end the keyholder hid never leaves the app', () {
    final end = now.add(const Duration(hours: 5));
    final s = state(session: session(end: end, hidden: true));
    expect(s['timer'], {
      'label': 'Chastity',
      'start': now.millisecondsSinceEpoch,
      'end': null,
      'hidden': true,
    });
    expect(jsonEncode(s), isNot(contains('${end.millisecondsSinceEpoch}')));
  });

  test('private mode sends no words of the app', () {
    final s = jsonEncode(
      state(
        private: true,
        task: ActiveTask(_task, now),
        session: session(),
        recent: [HistoryEntry(now, HistoryKind.done, 'Done now')],
      ),
    );
    for (final word in ['Phrase', 'Kneel', 'Done now', 'Chastity', 'Rex', 'puppy']) {
      expect(s, isNot(contains(word)));
    }
  });

  test('a tap counts only while it is fresh', () {
    String tap(String what, Duration ago) =>
        '$what|${now.subtract(ago).millisecondsSinceEpoch}';
    expect(homeWidgetTap(tap('stop', const Duration(seconds: 5)), now), 'stop');
    expect(homeWidgetTap(tap('stop', const Duration(minutes: 2)), now), isNull);
    expect(homeWidgetTap(null, now), isNull);
    expect(homeWidgetTap('broken', now), isNull);
  });
}
