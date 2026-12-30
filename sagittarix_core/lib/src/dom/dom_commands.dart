// What a Dom sends to their sub (stage D2) and the sub's lists the Dom picks
// from. Shared by Sagitt.Dom (sender) and sagitt.puppy / sagitt.kitty
// (DomInbox, the receiver).

import '../shared/shared_collection.dart';
import '../shared/shared_profile_card.dart';
import 'sub_status.dart';

DateTime? _date(Object? value) =>
    value == null ? null : DateTime.tryParse('$value')?.toLocal();

int _int(Object? value, [int fallback = 0]) =>
    (value as num?)?.toInt() ?? fallback;

/// A punishment or reward from the sub's own list.
class Discipline {
  const Discipline({
    required this.id,
    required this.title,
    required this.description,
    required this.punishment,
    this.minutes = 0,
    this.intensity = 2,
  });

  final String id;
  final String title;
  final String description;
  final bool punishment;
  final int minutes;
  final int intensity;

  factory Discipline.fromJson(Map<String, dynamic> json) => Discipline(
    id: '${json['id'] ?? ''}',
    title: '${json['title'] ?? ''}',
    description: '${json['description'] ?? ''}',
    punishment: json['punishment'] == true,
    minutes: _int(json['minutes']),
    intensity: _int(json['intensity'], 2),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'punishment': punishment,
    'minutes': minutes,
    'intensity': intensity,
  };
}

enum SuggestionKind { task, punishment, reward }

/// What happens once the sub accepts a suggestion.
enum OnApproval { activate, libraryOnly, queue }

enum SuggestionState { waiting, approved, refused }

/// A new task, punishment or reward the Dom wants; the sub must accept it.
class Suggestion {
  const Suggestion({
    required this.id,
    required this.kind,
    required this.title,
    required this.description,
    required this.onApproval,
    required this.sentAt,
    this.state = SuggestionState.waiting,
    this.intensity = 3,
    this.minutes = 30,
    this.answeredAt,
  });

  final String id;
  final SuggestionKind kind;
  final String title;
  final String description;
  final OnApproval onApproval;
  final DateTime sentAt;
  final SuggestionState state;
  final int intensity;

  /// How long the task (or punishment / reward) takes.
  final int minutes;
  final DateTime? answeredAt;

  Suggestion answer(bool approve, DateTime at) => Suggestion(
    id: id,
    kind: kind,
    title: title,
    description: description,
    onApproval: onApproval,
    sentAt: sentAt,
    state: approve ? SuggestionState.approved : SuggestionState.refused,
    intensity: intensity,
    minutes: minutes,
    answeredAt: at,
  );

  static T _byName<T extends Enum>(List<T> values, Object? name, T fallback) =>
      values.firstWhere((v) => v.name == name, orElse: () => fallback);

  factory Suggestion.fromJson(Map<String, dynamic> json) => Suggestion(
    id: '${json['id'] ?? ''}',
    kind: _byName(SuggestionKind.values, json['kind'], SuggestionKind.task),
    title: '${json['title'] ?? ''}',
    description: '${json['description'] ?? ''}',
    onApproval: _byName(
      OnApproval.values,
      json['on_approval'],
      OnApproval.activate,
    ),
    sentAt: _date(json['sent_at']) ?? DateTime.now(),
    state: _byName(
      SuggestionState.values,
      json['state'],
      SuggestionState.waiting,
    ),
    intensity: _int(json['intensity'], 3),
    minutes: _int(json['minutes'], 30),
    answeredAt: _date(json['answered_at']),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'title': title,
    'description': description,
    'on_approval': onApproval.name,
    'sent_at': sentAt.toUtc().toIso8601String(),
    'state': state.name,
    'intensity': intensity,
    'minutes': minutes,
    'answered_at': answeredAt?.toUtc().toIso8601String(),
  };
}

/// The sub's lists a Dom picks from. Fetched less often than the status.
class DomCatalog {
  const DomCatalog({
    required this.tasks,
    required this.discipline,
    this.sessionModes = const [],
    this.card,
    this.media = const [],
  });

  final List<SubTask> tasks;

  /// Videos from the sub's Library, favourites first.
  final List<DomMedia> media;
  final List<Discipline> discipline;

  /// How a session can be run in the sub's app ('Cage', 'Full denial'...).
  final List<String> sessionModes;

