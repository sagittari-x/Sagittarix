import 'package:flutter/material.dart';
import 'package:sagittarix_core/dom_link.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../data/ecosystem.dart';
import '../ui/widget_shell.dart';
import 'module.dart';

const _rows = NumberSetting(
  'rows',
  'Rows shown',
  min: 3,
  max: 8,
  fallback: 5,
);

final tasksModule = WidgetModule(
  id: 'tasks',
  name: 'Today',
  about: 'What you did today and what still waits.',
  icon: Icons.checklist_rounded,
  cols: 3,
  rows: 3,
  need: ModuleNeed.app,
  settings: const [_rows],
  build: (c) => TasksWidget(
    s: c.s,
    e: c.e,
    neutral: c.neutral,
    maxRows: c.data.number(_rows),
  ),
);

class TasksWidget extends StatelessWidget {
  const TasksWidget({
    super.key,
    required this.s,
    required this.e,
    required this.neutral,
    required this.maxRows,
  });

  final EcosystemState s;
  final Ecosystem e;
  final bool neutral;
  final int maxRows;

  @override
  Widget build(BuildContext context) {
    final app = s.app;
    if (app == null) {
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WidgetHeader('Today'),
          SizedBox(height: 12),
          MutedText('No tasks yet'),
        ],
      );
    }
    final sub = app.subStatus;
    final count = '${sub.doneToday} / ${sub.dailyGoal}';
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => e.open(app.app),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WidgetHeader('Today', trailing: count),
          const SizedBox(height: 10),
          if (neutral) ..._summary(sub, count) else ..._list(context, sub, app.app),
        ],
      ),
    );
  }

  List<Widget> _summary(SubStatus sub, String count) {
    final next = sub.checkInHours > 0 && sub.lastCheckIn != null
        ? sub.lastCheckIn!.add(Duration(hours: sub.checkInHours))
        : null;
    return [
      Text(count, style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900)),
      const MutedText('done today'),
      const SizedBox(height: 10),
      WidgetBar(sub.dailyGoal > 0 ? sub.doneToday / sub.dailyGoal : 0, motion: false),
      const Spacer(),
      if (next != null)
        Row(
          children: [
            const Icon(Icons.schedule_rounded, size: 15, color: SagittarixColors.ink),
            const SizedBox(width: 6),
            Text('Next · ${hhmm(next)}', style: const TextStyle(fontSize: 12)),
          ],
        ),
    ];
  }

  List<Widget> _list(BuildContext context, SubStatus sub, String appId) {
    final today = DateTime.now();
    bool isToday(DateTime t) {
      final l = t.toLocal();
      return l.year == today.year && l.month == today.month && l.day == today.day;
    }

    final rows = <(String, bool)>[
      for (final h in sub.recent)
        if (h.kind == HistoryKind.done && isToday(h.at)) (h.text, true),
      if (sub.task case final t?) ('${t.task.title} · ${t.task.minutes} min', false),
      for (final q in sub.queue) (q.title, false),
    ];
    final accent = Theme.of(context).colorScheme.primary;
    return [
      Expanded(
        child: rows.isEmpty
            ? const MutedText('Nothing planned')
            : ClipRect(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (text, done) in rows.take(maxRows))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: [
                            Icon(
                              done ? Icons.check_circle_rounded : Icons.circle_outlined,
                              size: 18,
                              color: done ? accent : SagittarixColors.muted,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                text,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: done ? SagittarixColors.muted : SagittarixColors.ink,
                                  decoration: done ? TextDecoration.lineThrough : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
      ),
      Text(
        'Open $appId →',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: accentLight(accent),
        ),
      ),
    ];
  }
}
