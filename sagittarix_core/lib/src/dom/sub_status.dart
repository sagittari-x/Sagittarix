// What a Dom sees of their sub: the summary a sagitt.puppy or sagitt.kitty
// hub hands a paired Sagitt.Dom at /status. Never the full app state.

import 'dom_commands.dart';

DateTime? _date(Object? value) =>
    value == null ? null : DateTime.tryParse('$value')?.toLocal();

int _int(Object? value, [int fallback = 0]) =>
    (value as num?)?.toInt() ?? fallback;

/// The sub's app. [id] is what travels in the status.
enum SubApp {
  puppy('puppy', 'sagitt.puppy', 'puppy', 'Chastity', 'Locked'),
  kitty('kitty', 'sagitt.kitty', 'kitty', 'Denial', 'Denied');

  const SubApp(
    this.id,
    this.appName,
    this.pet,
    this.sessionName,
    this.sessionState,
  );

  final String id;
  final String appName;
  final String pet;

  /// What a session is called in that app, and what the sub is during one.
  final String sessionName;
  final String sessionState;

  static SubApp byId(Object? id) =>
      values.firstWhere((app) => app.id == id, orElse: () => SubApp.puppy);
}

class SubTask {
  const SubTask({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.intensity,
    required this.minutes,
    required this.xp,
  });

  final String id;
  final String title;
  final String description;
  final String category;
  final int intensity;
  final int minutes;
  final int xp;

  factory SubTask.fromJson(Map<String, dynamic> json) => SubTask(
    id: '${json['id'] ?? ''}',
    title: '${json['title'] ?? ''}',
    description: '${json['description'] ?? ''}',
    category: '${json['category'] ?? ''}',
    intensity: _int(json['intensity'], 1),
    minutes: _int(json['minutes']),
    xp: _int(json['xp']),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'category': category,
    'intensity': intensity,
    'minutes': minutes,
    'xp': xp,
  };
}

class ActiveTask {
  const ActiveTask(
    this.task,
    this.startedAt, {
    this.byDom = false,
    this.penalty = '',
  });

  final SubTask task;
  final DateTime startedAt;

  /// Assigned by the Dom rather than drawn by the app.
  final bool byDom;

  /// What skipping it costs, as the app words it ('' when nothing).
  final String penalty;

  DateTime get dueAt => startedAt.add(Duration(minutes: task.minutes));

  factory ActiveTask.fromJson(Map<String, dynamic> json) => ActiveTask(
    SubTask.fromJson(Map<String, dynamic>.from(json['task'] as Map)),
    _date(json['started_at']) ?? DateTime.now(),
    byDom: json['by_dom'] == true,
    penalty: '${json['penalty'] ?? ''}',
  );

  Map<String, Object?> toJson() => {
    'task': task.toJson(),
    'started_at': startedAt.toUtc().toIso8601String(),
    'by_dom': byDom,
    'penalty': penalty,
  };
}

class LockEvent {
  const LockEvent(this.at, this.minutes, this.reason, {this.byDom = false});

  final DateTime at;

  /// Time added (positive) or removed (negative).
  final int minutes;
  final String reason;
  final bool byDom;

  factory LockEvent.fromJson(Map<String, dynamic> json) => LockEvent(
    _date(json['at']) ?? DateTime.now(),
    _int(json['minutes']),
    '${json['reason'] ?? ''}',
    byDom: json['by_dom'] == true,
  );

  Map<String, Object?> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'minutes': minutes,
    'reason': reason,
    'by_dom': byDom,
  };
}

class LockSession {
  const LockSession({
    required this.startedAt,
    required this.plannedEnd,
    required this.hiddenFromSub,
    required this.events,
    this.releaseRequested = false,
    this.onBreak = false,
  });

  final DateTime startedAt;

  /// Null for an open session without a release time.
  final DateTime? plannedEnd;

  /// The sub cannot see when it ends; the Dom always can.
  final bool hiddenFromSub;
  final List<LockEvent> events;

  /// The sub asked to be released early and waits for the Dom.
  final bool releaseRequested;

  /// Hygiene break (puppy) or breather (kitty) in progress.
  final bool onBreak;

  /// Minutes added minus minutes removed over the session.
  int get penaltyMinutes => events.fold(0, (sum, e) => sum + e.minutes);

  LockSession copyWith({
    DateTime? plannedEnd,
    bool? hiddenFromSub,
    List<LockEvent>? events,
    bool? releaseRequested,
  }) => LockSession(
    startedAt: startedAt,
    plannedEnd: plannedEnd ?? this.plannedEnd,
    hiddenFromSub: hiddenFromSub ?? this.hiddenFromSub,
    events: events ?? this.events,
    releaseRequested: releaseRequested ?? this.releaseRequested,
    onBreak: onBreak,
  );