  /// The sub's profile card (photo, title, pinned trophies), when they have
  /// one.
  final SharedProfileCard? card;

  factory DomCatalog.fromJson(Map<String, dynamic> json) => DomCatalog(
    tasks: [
      for (final t in json['tasks'] as List? ?? const [])
        SubTask.fromJson(Map<String, dynamic>.from(t as Map)),
    ],
    discipline: [
      for (final d in json['discipline'] as List? ?? const [])
        Discipline.fromJson(Map<String, dynamic>.from(d as Map)),
    ],
    sessionModes: [
      for (final m in json['session_modes'] as List? ?? const []) '$m',
    ],
    card: _card(json['card']),
    media: [
      for (final m in json['media'] as List? ?? const [])
        DomMedia.fromJson(Map<String, dynamic>.from(m as Map)),
    ],
  );

  static SharedProfileCard? _card(Object? json) {
    if (json is! Map) return null;
    try {
      final collection = SharedCollection.fromJson(
        Map<String, dynamic>.from(json),
      );
      return collection == null
          ? null
          : SharedProfileCard.fromCollection(collection);
    } catch (_) {
      return null;
    }
  }

  Map<String, Object?> toJson() => {
    'tasks': [for (final t in tasks) t.toJson()],
    'discipline': [for (final d in discipline) d.toJson()],
    'session_modes': sessionModes,
    if (card != null) 'card': card!.toCollection().toJson(),
    if (media.isNotEmpty) 'media': [for (final m in media) m.toJson()],
  };
}

/// What sets a standing rule off.
enum DomRuleTrigger {
  skipped('Skips a task'),
  expired('Lets a task expire'),
  counter('Counter goes up'),
  missedGoal('Misses the daily goal');

  const DomRuleTrigger(this.label);
  final String label;
}

/// A standing rule the sub's app enforces on its own, even when the Dom is
/// not looking: when [trigger] happens, add [minutes] to the running session
/// and / or impose [disciplineId] from the sub's list.
class DomRule {
  const DomRule({
    required this.id,
    required this.trigger,
    this.counter = '',
    this.minutes = 0,
    this.disciplineId = '',
    this.disciplineTitle = '',
  });

  final String id;
  final DomRuleTrigger trigger;

  /// For [DomRuleTrigger.counter]: which counter ('leaked', 'slipped'...).
  final String counter;
  final int minutes;
  final String disciplineId;
  final String disciplineTitle;

  String get label {
    final when = trigger == DomRuleTrigger.counter
        ? '${counter.isEmpty ? 'A counter' : counter} goes up'
        : trigger.label;
    final then = [
      if (minutes > 0) '+${formatDomMinutes(minutes)} locked',
      if (disciplineTitle.isNotEmpty) disciplineTitle,
    ].join(' and ');
    return '$when → ${then.isEmpty ? 'nothing' : then}';
  }

  factory DomRule.fromJson(Map<String, dynamic> json) => DomRule(
    id: '${json['id'] ?? ''}',
    trigger: DomRuleTrigger.values.firstWhere(
      (t) => t.name == json['trigger'],
      orElse: () => DomRuleTrigger.skipped,
    ),
    counter: '${json['counter'] ?? ''}',
    minutes: _int(json['minutes']),
    disciplineId: '${json['discipline_id'] ?? ''}',
    disciplineTitle: '${json['discipline_title'] ?? ''}',
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'trigger': trigger.name,
    'counter': counter,
    'minutes': minutes,
    'discipline_id': disciplineId,
    'discipline_title': disciplineTitle,
  };
}

/// The Dom wants a picture; the sub takes it in their app.
class PhotoDemand {
  const PhotoDemand({
    required this.id,
    required this.what,
    required this.at,
    this.path = '',
    this.video = false,
  });

  final String id;
  final String what;
  final DateTime at;

  /// Where the picture is on the sub's device; '' while it is owed.
  final String path;

  /// The Dom wants a short video instead of a photo.
  final bool video;

  bool get owed => path.isEmpty;

  factory PhotoDemand.fromJson(Map<String, dynamic> json) => PhotoDemand(
    id: '${json['id'] ?? ''}',
    what: '${json['what'] ?? ''}',
    at: _date(json['at']) ?? DateTime.now(),
    path: '${json['path'] ?? ''}',
    video: json['video'] == true,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'what': what,
    'at': at.toUtc().toIso8601String(),
    'path': path,
    if (video) 'video': true,
  };
}

