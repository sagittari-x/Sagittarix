import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'sagittarix_kit.dart';
import 'sagittarix_theme.dart';

/// `yyyy-mm-dd` of [t] in local time, the day key the apps store.
String sagittarixDayStamp(DateTime t) =>
    '${t.year}-${t.month.toString().padLeft(2, '0')}-'
    '${t.day.toString().padLeft(2, '0')}';

/// What the heatmap draws: [weeks] columns of Monday-to-Sunday days ending
/// with the week of `today`, and how much happened on each day.
class ActivityHeatmapData {
  ActivityHeatmapData._(this.start, this.today, this.weeks, this.counts)
    : maxCount = counts.values.fold<int>(1, math.max);

  /// Counts [activity] per day for the [weeks] weeks ending with [now]'s.
  factory ActivityHeatmapData.from(
    Iterable<DateTime> activity, {
    required DateTime now,
    int weeks = 26,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    // Start on the Monday (weeks - 1) weeks before this week's Monday,
    // counted in calendar days so a DST change does not shift it.
    final start = DateTime(
      today.year,
      today.month,
      today.day - (today.weekday - 1) - (weeks - 1) * 7,
    );
    final counts = <String, int>{};
    for (final at in activity) {
      final key = sagittarixDayStamp(at);
      counts[key] = (counts[key] ?? 0) + 1;
    }
    return ActivityHeatmapData._(start, today, weeks, counts);
  }

  final DateTime start;
  final DateTime today;
  final int weeks;
  final Map<String, int> counts;
  final int maxCount;

  DateTime day(int week, int weekday) =>
      DateTime(start.year, start.month, start.day + week * 7 + weekday);

  int countOn(DateTime day) => counts[sagittarixDayStamp(day)] ?? 0;

  /// Days with any activity inside the drawn range.
  int get activeDays {
    var active = 0;
    for (var i = 0; i < weeks * 7; i++) {
      if (countOn(DateTime(start.year, start.month, start.day + i)) > 0) {
        active++;
      }
    }
    return active;
  }
}

/// A GitHub-style activity grid for the last [weeks] weeks: one square per
/// day, brighter in the accent the more happened. Days in [frozenDays]
/// (day stamps where a streak freeze was used) show icy blue when empty.
class ActivityHeatmap extends StatelessWidget {
  const ActivityHeatmap({
    super.key,
    required this.activity,
    required this.caption,
    this.frozenDays = const {},
    this.title = 'Activity',
    this.weeks = 26,
    this.now,
  });

  /// One entry per thing done; the app picks what counts.
  final Iterable<DateTime> activity;

  /// What a square counts, after "N active day(s) in the last 6 months · ".
  final String caption;
  final Set<String> frozenDays;
  final String title;
  final int weeks;

  /// Defaults to the current time; set in tests.
  final DateTime? now;

  static const _frozen = Color(0x667DD3FC);
  static const _empty = Color(0x14FFFFFF);

  @override
  Widget build(BuildContext context) {
    final data = ActivityHeatmapData.from(
      activity,
      now: now ?? DateTime.now(),
      weeks: weeks,
    );
    return GlassSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            '${data.activeDays} active day(s) in the last 6 months · $caption',
            style: const TextStyle(color: SagittarixColors.muted),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final cell = math.max(
                6.0,
                math.min(16.0, (constraints.maxWidth - (weeks - 1) * 3) / weeks),
              );
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                reverse: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var w = 0; w < weeks; w++)
                      Padding(
                        padding: EdgeInsets.only(right: w == weeks - 1 ? 0 : 3),
                        child: Column(
                          children: [
                            for (var d = 0; d < 7; d++)
                              _square(data, data.day(w, d), cell),
                          ],
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _square(ActivityHeatmapData data, DateTime day, double cell) {
    final key = sagittarixDayStamp(day);
    final count = data.countOn(day);
    final future = day.isAfter(data.today);
    final frozen = frozenDays.contains(key);
    return Tooltip(
      message: '$key · $count${frozen ? ' · freeze used' : ''}',
      child: Container(
        width: cell,
        height: cell,
        margin: const EdgeInsets.only(bottom: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(3),
          color: future
              ? Colors.transparent
              : frozen && count == 0
              ? _frozen
              : count == 0
              ? _empty
              : sagittarixAccent.withValues(
                  alpha: .25 + .75 * count / data.maxCount,
                ),
        ),
      ),
    );
  }
}