  factory LockSession.fromJson(Map<String, dynamic> json) => LockSession(
    startedAt: _date(json['started_at']) ?? DateTime.now(),
    plannedEnd: _date(json['planned_end']),
    hiddenFromSub: json['hidden_from_sub'] == true,
    events: [
      for (final e in json['events'] as List? ?? const [])
        LockEvent.fromJson(Map<String, dynamic>.from(e as Map)),
    ],
    releaseRequested: json['release_requested'] == true,
    onBreak: json['on_break'] == true,
  );

  Map<String, Object?> toJson() => {
    'started_at': startedAt.toUtc().toIso8601String(),
    'planned_end': plannedEnd?.toUtc().toIso8601String(),
    'hidden_from_sub': hiddenFromSub,
    'events': [for (final e in events) e.toJson()],
    'release_requested': releaseRequested,
    'on_break': onBreak,
  };
}

class ToyState {
  const ToyState({
    required this.connected,
    required this.name,
    required this.backend,
    required this.limit,
    this.level = 0,
  });

  final bool connected;
  final String name;
  final String backend;

  /// The sub's own power cap (0–1); the Dom can never go above it.
  final double limit;

  /// Current level (0–1).
  final double level;

  factory ToyState.fromJson(Map<String, dynamic> json) => ToyState(
    connected: json['connected'] == true,
    name: '${json['name'] ?? ''}',
    backend: '${json['backend'] ?? ''}',
    limit: (json['limit'] as num?)?.toDouble() ?? 1,
    level: (json['level'] as num?)?.toDouble() ?? 0,
  );

  Map<String, Object?> toJson() => {
    'connected': connected,
    'name': name,
    'backend': backend,
    'limit': limit,
    'level': level,
  };
}

/// [safety]: the sub used their safeword, emergency release or panic, or
/// missed a check-in. The Dom is told at once; it never costs the sub.
enum HistoryKind {
  done,
  skipped,
  expired,
  punishment,
  reward,
  lock,
  dom,
  safety,
}

class HistoryEntry {
  const HistoryEntry(this.at, this.kind, this.text, {this.proofId = ''});

  final DateTime at;
  final HistoryKind kind;
  final String text;

  /// Set when the sub attached a picture as proof; the Dom asks for it with
  /// `DomLink.proof`.
  final String proofId;

  factory HistoryEntry.fromJson(Map<String, dynamic> json) => HistoryEntry(
    _date(json['at']) ?? DateTime.now(),
    HistoryKind.values.firstWhere(
      (kind) => kind.name == json['kind'],
      orElse: () => HistoryKind.done,
    ),
    '${json['text'] ?? ''}',
    proofId: '${json['proof_id'] ?? ''}',
  );

  Map<String, Object?> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'kind': kind.name,
    'text': text,
    if (proofId.isNotEmpty) 'proof_id': proofId,
  };
}

/// The sub's last 7 days, for the Dom's verdict.
class SubWeek {
  const SubWeek({
    this.done = 0,
    this.skipped = 0,
    this.expired = 0,
    this.lockedMinutes = 0,
    this.trainings = 0,
  });

  final int done;
  final int skipped;
  final int expired;

  /// Time spent in lock / denial sessions over the 7 days.
  final int lockedMinutes;
  final int trainings;

  /// Share of tasks done out of all that ended, 0–100; null without tasks.
  int? get obedience {
    final all = done + skipped + expired;
    return all == 0 ? null : (100 * done / all).round();
  }

  factory SubWeek.fromJson(Map<String, dynamic> json) => SubWeek(
    done: _int(json['done']),
    skipped: _int(json['skipped']),
    expired: _int(json['expired']),
    lockedMinutes: _int(json['locked_minutes']),
    trainings: _int(json['trainings']),
  );

  Map<String, Object?> toJson() => {
    'done': done,
    'skipped': skipped,
    'expired': expired,
    'locked_minutes': lockedMinutes,
    'trainings': trainings,
  };
}

/// Everything the Dom sees of the sub at one moment.
class SubStatus {
  const SubStatus({
    required this.name,
    required this.app,
    required this.device,
    required this.level,
    required this.xp,
    required this.xpForNext,
    required this.coins,
    required this.streak,
    required this.doneToday,
    required this.dailyGoal,
    required this.activity,
    required this.counters,
    this.task,
    this.session,
    this.toy,
    this.recent = const [],
    this.queue = const [],
    this.suggestions = const [],
    this.rules = const [],
    this.profile = '',
    this.begging = const {},
    this.week,
    this.scheduled = const [],
    this.checkInHours = 0,
    this.lastCheckIn,
    this.at,
  });

  final String name;
  final SubApp app;
  final String device;
  final int level;
  final int xp;
  final int xpForNext;
  final int coins;
  final int streak;
  final int doneToday;
  final int dailyGoal;

  /// What the sub is doing right now, as the app reports it.
  final String activity;

  /// Today's counters, e.g. leaked / cock mind or slipped / needy.
  final Map<String, int> counters;
  final ActiveTask? task;
  final LockSession? session;
  final ToyState? toy;