/// Whether [bytes] (a proof from /proof) is a video rather than a picture:
/// MP4 / MOV (`ftyp` box) or WebM / Matroska.
bool isProofVideo(List<int> bytes) {
  if (bytes.length < 12) return false;
  final ftyp =
      bytes[4] == 0x66 && bytes[5] == 0x74 && bytes[6] == 0x79 && bytes[7] == 0x70;
  final ebml =
      bytes[0] == 0x1A && bytes[1] == 0x45 && bytes[2] == 0xDF && bytes[3] == 0xA3;
  return ftyp || ebml;
}

/// A video from the sub's Library the Dom can order them to watch.
class DomMedia {
  const DomMedia({required this.path, required this.title});

  /// A local file on the sub's device, or a shared collection URL.
  final String path;
  final String title;

  factory DomMedia.fromJson(Map<String, dynamic> json) => DomMedia(
    path: '${json['path'] ?? ''}',
    title: '${json['title'] ?? ''}',
  );

  Map<String, Object?> toJson() => {'path': path, 'title': title};
}

/// The Dom sends the sub into a trance session.
class TranceOrder {
  const TranceOrder({
    required this.id,
    required this.minutes,
    required this.mantra,
    required this.at,
    this.doneAt,
  });

  final String id;
  final int minutes;

  /// The mantra the sub types back at the end; empty: their own.
  final String mantra;
  final DateTime at;
  final DateTime? doneAt;

  bool get owed => doneAt == null;

  TranceOrder done(DateTime when) => TranceOrder(
    id: id,
    minutes: minutes,
    mantra: mantra,
    at: at,
    doneAt: when,
  );

  factory TranceOrder.fromJson(Map<String, dynamic> json) => TranceOrder(
    id: '${json['id'] ?? ''}',
    minutes: (json['minutes'] as num?)?.toInt() ?? 10,
    mantra: '${json['mantra'] ?? ''}',
    at: _date(json['at']) ?? DateTime.now(),
    doneAt: _date(json['done_at']),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'minutes': minutes,
    'mantra': mantra,
    'at': at.toUtc().toIso8601String(),
    'done_at': doneAt?.toUtc().toIso8601String(),
  };
}

/// The Dom ordered the sub to watch a video from their Library.
class WatchOrder {
  const WatchOrder({
    required this.id,
    required this.title,
    required this.path,
    required this.at,
    this.watchedAt,
  });

  final String id;
  final String title;
  final String path;
  final DateTime at;
  final DateTime? watchedAt;

  bool get owed => watchedAt == null;

  WatchOrder watched(DateTime when) =>
      WatchOrder(id: id, title: title, path: path, at: at, watchedAt: when);

  factory WatchOrder.fromJson(Map<String, dynamic> json) => WatchOrder(
    id: '${json['id'] ?? ''}',
    title: '${json['title'] ?? ''}',
    path: '${json['path'] ?? ''}',
    at: _date(json['at']) ?? DateTime.now(),
    watchedAt: _date(json['watched_at']),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'path': path,
    'at': at.toUtc().toIso8601String(),
    'watched_at': watchedAt?.toUtc().toIso8601String(),
  };
}

/// An order the sub's app keeps and runs at [runAt] (every day at that time
/// when [daily]), so the Dom does not have to be there.
class ScheduledOrder {
  const ScheduledOrder({
    required this.id,
    required this.command,
    required this.runAt,
    this.daily = false,
  });

  final String id;
  final DomCommand command;
  final DateTime runAt;
  final bool daily;

  String get label =>
      '${daily ? 'Every day ${domClock(runAt)}' : domWhen(runAt)}: '
      '${command.label}';

  ScheduledOrder nextDay(DateTime now) {
    var next = runAt;
    while (!next.isAfter(now)) {
      next = next.add(const Duration(days: 1));
    }
    return ScheduledOrder(id: id, command: command, runAt: next, daily: daily);
  }

  factory ScheduledOrder.fromJson(Map<String, dynamic> json) => ScheduledOrder(
    id: '${json['id'] ?? ''}',
    command: DomCommand.fromJson(
      Map<String, dynamic>.from(json['command'] as Map),
    ),
    runAt: _date(json['run_at']) ?? DateTime.now(),
    daily: json['daily'] == true,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'command': command.toJson(),
    'run_at': runAt.toUtc().toIso8601String(),
    'daily': daily,
  };
}

