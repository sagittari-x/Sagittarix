// Read-only import of the user's own sissy-academy.com save file.
//
// Only progress/profile state is kept. Chat memories, notifications, media,
// developer settings and any auth data in the save are deliberately ignored.

import 'dart:convert';

const sissyAcademyXpPerClass = 50;

class SaClass {
  const SaClass({
    required this.id,
    required this.timesAttended,
    required this.completed,
    this.lastAttendedAt,
  });

  final String id;
  final int timesAttended;
  final bool completed;
  final DateTime? lastAttendedAt;

  factory SaClass.fromJson(Map<String, dynamic> json) => SaClass(
    id: json['id'] as String,
    timesAttended: (json['times_attended'] as num?)?.toInt() ?? 0,
    completed: json['completed'] as bool? ?? false,
    lastAttendedAt: _date(json['last_attended_at']),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'times_attended': timesAttended,
    'completed': completed,
    'last_attended_at': lastAttendedAt?.toIso8601String(),
  };
}

class SaCourse {
  const SaCourse({
    required this.id,
    required this.completed,
    this.joinedAt,
    this.completedAt,
  });

  final String id;
  final bool completed;
  final DateTime? joinedAt;
  final DateTime? completedAt;

  factory SaCourse.fromJson(Map<String, dynamic> json) => SaCourse(
    id: json['id'] as String,
    completed: json['completed'] as bool? ?? false,
    joinedAt: _date(json['joined_at']),
    completedAt: _date(json['completed_at']),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'completed': completed,
    'joined_at': joinedAt?.toIso8601String(),
    'completed_at': completedAt?.toIso8601String(),
  };
}

class SaGoal {
  const SaGoal({
    required this.title,
    required this.description,
    required this.status,
    this.createdAt,
  });

  final String title;
  final String description;
  final String status;
  final DateTime? createdAt;

  factory SaGoal.fromJson(Map<String, dynamic> json) => SaGoal(
    title: json['title'] as String? ?? '',
    description: json['description'] as String? ?? '',
    status: json['status'] as String? ?? '',
    createdAt: _date(json['created_at']),
  );

  Map<String, Object?> toJson() => {
    'title': title,
    'description': description,
    'status': status,
    'created_at': createdAt?.toIso8601String(),
  };
}

class SissyAcademyProfile {
  const SissyAcademyProfile({
    required this.importedAt,
    this.gameVersion = '',
    this.playerName = '',
    this.playerRole = '',
    this.playerPronouns = '',
    this.degrees = const [],
    this.courses = const [],
    this.classes = const [],
    this.clubs = const [],
    this.credits = 0,
    this.punishmentsCompleted = 0,
    this.tasksCompleted = 0,
    this.dailyCheckIns = const [],
    this.chastityCheckIns = const [],
    this.lockedSince,
    this.locktoberStart,
    this.locktoberDays = 0,
    this.locktoberCheckIns = 0,
    this.locktoberTasksDone = 0,
    this.locktoberTasksTotal = 0,
    this.locktoberPoints = 0,
    this.goals = const [],
  });

  final DateTime importedAt;
  final String gameVersion;
  final String playerName;
  final String playerRole;
  final String playerPronouns;
  final List<String> degrees;
  final List<SaCourse> courses;
  final List<SaClass> classes;
  final List<String> clubs;
  final double credits;
  final int punishmentsCompleted;
  final int tasksCompleted;
  final List<String> dailyCheckIns;
  final List<String> chastityCheckIns;
  final DateTime? lockedSince;
  final String? locktoberStart;
  final int locktoberDays;
  final int locktoberCheckIns;
  final int locktoberTasksDone;
  final int locktoberTasksTotal;
  final int locktoberPoints;
  final List<SaGoal> goals;

  int get completedClasses => classes.where((c) => c.completed).length;
  int get completedCourses => courses.where((c) => c.completed).length;

  /// Consecutive check-in days ending on the latest check-in.
  int get checkInStreak {
    if (dailyCheckIns.isEmpty) return 0;
    final days =
        dailyCheckIns
            .map(DateTime.tryParse)
            .whereType<DateTime>()
            .toSet()
            .toList()
          ..sort();
    var streak = 1;
    for (var i = days.length - 1; i > 0; i--) {
      if (days[i].difference(days[i - 1]).inDays == 1) {
        streak++;
      } else {
        break;
      }
    }
    return streak;
  }

