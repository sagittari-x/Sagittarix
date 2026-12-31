import 'package:sagitt_kitty/main.dart';
import 'package:flutter_test/flutter_test.dart';

/// The app's day starts at 4:00 (the default) and the goal is one task.
LocalAppData _data(List<DateTime> done, {int freezes = 0}) =>
    LocalAppData.fromJson({
      'daily_goal': 1,
      'streak_freezes': freezes,
      'punish_missed_day': true,
      'history': [
        for (final at in done)
          {
            'task_id': 'a',
            'title': 'Task',
            'outcome': 'completed',
            'recorded_at': at.toIso8601String(),
            'xp_awarded': 10,
          },
      ],
      'training_runs': [
        for (final at in done) {'mode': 'edging', 'at': at.toIso8601String()},
      ],
    });

void main() {
  test('a task counts on the day it was done, until 4:00 at night', () {
    final data = _data([DateTime(2026, 12, 31, 12)]);
    (int, int) at(DateTime now) {
      final c = debugDayCounts(data, now);
      return (c.done, c.streak);
    }

    expect(at(DateTime(2026, 12, 31, 13)), (1, 1));
    expect(at(DateTime(2027, 1, 1, 2)), (1, 1));
    expect(at(DateTime(2027, 1, 1, 5)), (0, 1)); // still time to keep it
    expect(at(DateTime(2027, 1, 2, 5)), (0, 0));
  });

  test('a freeze covers the missed day itself', () {
    final missed = _data([DateTime(2026, 3, 10, 12)], freezes: 1);
    expect(debugDayCounts(missed, DateTime(2026, 3, 12, 10)).frozen, [
      '2026-03-11',
    ]);
    final kept = _data([
      DateTime(2026, 3, 10, 12),
      DateTime(2026, 3, 11, 12),
    ], freezes: 1);
    expect(debugDayCounts(kept, DateTime(2026, 3, 12, 10)).frozen, isNull);
  });

  test('a missed day is punished the next day, a kept one is not', () {
    final data = _data([
      for (final day in [8, 9, 10]) DateTime(2026, 3, day, 12),
    ]);
    ({String day, bool punish})? on(int day) =>
        debugDayCounts(data, DateTime(2026, 3, day, 10)).missed;
    expect(on(11), (day: '2026-03-10', punish: false));
    expect(on(12), (day: '2026-03-11', punish: true));
  });

  // The clocks change on 29 March and 25 October where summer time is used.
  test('a clock change does not break a streak', () {
    for (final (month, first) in [(3, 26), (10, 22)]) {
      final data = _data([
        for (var i = 0; i < 8; i++) DateTime(2026, month, first + i, 12),
      ]);
      final c = debugDayCounts(data, DateTime(2026, month, first + 7, 13));
      expect((c.done, c.streak, c.trainingStreak), (1, 8, 8));
      final night = debugDayCounts(data, DateTime(2026, month, first + 4, 2));
      expect(night.done, 1);
    }
  });
}