/// What a sub can beg their Dom for (besides early release).
enum SubBeg {
  orgasm('to cum', 'Beg to cum'),
  touch('to touch themselves', 'Beg to touch');

  const SubBeg(this.what, this.button);

  /// "Rex begs …"
  final String what;
  final String button;

  static SubBeg? byName(Object? name) =>
      values.where((b) => b.name == name).firstOrNull;
}

/// What a Dom can order.
enum DomCommandType {
  /// `minutes` (positive adds, negative takes off), `reason`.
  lockTime,

  /// `hidden`.
  hideTimer,

  /// `minutes`, `mode`, `hidden`, `penalty_minutes`: locks the sub up.
  startSession,

  /// `approve`: the answer to the sub's request for early release.
  answerRelease,

  /// `task_id`: replaces the current task.
  assignTask,

  /// `task_ids`: the queue, in order.
  setQueue,

  /// `item_id`: a punishment or reward from the sub's list.
  discipline,

  /// `suggestion`: a [Suggestion] the sub must accept.
  suggest,

  /// `level` (0–1): live toy level, capped by the sub's own limit.
  toyLevel,

  /// Stops the sub's toy at once.
  toyStop,

  /// `rules`: the standing rules, replacing the old ones.
  setRules,

  /// `goal`: tasks a day.
  setDailyGoal,

  /// `profile`: 'hard' or 'extreme'.
  setProfile,

  /// `what`: the Dom wants a picture of it, now.
  demandPhoto,

  /// `text`: the Dom says something to the sub.
  message,

  /// `beg` ([SubBeg] name), `approve`: the answer to the sub's begging.
  answerBeg,

  /// `command` (a [DomCommand]), `run_at`, `daily`: the sub's app runs the
  /// order at that time, also when the Dom is not around.
  schedule,

  /// `id`: calls off a [schedule]d order.
  cancelScheduled,

  /// `name`, `steps` (list of `{type, args}`): several orders at once.
  ritual,

  /// `hours` (0 = off): during a session the sub must check in that often.
  setCheckIn,

  /// `path`, `title`: watch this video from your Library.
  watchMedia,

  /// `what`: the Dom wants a short video of it, now.
  demandVideo,

  /// `minutes`, `mantra`: a trance session the sub has to sit through.
  trance;

  /// Whether the order can be scheduled or be a step of a ritual. Answers,
  /// live toy levels and the planning orders themselves cannot.
  bool get canBePlanned => !const {
    DomCommandType.answerRelease,
    DomCommandType.answerBeg,
    DomCommandType.toyLevel,
    DomCommandType.schedule,
    DomCommandType.cancelScheduled,
  }.contains(this);
}

/// One order from the Dom. [id] makes a resent order run only once.
class DomCommand {
  const DomCommand({
    required this.id,
    required this.type,
    required this.at,
    this.args = const {},
  });

  final String id;
  final DomCommandType type;
  final DateTime at;
  final Map<String, Object?> args;

