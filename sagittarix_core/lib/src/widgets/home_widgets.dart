// Android home screen widgets of sagitt.puppy and sagitt.kitty. They are drawn
// by HomeWidgets.kt, also while the app is closed, so the app hands them
// everything as one json. A widget never writes the app's own data: a tap and a
// chosen phrase wait under their own keys until the app picks them up.
import 'dart:convert';
import 'dart:ui';

import '../dom/sub_status.dart';
import '../ui/sagittarix_theme.dart';
import 'widget_bridge.dart';

/// Keys in the storage of the home_widget plugin, shared with HomeWidgets.kt.
const homeWidgetStateKey = 'sagittarix_state';
const homeWidgetTapKey = 'sagittarix_tap';
const homeWidgetPhraseKey = 'sagittarix_phrase';

/// Widgets that show the app's state (Denial and Permission keep their own).
const homeWidgetClasses = [
  'com.sagittarix.core.PhraseWidget',
  'com.sagittarix.core.LevelWidget',
  'com.sagittarix.core.TodayWidget',
  'com.sagittarix.core.TimerWidget',
  'com.sagittarix.core.DenialWidget',
  'com.sagittarix.core.PermissionWidget',
];

/// What the widgets show. [streaks] starts with today: when each of the app's
/// days begins and the streak then, if nothing more gets done.
String homeWidgetState(
  WidgetSnapshot s, {
  required bool private,
  required List<(DateTime, int)> streaks,
}) {
  final sub = s.subStatus;
  final session = sub.session;
  final task = sub.task;
  Map<String, Object?> timer(String label, DateTime start, DateTime? end, bool hidden) => {
    'label': private ? 'Timer' : label,
    'start': start.millisecondsSinceEpoch,
    'end': hidden ? null : end?.millisecondsSinceEpoch,
    'hidden': hidden,
  };
  Map<String, Object?> row(String text, bool done) => {'text': text, 'done': done};
  return jsonEncode({
    'private': private,
    'accent': accentLight(Color(s.accent)).toARGB32(),
    'phrase': private ? null : s.phrase?.toJson(),
    'phrases': [if (!private) for (final p in s.phrases) p.toJson()],
    'level': sub.level,
    'xp': sub.xp,
    'xp_for_next': sub.xpForNext,
    'goal': sub.dailyGoal,
    'days': [
      for (final (i, (from, streak)) in streaks.indexed)
        {
          'from': from.millisecondsSinceEpoch,
          'done': i == 0 ? sub.doneToday : 0,
          'streak': streak,
        },
    ],
    'rows': [
      if (!private) ...[
        for (final h in sub.recent)
          if (h.kind == HistoryKind.done && !h.at.isBefore(streaks.first.$1))
            row(h.text, true),
        if (task != null) row('${task.task.title} · ${task.task.minutes} min', false),
        for (final q in sub.queue) row(q.title, false),
      ],
    ],
    'timer': session != null
        ? timer(
            sub.app.sessionName,
            session.startedAt,
            session.plannedEnd,
            session.hiddenFromSub,
          )
        : task != null
        ? timer('Task', task.startedAt, task.dueAt, false)
        : null,
  });
}

/// Where a tap on a widget leads: a section of the app, or 'stop'. Null for one
/// older than a minute, so a STOP the app never got to is not replayed later.
String? homeWidgetTap(String? raw, DateTime now) {
  final parts = raw?.split('|') ?? const [];
  final at = parts.length == 2 ? int.tryParse(parts[1]) : null;
  if (at == null) return null;
  final age = now.difference(DateTime.fromMillisecondsSinceEpoch(at));
  return age < const Duration(minutes: 1) ? parts[0] : null;
}
