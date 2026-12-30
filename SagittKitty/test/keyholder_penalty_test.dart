import 'package:sagitt_kitty/main.dart';
import 'package:flutter_test/flutter_test.dart';

LocalAppData _locked({int penalty = 120, DateTime? endedAt}) {
  final session = ManualSession(
    startedAt: DateTime(2026, 11, 24, 8),
    endedAt: endedAt,
    lock: KeyholderLock(
      plannedEnd: DateTime(2026, 11, 25, 8),
      penaltyMinutes: penalty,
    ),
  );
  return LocalAppData.fromJson({
    'sessions': [session.toJson()],
  });
}

void main() {
  test('a skipped or expired task adds the penalty to the lock, once', () {
    final end = DateTime(2026, 11, 25, 8);
    for (final outcome in [TaskOutcome.skipped, TaskOutcome.expired]) {
      final lock = lockPenaltyForTask(_locked(), outcome, 'Edge')
          .activeSession!
          .lock!;
      expect(lock.plannedEnd, end.add(const Duration(minutes: 120)));
      expect(lock.events.single.minutes, 120);
      expect(lock.events.single.reason, contains('Edge'));
    }
  });

  test('no penalty for a completed task, a zero penalty or no lock', () {
    final end = DateTime(2026, 11, 25, 8);
    expect(
      lockPenaltyForTask(_locked(), TaskOutcome.completed, 'Edge')
          .activeSession!
          .lock!
          .plannedEnd,
      end,
    );
    expect(
      lockPenaltyForTask(_locked(penalty: 0), TaskOutcome.skipped, 'Edge')
          .activeSession!
          .lock!
          .events,
      isEmpty,
    );
    // An ended session is not locked any more.
    final ended = _locked(endedAt: DateTime(2026, 11, 24, 9));
    expect(
      lockPenaltyForTask(ended, TaskOutcome.skipped, 'Edge').sessions.single.lock!
          .plannedEnd,
      end,
    );
  });

  test('a lock with its emergency flag and log survives saving', () {
    final lock = KeyholderLock(
      plannedEnd: DateTime(2026, 11, 25, 8),
      emergency: true,
    ).adjust(-30, 'Good', DateTime(2026, 11, 24, 10));
    final back = KeyholderLock.fromJson(lock.toJson());
    expect(back.emergency, isTrue);
    expect(back.plannedEnd, DateTime(2026, 11, 25, 7, 30));
    expect(back.events.single.reason, 'Good');
  });
}