  /// How the order reads in the Dom's outbox and the sub's log.
  String get label => switch (type) {
    DomCommandType.lockTime => () {
      final minutes = _int(args['minutes']);
      final reason = '${args['reason'] ?? ''}'.trim();
      return '${minutes >= 0 ? 'Add' : 'Take off'} '
          '${formatDomMinutes(minutes.abs())}'
          '${reason.isEmpty ? '' : ': $reason'}';
    }(),
    DomCommandType.hideTimer =>
      args['hidden'] == true ? 'Hide the timer' : 'Show the timer',
    DomCommandType.startSession =>
      'Lock up for ${formatDomMinutes(_int(args['minutes']))}'
          '${'${args['mode'] ?? ''}'.isEmpty ? '' : ' · ${args['mode']}'}',
    DomCommandType.answerRelease =>
      args['approve'] == true ? 'Grant early release' : 'Refuse early release',
    DomCommandType.assignTask => 'Order: ${args['title'] ?? 'a task'}',
    DomCommandType.setQueue =>
      'Queue: ${(args['task_ids'] as List? ?? const []).length} task(s)',
    DomCommandType.discipline =>
      '${args['punishment'] == true ? 'Punishment' : 'Reward'}: '
          '${args['title'] ?? ''}',
    DomCommandType.suggest =>
      'Suggest: ${(args['suggestion'] as Map?)?['title'] ?? ''}',
    DomCommandType.toyLevel =>
      'Toy at ${(((args['level'] as num?) ?? 0) * 100).round()}%',
    DomCommandType.toyStop => 'Stop the toy',
    DomCommandType.setRules =>
      'Rules: ${(args['rules'] as List? ?? const []).length}',
    DomCommandType.setDailyGoal => 'Daily goal: ${args['goal']}',
    DomCommandType.setProfile => 'Profile: ${args['profile']}',
    DomCommandType.demandPhoto => 'Show me: ${args['what'] ?? ''}',
    DomCommandType.message => '"${args['text'] ?? ''}"',
    DomCommandType.answerBeg =>
      '${args['approve'] == true ? 'Allow' : 'Deny'} '
          '${SubBeg.byName(args['beg'])?.what ?? 'it'}',
    DomCommandType.schedule => () {
      final inner = args['command'];
      final when = _date(args['run_at']);
      final what = inner is Map
          ? DomCommand.fromJson(Map<String, dynamic>.from(inner)).label
          : 'an order';
      if (when == null) return 'Plan: $what';
      return args['daily'] == true
          ? 'Every day ${domClock(when)}: $what'
          : '${domWhen(when)}: $what';
    }(),
    DomCommandType.cancelScheduled => 'Call off a planned order',
    DomCommandType.ritual =>
      'Ritual: ${args['name'] ?? ''} '
          '(${(args['steps'] as List? ?? const []).length} step(s))',
    DomCommandType.setCheckIn => _int(args['hours']) == 0
        ? 'No check-ins'
        : 'Check in every ${_int(args['hours'])} h',
    DomCommandType.watchMedia => 'Watch: ${args['title'] ?? 'a video'}',
    DomCommandType.demandVideo => 'Film it: ${args['what'] ?? ''}',
    DomCommandType.trance =>
      'Trance: ${formatDomMinutes(_int(args['minutes']))}'
          '${'${args['mantra'] ?? ''}'.trim().isEmpty ? '' : ' · "${'${args['mantra']}'.trim()}"'}',
  };

  factory DomCommand.fromJson(Map<String, dynamic> json) => DomCommand(
    id: '${json['id'] ?? ''}',
    type: DomCommandType.values.firstWhere(
      (t) => t.name == json['type'],
      orElse: () => throw FormatException('Unknown order ${json['type']}'),
    ),
    at: _date(json['at']) ?? DateTime.now(),
    args: Map<String, Object?>.from(json['args'] as Map? ?? const {}),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'type': type.name,
    'at': at.toUtc().toIso8601String(),
    'args': args,
  };
}

/// The sub's app's answer to an order.
class DomCommandResult {
  const DomCommandResult(this.ok, this.message);

  const DomCommandResult.done(String message) : this(true, message);
  const DomCommandResult.refused(String message) : this(false, message);

  /// False: the order was refused for good (no point resending it).
  final bool ok;
  final String message;

  factory DomCommandResult.fromJson(Map<String, dynamic> json) =>
      DomCommandResult(json['ok'] == true, '${json['message'] ?? ''}');

  Map<String, Object?> toJson() => {'ok': ok, 'message': message};
}

String _two(int n) => n.toString().padLeft(2, '0');

/// "21:30".
String domClock(DateTime at) => '${_two(at.hour)}:${_two(at.minute)}';

/// "today 21:30", "tomorrow 07:00" or "24.11 21:30".
String domWhen(DateTime at, [DateTime? now]) {
  final today = now ?? DateTime.now();
  final day = DateTime(at.year, at.month, at.day);
  final diff = day.difference(DateTime(today.year, today.month, today.day));
  final date = switch (diff.inDays) {
    0 => 'today',
    1 => 'tomorrow',
    _ => '${_two(at.day)}.${_two(at.month)}',
  };
  return '$date ${domClock(at)}';
}

String formatDomMinutes(int minutes) {
  if (minutes < 60) return '$minutes min';
  if (minutes % (24 * 60) == 0) return '${minutes ~/ (24 * 60)} d';
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '$h h' : '$h h $m min';
}