  factory SissyAcademyProfile.fromJson(
    Map<String, dynamic> json,
  ) => SissyAcademyProfile(
    importedAt: _date(json['imported_at']) ?? DateTime.now(),
    gameVersion: json['game_version'] as String? ?? '',
    playerName: json['player_name'] as String? ?? '',
    playerRole: json['player_role'] as String? ?? '',
    playerPronouns: json['player_pronouns'] as String? ?? '',
    degrees: _strings(json['degrees']),
    courses: _list(json['courses'], SaCourse.fromJson),
    classes: _list(json['classes'], SaClass.fromJson),
    clubs: _strings(json['clubs']),
    credits: (json['credits'] as num?)?.toDouble() ?? 0,
    punishmentsCompleted: (json['punishments_completed'] as num?)?.toInt() ?? 0,
    tasksCompleted: (json['tasks_completed'] as num?)?.toInt() ?? 0,
    dailyCheckIns: _strings(json['daily_check_ins']),
    chastityCheckIns: _strings(json['chastity_check_ins']),
    lockedSince: _date(json['locked_since']),
    locktoberStart: json['locktober_start'] as String?,
    locktoberDays: (json['locktober_days'] as num?)?.toInt() ?? 0,
    locktoberCheckIns: (json['locktober_check_ins'] as num?)?.toInt() ?? 0,
    locktoberTasksDone: (json['locktober_tasks_done'] as num?)?.toInt() ?? 0,
    locktoberTasksTotal: (json['locktober_tasks_total'] as num?)?.toInt() ?? 0,
    locktoberPoints: (json['locktober_points'] as num?)?.toInt() ?? 0,
    goals: _list(json['goals'], SaGoal.fromJson),
  );

  Map<String, Object?> toJson() => {
    'imported_at': importedAt.toIso8601String(),
    'game_version': gameVersion,
    'player_name': playerName,
    'player_role': playerRole,
    'player_pronouns': playerPronouns,
    'degrees': degrees,
    'courses': courses.map((c) => c.toJson()).toList(),
    'classes': classes.map((c) => c.toJson()).toList(),
    'clubs': clubs,
    'credits': credits,
    'punishments_completed': punishmentsCompleted,
    'tasks_completed': tasksCompleted,
    'daily_check_ins': dailyCheckIns,
    'chastity_check_ins': chastityCheckIns,
    'locked_since': lockedSince?.toIso8601String(),
    'locktober_start': locktoberStart,
    'locktober_days': locktoberDays,
    'locktober_check_ins': locktoberCheckIns,
    'locktober_tasks_done': locktoberTasksDone,
    'locktober_tasks_total': locktoberTasksTotal,
    'locktober_points': locktoberPoints,
    'goals': goals.map((g) => g.toJson()).toList(),
  };
}

