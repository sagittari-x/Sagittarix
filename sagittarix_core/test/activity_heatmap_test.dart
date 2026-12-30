import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

void main() {
  // A Wednesday.
  final now = DateTime(2026, 11, 18, 15, 30);

  test('day stamps are zero padded local dates', () {
    expect(sagittarixDayStamp(DateTime(2026, 3, 7, 23, 59)), '2026-03-07');
  });

  test('the grid starts on a Monday and ends with this week', () {
    final data = ActivityHeatmapData.from(const [], now: now, weeks: 26);
    expect(data.start.weekday, DateTime.monday);
    expect(data.start, DateTime(2026, 5, 25));
    expect(data.day(25, 2), DateTime(2026, 11, 18));
    expect(data.day(25, 6), DateTime(2026, 11, 22));
  });

  test('activity is counted per day, active days only inside the range', () {
    final data = ActivityHeatmapData.from([
      DateTime(2026, 11, 18, 8),
      DateTime(2026, 11, 18, 21),
      DateTime(2026, 11, 2, 12),
      DateTime(2025, 1, 1), // before the grid
    ], now: now);
    expect(data.countOn(DateTime(2026, 11, 18)), 2);
    expect(data.countOn(DateTime(2026, 11, 2)), 1);
    expect(data.maxCount, 2);
    expect(data.activeDays, 2);
  });

  testWidgets('the card shows the active days and the caption', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ActivityHeatmap(
            activity: [DateTime(2026, 11, 17), DateTime(2026, 11, 16)],
            frozenDays: const {'2026-11-15'},
            caption: 'tasks per day',
            now: now,
          ),
        ),
      ),
    );
    expect(find.text('Activity'), findsOneWidget);
    expect(
      find.text('2 active day(s) in the last 6 months · tasks per day'),
      findsOneWidget,
    );
    expect(find.byType(Tooltip), findsNWidgets(26 * 7));
    expect(
      find.byTooltip('2026-11-15 · 0 · freeze used'),
      findsOneWidget,
    );
  });
}