  /// Latest history, newest first.
  final List<HistoryEntry> recent;

  /// Tasks the Dom queued, next first.
  final List<SubTask> queue;

  /// The Dom's suggestions and how the sub answered them, newest first.
  final List<Suggestion> suggestions;

  /// The Dom's standing rules, enforced by the sub's app.
  final List<DomRule> rules;

  /// The sub's play profile ('hard', 'extreme'; '' when unknown).
  final String profile;

  /// What the sub is begging for right now, and since when.
  final Map<SubBeg, DateTime> begging;

  /// The last 7 days in numbers; null from an older app.
  final SubWeek? week;

  /// Orders the Dom planned, soonest first.
  final List<ScheduledOrder> scheduled;

  /// During a session the sub checks in this often (0 = off).
  final int checkInHours;
  final DateTime? lastCheckIn;

  /// When the next check-in is due, while one is asked for.
  DateTime? get checkInDue => checkInHours == 0 || session == null
      ? null
      : lastCheckIn?.add(Duration(hours: checkInHours));

  /// When the hub built this status.
  final DateTime? at;

  factory SubStatus.fromJson(Map<String, dynamic> json) => SubStatus(
    name: '${json['name'] ?? ''}',
    app: SubApp.byId(json['app']),
    device: '${json['device'] ?? ''}',
    level: _int(json['level'], 1),
    xp: _int(json['xp']),
    xpForNext: _int(json['xp_for_next']),
    coins: _int(json['coins']),
    streak: _int(json['streak']),
    doneToday: _int(json['done_today']),
    dailyGoal: _int(json['daily_goal']),
    activity: '${json['activity'] ?? ''}',
    counters: {
      for (final e in (json['counters'] as Map? ?? const {}).entries)
        '${e.key}': _int(e.value),
    },
    task: json['task'] is Map
        ? ActiveTask.fromJson(Map<String, dynamic>.from(json['task'] as Map))
        : null,
    session: json['session'] is Map
        ? LockSession.fromJson(
            Map<String, dynamic>.from(json['session'] as Map),
          )
        : null,
    toy: json['toy'] is Map
        ? ToyState.fromJson(Map<String, dynamic>.from(json['toy'] as Map))
        : null,
    recent: [
      for (final e in json['recent'] as List? ?? const [])
        HistoryEntry.fromJson(Map<String, dynamic>.from(e as Map)),
    ],
    queue: [
      for (final e in json['queue'] as List? ?? const [])
        SubTask.fromJson(Map<String, dynamic>.from(e as Map)),
    ],
    suggestions: [
      for (final e in json['suggestions'] as List? ?? const [])
        Suggestion.fromJson(Map<String, dynamic>.from(e as Map)),
    ],
    rules: [
      for (final e in json['rules'] as List? ?? const [])
        DomRule.fromJson(Map<String, dynamic>.from(e as Map)),
    ],
    profile: '${json['profile'] ?? ''}',
    begging: {
      for (final e in (json['begging'] as Map? ?? const {}).entries)
        ?SubBeg.byName(e.key): _date(e.value) ?? DateTime.now(),
    },
    week: json['week'] is Map
        ? SubWeek.fromJson(Map<String, dynamic>.from(json['week'] as Map))
        : null,
    scheduled: [
      for (final e in json['scheduled'] as List? ?? const [])
        ?_scheduled(e),
    ],
    checkInHours: _int(json['check_in_hours']),
    lastCheckIn: _date(json['last_check_in']),
    at: _date(json['at']),
  );

  Map<String, Object?> toJson() => {
    'name': name,
    'app': app.id,
    'device': device,
    'level': level,
    'xp': xp,
    'xp_for_next': xpForNext,
    'coins': coins,
    'streak': streak,
    'done_today': doneToday,
    'daily_goal': dailyGoal,
    'activity': activity,
    'counters': counters,
    'task': task?.toJson(),
    'session': session?.toJson(),
    'toy': toy?.toJson(),
    'recent': [for (final e in recent) e.toJson()],
    'queue': [for (final e in queue) e.toJson()],
    'suggestions': [for (final e in suggestions) e.toJson()],
    'rules': [for (final e in rules) e.toJson()],
    'profile': profile,
    'begging': {
      for (final e in begging.entries)
        e.key.name: e.value.toUtc().toIso8601String(),
    },
    'week': week?.toJson(),
    'scheduled': [for (final e in scheduled) e.toJson()],
    'check_in_hours': checkInHours,
    'last_check_in': lastCheckIn?.toUtc().toIso8601String(),
    'at': at?.toUtc().toIso8601String(),
  };

  /// An order of a kind this app does not know yet is left out.
  static ScheduledOrder? _scheduled(Object? json) {
    try {
      return ScheduledOrder.fromJson(Map<String, dynamic>.from(json as Map));
    } catch (_) {
      return null;
    }
  }
}