/// Parses a raw sissy-academy.com save (exported JSON or the redux-persist
/// localStorage value) into our own minimal profile.
SissyAcademyProfile parseSissyAcademySave(Object? decoded, DateTime now) {
  final root = _map(decoded);
  if (root == null) {
    throw const FormatException('The save file is not a JSON object.');
  }
  // redux-persist stores each slice as a JSON string; unwrap if needed.
  Map<String, dynamic>? slice(String key) {
    final value = root[key];
    if (value is String) {
      try {
        return _map(jsonDecode(value));
      } on FormatException {
        return null;
      }
    }
    return _map(value);
  }

  final degrees = slice('degrees');
  final courses = slice('courses');
  final classes = slice('classes');
  final settings = slice('settings');
  if (degrees == null && courses == null && classes == null) {
    throw const FormatException(
      'This does not look like a Sissy Academy save (no degrees, courses or classes).',
    );
  }

  final degreeIds = <String>[
    for (final entry in (_map(degrees?['userDegrees']) ?? const {}).entries)
      if (_map(entry.value)?['isActive'] != false) entry.key,
  ];

  final courseList = <SaCourse>[
    for (final entry in (_map(courses?['userCourses']) ?? const {}).entries)
      SaCourse(
        id: entry.key,
        completed: _map(entry.value)?['isCompleted'] == true,
        joinedAt: _date(_map(entry.value)?['joinedDate']),
        completedAt: _date(_map(entry.value)?['completedDate']),
      ),
  ];

  final classList = <SaClass>[
    for (final entry in (_map(classes?['userClasses']) ?? const {}).entries)
      SaClass(
        id: entry.key,
        timesAttended:
            (_map(entry.value)?['timesAttended'] as num?)?.toInt() ?? 0,
        completed: _map(entry.value)?['isCompleted'] == true,
        lastAttendedAt: _date(_map(entry.value)?['lastAttendedDate']),
      ),
  ];

  final clubs = <String>[
    for (final entry
        in (_map(slice('clubs')?['currentClubs']) ?? const {}).entries)
      if (_map(entry.value)?['isActive'] != false) entry.key,
  ];

  final tasks = slice('tasks');
  var tasksCompleted = 0;
  for (final item in (tasks?['completed'] as List?) ?? const []) {
    tasksCompleted += (_map(item)?['completions'] as num?)?.toInt() ?? 1;
  }

  final checkIns = slice('dailyCheckIn');

  // Chastity start: when a chastity item was equipped, falling back to the
  // most recent calendar lock session.
  DateTime? lockedSince;
  for (final item
      in (slice('inventory')?['equippedItems'] as List?) ?? const []) {
    final map = _map(item);
    final id = map?['id'] as String? ?? '';
    if (!id.startsWith('CHASTITY_')) continue;
    final at = _date(map?['equippedTimestamp']);
    if (at != null && (lockedSince == null || at.isBefore(lockedSince))) {
      lockedSince = at;
    }
  }

  final run = _map(slice('locktoberCalendar')?['run']);
  if (lockedSince == null) {
    final sessions = (run?['lockSessions'] as List?) ?? const [];
    for (final session in sessions) {
      final map = _map(session);
      if (map?['unlockedAt'] != null) continue;
      lockedSince = _date(map?['lockedAt']) ?? lockedSince;
    }
  }

  var ltDone = 0, ltTotal = 0, ltPoints = 0;
  final ltDays = (run?['days'] as List?) ?? const [];
  for (final day in ltDays) {
    for (final task in (_map(day)?['tasks'] as List?) ?? const []) {
      final map = _map(task);
      if (map == null) continue;
      ltTotal++;
      if (map['status'] == 'done') {
        ltDone++;
        ltPoints += (map['points'] as num?)?.toInt() ?? 0;
      }
    }
  }

  final goals = <SaGoal>[];
  final goalMap = _map(_map(slice('aiChatGoals'))?['goals']) ?? const {};
  for (final list in goalMap.values) {
    for (final goal in (list as List?) ?? const []) {
      final map = _map(goal);
      if (map == null) continue;
      final title = (map['title'] as String? ?? '').trim();
      if (title.isEmpty) continue;
      goals.add(
        SaGoal(
          title: title,
          description: (map['description'] as String? ?? '').trim(),
          status: map['status'] as String? ?? '',
          createdAt: _date(map['createdAt']),
        ),
      );
    }
  }

  return SissyAcademyProfile(
    importedAt: now,
    gameVersion: settings?['gameVersion']?.toString() ?? '',
    playerName: (settings?['playerName'] as String? ?? '').trim(),
    playerRole: (settings?['playerRole'] as String? ?? '').trim(),
    playerPronouns: (settings?['playerPronouns'] as String? ?? '').trim(),
    degrees: degreeIds,
    courses: courseList,
    classes: classList,
    clubs: clubs,
    credits: (_map(slice('credits'))?['current'] as num?)?.toDouble() ?? 0,
    punishmentsCompleted:
        (slice('punishments')?['completedNumber'] as num?)?.toInt() ?? 0,
    tasksCompleted: tasksCompleted,
    dailyCheckIns: _strings(checkIns?['dailyCheckIns']),
    chastityCheckIns: _strings(checkIns?['chastityCheckIns']),
    lockedSince: lockedSince,
    locktoberStart: run?['startDate'] as String?,
    locktoberDays: ltDays.length,
    locktoberCheckIns: ((run?['checkIns'] as List?) ?? const []).length,
    locktoberTasksDone: ltDone,
    locktoberTasksTotal: ltTotal,
    locktoberPoints: ltPoints,
    goals: goals,
  );
}

/// `CLASS_BARRIERHOLDING` → `Barrierholding`, `COURSE_PLAP_MECHANICS` →
/// `Plap Mechanics`, `CLASS_ANAL1` → `Anal 1`.
String prettySaId(String id) {
  var text = id.replaceFirst(RegExp(r'^(DEGREE|COURSE|CLASS|CLUB)_'), '');
  text = text.replaceAllMapped(RegExp(r'(\D)(\d+)$'), (m) => '${m[1]} ${m[2]}');
  return text
      .split('_')
      .where((part) => part.isNotEmpty)
      .map((part) => part[0].toUpperCase() + part.substring(1).toLowerCase())
      .join(' ');
}

Map<String, dynamic>? _map(Object? value) {
  if (value is Map) return Map<String, dynamic>.from(value);
  return null;
}

List<String> _strings(Object? value) =>
    value is List ? value.map((e) => e.toString()).toList() : const [];

List<T> _list<T>(Object? raw, T Function(Map<String, dynamic>) decode) {
  if (raw is! List) return const [];
  return [
    for (final item in raw)
      if (item is Map) decode(Map<String, dynamic>.from(item)),
  ];
}

DateTime? _date(Object? value) {
  if (value is num && value > 0) {
    return DateTime.fromMillisecondsSinceEpoch(value.toInt());
  }
  if (value is String && value.isNotEmpty) return DateTime.tryParse(value);
  return null;
}
