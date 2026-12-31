import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../store/sagittarix_store.dart';
import 'dom_commands.dart';
import 'sub_status.dart';

/// What the sub's app does when its Dom gives an order. Each method runs the
/// app's own logic and returns null when it worked, or why it could not.
abstract class DomSubActions {
  /// The sub's lists the Dom picks from.
  DomCatalog catalog();

  /// Moves the end of the running lock / denial session. Null when there is
  /// no session with an end.
  String? addLockTime(int minutes, String reason);

  String? setTimerHidden(bool hidden);

  /// Starts a keyholder session of [minutes] in [mode], the end hidden
  /// from the sub when [hidden]; skipped tasks add [penaltyMinutes].
  String? startSession({
    required int minutes,
    required String mode,
    required bool hidden,
    required int penaltyMinutes,
  });

  /// Ends the running session as released early by the Dom.
  String? releaseByDom();

  /// Makes [taskId] the current task, replacing any running one.
  String? assignTask(String taskId);

  /// Puts a punishment or reward from the sub's list on their to-do list
  /// and shows it.
  String? imposeDiscipline(String itemId, String source);

  /// Adds an accepted suggestion to the sub's own lists. Returns the new
  /// task or item id, or null when it could not be added.
  String? addSuggested(Suggestion suggestion);

  /// Whether a lock / denial session with an end is running.
  bool get locked;

  /// Sets how many tasks a day the sub must finish.
  String? setDailyGoal(int goal);

  /// Switches the sub's play profile ('hard' or 'extreme').
  String? setProfile(String profile);

  /// Live toy control (stage D3). [level] is already capped by the sub's
  /// limit. Returns why it could not, or null.
  String? toyLevel(double level);

  void toyStop();

  /// The sub's own toy power limit (0–1).
  double get toyLimit;

  /// Shows the sub what their Dom just did.
  void tellSub(String message);
}

/// The sub's side of their Dom's orders: runs them through [DomSubActions],
/// keeps the Dom's queue, suggestions, the log of what the Dom did, the
/// sub's request for early release, and the limits a Dom cannot pass.
class DomInbox extends ChangeNotifier {
  DomInbox({this.store, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    _load();
  }

  final SagittarixComponent? store;
  final DateTime Function() _clock;

  /// Set by the app once its state is ready.
  DomSubActions? actions;

  static const _key = 'dom_inbox';

  /// The most a Dom may add to a session in one day (12 hours).
  static const dailyAddCap = 12 * 60;

  /// The most one order may add or take off (7 days).
  static const singleOrderCap = 7 * 24 * 60;

  final queue = <String>[];
  final suggestions = <Suggestion>[];

  /// The Dom's standing rules.
  final rules = <DomRule>[];

  /// Pictures the Dom asked for, newest first.
  final photos = <PhotoDemand>[];

  List<PhotoDemand> get owedPhotos => [
    for (final p in photos)
      if (p.owed) p,
  ];

  /// Orders the Dom planned, soonest first. Run by [watch].
  final scheduled = <ScheduledOrder>[];

  /// An order planned for this long ago or more (the app was off) is not
  /// run late: it is noted as missed.
  static const lateLimit = Duration(hours: 1);

  /// During a session the sub checks in this often (0 = off).
  int checkInHours = 0;
  DateTime? lastCheckIn;
  bool _checkInMissed = false;

  /// Videos the Dom ordered the sub to watch, newest first.
  final watchOrders = <WatchOrder>[];

  List<WatchOrder> get owedWatches => [
    for (final w in watchOrders)
      if (w.owed) w,
  ];

  /// Trance sessions the Dom ordered, newest first.
  final tranceOrders = <TranceOrder>[];

  List<TranceOrder> get owedTrances => [
    for (final t in tranceOrders)
      if (t.owed) t,
  ];

  /// Whether the app has to call [watch] regularly while a Dom is paired.
  bool get needsWatch =>
      rules.isNotEmpty || scheduled.isNotEmpty || checkInHours > 0;

  /// What the rules already reacted to (history entries), and the last
  /// counters and progress they saw.
  final _ruleSeen = <String>[];
  Map<String, int>? _lastCounters;
  int? _lastDone;
  int? _lastGoal;
  final log = <HistoryEntry>[];

  /// When the sub last used a safeword or stop: orders given before it are
  /// refused, however late they arrive.
  DateTime? _stoppedAt;
  final _handled = <String, DomCommandResult>{};
  final _addedByDay = <String, int>{};
  bool releaseRequested = false;
  DateTime? releaseRequestedAt;

  /// What the sub begs for besides release, and since when.
  final begging = <SubBeg, DateTime>{};

  // ---- Persistence

  void _load() {
    try {
      final raw = store?.getString(_key);
      if (raw == null) return;
      final json = jsonDecode(raw) as Map<String, dynamic>;
      queue.addAll([for (final id in json['queue'] as List? ?? const []) '$id']);
      suggestions.addAll([
        for (final s in json['suggestions'] as List? ?? const [])
          Suggestion.fromJson(Map<String, dynamic>.from(s as Map)),
      ]);
      log.addAll([
        for (final e in json['log'] as List? ?? const [])
          HistoryEntry.fromJson(Map<String, dynamic>.from(e as Map)),
      ]);
      final handled = json['handled'] as Map? ?? const {};
      for (final e in handled.entries) {
        _handled['${e.key}'] = DomCommandResult.fromJson(
          Map<String, dynamic>.from(e.value as Map),
        );
      }
      final added = json['added_by_day'] as Map? ?? const {};
      for (final e in added.entries) {
        _addedByDay['${e.key}'] = (e.value as num).toInt();
      }
      rules.addAll([
        for (final r in json['rules'] as List? ?? const [])
          DomRule.fromJson(Map<String, dynamic>.from(r as Map)),
      ]);
      photos.addAll([
        for (final p in json['photos'] as List? ?? const [])
          PhotoDemand.fromJson(Map<String, dynamic>.from(p as Map)),
      ]);
      scheduled.addAll([
        for (final o in json['scheduled'] as List? ?? const [])
          ?_scheduledOrder(o),
      ]);
      checkInHours = (json['check_in_hours'] as num?)?.toInt() ?? 0;
      lastCheckIn = DateTime.tryParse('${json['last_check_in']}');
      _checkInMissed = json['check_in_missed'] == true;
      watchOrders.addAll([
        for (final w in json['watch_orders'] as List? ?? const [])
          WatchOrder.fromJson(Map<String, dynamic>.from(w as Map)),
      ]);
      tranceOrders.addAll([
        for (final t in json['trance_orders'] as List? ?? const [])
          TranceOrder.fromJson(Map<String, dynamic>.from(t as Map)),
      ]);
      _ruleSeen.addAll([
        for (final k in json['rule_seen'] as List? ?? const []) '$k',
      ]);
      final counters = json['last_counters'];
      if (counters is Map) {
        _lastCounters = {
          for (final e in counters.entries) '${e.key}': (e.value as num).toInt(),
        };
      }
      _lastDone = (json['last_done'] as num?)?.toInt();
      _stoppedAt = DateTime.tryParse('${json['stopped_at']}');
      _lastGoal = (json['last_goal'] as num?)?.toInt();
      for (final e in (json['begging'] as Map? ?? const {}).entries) {
        final beg = SubBeg.byName(e.key);
        final at = DateTime.tryParse('${e.value}');
        if (beg != null && at != null) begging[beg] = at;
      }
      releaseRequested = json['release_requested'] == true;
      releaseRequestedAt = DateTime.tryParse('${json['release_requested_at']}');
    } catch (_) {
      // A damaged inbox starts empty; the app's own data is untouched.
    }
  }

  static ScheduledOrder? _scheduledOrder(Object? json) {
    try {
      return ScheduledOrder.fromJson(Map<String, dynamic>.from(json as Map));
    } catch (_) {
      return null;
    }
  }

  void _save() {
    // Keep it small: recent orders and log only.
    while (log.length > 100) {
      log.removeLast();
    }
    while (_handled.length > 300) {
      _handled.remove(_handled.keys.first);
    }
    while (suggestions.length > 60) {
      suggestions.removeLast();
    }
    while (photos.length > 40) {
      photos.removeLast();
    }
    while (watchOrders.length > 20) {
      watchOrders.removeLast();
    }
    while (tranceOrders.length > 20) {
      tranceOrders.removeLast();
    }
    while (_ruleSeen.length > 200) {
      _ruleSeen.removeAt(0);
    }
    final today = _day(_clock());
    _addedByDay.removeWhere((day, _) => day.compareTo(today) < 0);
    unawaited(
      store?.setString(
            _key,
            jsonEncode({
              'queue': queue,
              'suggestions': [for (final s in suggestions) s.toJson()],
              'log': [for (final e in log) e.toJson()],
              'handled': {
                for (final e in _handled.entries) e.key: e.value.toJson(),
              },
              'added_by_day': _addedByDay,
              'rules': [for (final r in rules) r.toJson()],
              'photos': [for (final p in photos) p.toJson()],
              'scheduled': [for (final o in scheduled) o.toJson()],
              'check_in_hours': checkInHours,
              'last_check_in': lastCheckIn?.toIso8601String(),
              'check_in_missed': _checkInMissed,
              'watch_orders': [for (final w in watchOrders) w.toJson()],
              'trance_orders': [for (final t in tranceOrders) t.toJson()],
              'rule_seen': _ruleSeen,
              'last_counters': _lastCounters,
              'last_done': _lastDone,
              'stopped_at': _stoppedAt?.toIso8601String(),
              'last_goal': _lastGoal,
              'release_requested': releaseRequested,
              'begging': {
                for (final e in begging.entries)
                  e.key.name: e.value.toIso8601String(),
              },
              'release_requested_at': releaseRequestedAt?.toIso8601String(),
            }),
          ) ??
          Future.value(),
    );
  }

  static String _day(DateTime t) =>
      '${t.year}-${t.month.toString().padLeft(2, '0')}-'
      '${t.day.toString().padLeft(2, '0')}';

  void _note(
    String text, {
    HistoryKind kind = HistoryKind.dom,
    String proofId = '',
  }) {
    log.insert(0, HistoryEntry(_clock(), kind, text, proofId: proofId));
  }

  /// The proof id of a picture taken for the Dom.
  static String photoProofId(String demandId) => 'demand:$demandId';

  /// Where the picture for [proofId] is, when it was one the Dom demanded.
  String? photoPath(String proofId) {
    if (!proofId.startsWith('demand:')) return null;
    final id = proofId.substring(7);
    final demand = photos.where((p) => p.id == id && !p.owed).firstOrNull;
    return demand?.path;
  }

  /// The sub took the picture their Dom demanded.
  void photoTaken(String demandId, String path) {
    final i = photos.indexWhere((p) => p.id == demandId);
    if (i < 0 || path.isEmpty) return;
    final demand = photos[i];
    photos[i] = PhotoDemand(
      id: demand.id,
      what: demand.what,
      at: demand.at,
      path: path,
      video: demand.video,
    );
    _note(
      '${demand.video ? 'Video' : 'Photo'} for your Dom: ${demand.what}',
      kind: HistoryKind.done,
      proofId: photoProofId(demand.id),
    );
    _save();
    notifyListeners();
  }

  /// Minutes the Dom may still add today.
  int get addLeftToday =>
      (dailyAddCap - (_addedByDay[_day(_clock())] ?? 0)).clamp(0, dailyAddCap);

  // ---- What the Dom sees

  /// The queued tasks that still exist in the sub's library.
  List<SubTask> queuedTasks(DomCatalog catalog) => [
    for (final id in queue)
      ...catalog.tasks.where((task) => task.id == id).take(1),
  ];

  /// The sub's history with the Dom's actions mixed in, newest first.
  List<HistoryEntry> mergedRecent(List<HistoryEntry> own, {int take = 15}) {
    final all = [...log, ...own]..sort((a, b) => b.at.compareTo(a.at));
    final recent = all.take(take).toList();
    // The last safeword or stop is never pushed out of the Dom's sight.
    final safety = all
        .where((e) => e.kind == HistoryKind.safety)
        .firstOrNull;
    if (safety != null && !recent.contains(safety)) recent.last = safety;
    return recent;
  }

  // ---- The sub's side

  /// The sub begs their Dom to be let out early.
  void requestRelease() {
    if (releaseRequested) return;
    releaseRequested = true;
    releaseRequestedAt = _clock();
    _note('You begged your Dom for early release', kind: HistoryKind.lock);
    _save();
    notifyListeners();
  }

  void withdrawReleaseRequest() {
    if (!releaseRequested) return;
    releaseRequested = false;
    _note('You withdrew your request for release', kind: HistoryKind.lock);
    _save();
    notifyListeners();
  }

  /// The sub begs for [beg].
  void beg(SubBeg beg) {
    if (begging.containsKey(beg)) return;
    begging[beg] = _clock();
    _note('You begged your Dom ${beg.what}', kind: HistoryKind.lock);
    _save();
    notifyListeners();
  }

  void stopBegging(SubBeg beg) {
    if (begging.remove(beg) == null) return;
    _note('You stopped begging ${beg.what}', kind: HistoryKind.lock);
    _save();
    notifyListeners();
  }

  /// The sub used their safeword, emergency release or panic. Logged as
  /// [HistoryKind.safety] so their Dom is alerted at once. Never a penalty.
  ///
  /// With [callOff] (safeword, emergency release) the Dom's planned orders
  /// are dropped too: nothing the Dom set up earlier starts after it.
  void safetyAlert(String what, {bool callOff = false}) {
    _stoppedAt = _clock();
    _note(what, kind: HistoryKind.safety);
    if (callOff && scheduled.isNotEmpty) {
      scheduled.clear();
      _note("Your Dom's planned orders are called off");
    }
    _save();
    notifyListeners();
  }

  /// The sub checks in with their Dom.
  void checkIn() {
    lastCheckIn = _clock();
    _checkInMissed = false;
    _note('You checked in with your Dom', kind: HistoryKind.lock);
    _save();
    notifyListeners();
  }

  /// When the next check-in is due, while the Dom asks for them.
  DateTime? get checkInDue => checkInHours == 0
      ? null
      : lastCheckIn?.add(Duration(hours: checkInHours));

  /// The sub opened the video their Dom ordered.
  void watched(String orderId) {
    final i = watchOrders.indexWhere((w) => w.id == orderId);
    if (i < 0 || !watchOrders[i].owed) return;
    watchOrders[i] = watchOrders[i].watched(_clock());
    _note('Watched for your Dom: ${watchOrders[i].title}', kind: HistoryKind.done);
    _save();
    notifyListeners();
  }

  /// The sub sat through (or stopped) the trance their Dom ordered.
  /// [summary] is how it went, e.g. "Trance 20 min · mantra 92%". A
  /// stopped session keeps the order open.
  void tranceDone(String orderId, String summary, {required bool completed}) {
    final i = tranceOrders.indexWhere((t) => t.id == orderId);
    if (i < 0 || !tranceOrders[i].owed) return;
    if (completed) tranceOrders[i] = tranceOrders[i].done(_clock());
    _note(summary, kind: completed ? HistoryKind.done : HistoryKind.skipped);
    _save();
    notifyListeners();
  }

  /// The last Dom was unpaired: their orders end with them, and a later Dom
  /// does not inherit them. The log stays.
  void domGone() {
    queue.clear();
    rules.clear();
    scheduled.clear();
    checkInHours = 0;
    lastCheckIn = null;
    _checkInMissed = false;
    photos.removeWhere((p) => p.owed);
    watchOrders.removeWhere((w) => w.owed);
    tranceOrders.removeWhere((t) => t.owed);
    suggestions.removeWhere((s) => s.state == SuggestionState.waiting);
    begging.clear();
    releaseRequested = false;
    _ruleSeen.clear();
    _lastCounters = null;
    _lastDone = null;
    _lastGoal = null;
    _save();
    notifyListeners();
  }

  /// The session ended some other way: no request stays open.
  void sessionEnded() {
    if (!releaseRequested) return;
    releaseRequested = false;
    _save();
    notifyListeners();
  }

  /// Next queued task, taken off the queue. Used when the app would draw a
  /// random task.
  String? takeQueued(bool Function(String taskId) exists) {
    while (queue.isNotEmpty) {
      final id = queue.removeAt(0);
      if (exists(id)) {
        _save();
        notifyListeners();
        return id;
      }
    }
    return null;
  }

  /// The sub's answer to a suggestion.
  String answerSuggestion(String id, {required bool approve}) {
    final index = suggestions.indexWhere((s) => s.id == id);
    if (index < 0) return 'That suggestion is gone.';
    final suggestion = suggestions[index];
    if (suggestion.state != SuggestionState.waiting) return 'Already answered.';
    suggestions[index] = suggestion.answer(approve, _clock());
    var message = approve
        ? 'You accepted: ${suggestion.title}'
        : 'You refused: ${suggestion.title}';
    if (approve) {
      final act = actions;
      final newId = act?.addSuggested(suggestion);
      if (act != null && newId != null) {
        switch ((suggestion.kind, suggestion.onApproval)) {
          case (_, OnApproval.libraryOnly):
            message += ' (added to your list)';
          case (SuggestionKind.task, OnApproval.queue):
            queue.add(newId);
            message += ' (queued)';
          case (SuggestionKind.task, OnApproval.activate):
            final error = act.assignTask(newId);
            message += error == null ? ' (it is your task now)' : '';
          case (_, _):
            final error = act.imposeDiscipline(newId, 'Accepted from your Dom');
            message += error == null ? ' (on your list now)' : '';
        }
      }
    }
    _note(message);
    _save();
    notifyListeners();
    return message;
  }

  // ---- Orders from the Dom

  /// Runs one order. A resent order (same id) is answered from memory and
  /// does not run twice. [waited] is how long ago the Dom gave it, by the
  /// Dom's own clock.
  DomCommandResult run(DomCommand command, {Duration waited = Duration.zero}) {
    // Live toy levels come many times a second: run, never store.
    if (command.type == DomCommandType.toyLevel) return _run(command);
    final known = _handled[command.id];
    if (known != null) return known;
    final result = _tooLate(command, waited)
        ? const DomCommandResult.refused(
            'Given before the last safeword or STOP.',
          )
        : _run(command);
    _handled[command.id] = result;
    _note(
      result.ok
          ? result.message
          : 'Refused: ${command.label} (${result.message})',
    );
    _save();
    notifyListeners();
    if (result.ok) actions?.tellSub(result.message);
    return result;
  }

  bool _tooLate(DomCommand command, Duration waited) {
    final stopped = _stoppedAt;
    if (stopped == null ||
        command.type == DomCommandType.toyStop ||
        command.type == DomCommandType.message ||
        (command.type == DomCommandType.answerRelease &&
            command.args['approve'] == true)) {
      return false;
    }
    return !_clock().subtract(waited).isAfter(stopped);
  }

  /// Checks the Dom's standing rules against the sub's current status and
  /// enforces what was broken since the last check. Called by the app every
  /// so often while a Dom is paired. The first check only takes notes.
  void watch(SubStatus status) {
    final act = actions;
    if (act == null) return;
    _runDue(act);
    final broken = <(DomRuleTrigger, String)>[];
    final firstLook = _lastCounters == null;
    for (final entry in status.recent) {
      if (entry.kind != HistoryKind.skipped &&
          entry.kind != HistoryKind.expired) {
        continue;
      }
      final key = '${entry.at.toIso8601String()}|${entry.text}';
      if (_ruleSeen.contains(key)) continue;
      _ruleSeen.add(key);
      if (firstLook) continue;
      broken.add((
        entry.kind == HistoryKind.skipped
            ? DomRuleTrigger.skipped
            : DomRuleTrigger.expired,
        entry.text,
      ));
    }
    final before = _lastCounters;
    if (before != null) {
      for (final e in status.counters.entries) {
        if (e.value > (before[e.key] ?? 0)) {
          broken.add((DomRuleTrigger.counter, e.key));
        }
      }
    }
    // A new day starts the count again: yesterday's result is final.
    final lastDone = _lastDone, lastGoal = _lastGoal;
    if (lastDone != null &&
        lastGoal != null &&
        status.doneToday < lastDone &&
        lastDone < lastGoal) {
      broken.add((DomRuleTrigger.missedGoal, '$lastDone of $lastGoal'));
    }
    _lastCounters = Map.of(status.counters);
    _lastDone = status.doneToday;
    _lastGoal = status.dailyGoal;
    for (final (trigger, what) in broken) {
      for (final rule in rules) {
        if (rule.trigger != trigger) continue;
        if (trigger == DomRuleTrigger.counter &&
            rule.counter.isNotEmpty &&
            rule.counter != what) {
          continue;
        }
        _enforce(rule, what);
      }
    }
    _save();
    if (broken.isNotEmpty) notifyListeners();
  }

  /// Runs the planned orders that are due and checks the check-ins.
  void _runDue(DomSubActions act) {
    final now = _clock();
    final due = [
      for (final order in scheduled)
        if (!order.runAt.isAfter(now)) order,
    ];
    for (final order in due) {
      scheduled.remove(order);
      if (now.difference(order.runAt) > lateLimit) {
        _note('Missed while the app was off: ${order.command.label}');
      } else {
        // A daily order runs under a new id each day.
        run(
          DomCommand(
            id: '${order.id}@${order.runAt.toIso8601String()}',
            type: order.command.type,
            at: now,
            args: order.command.args,
          ),
        );
      }
      if (order.daily) scheduled.add(order.nextDay(now));
    }
    scheduled.sort((a, b) => a.runAt.compareTo(b.runAt));
    if (checkInHours > 0) {
      final last = lastCheckIn;
      if (!act.locked || last == null) {
        // The clock starts with the session.
        lastCheckIn = now;
        _checkInMissed = false;
      } else if (!_checkInMissed &&
          now.isAfter(last.add(Duration(hours: checkInHours)))) {
        _checkInMissed = true;
        _note(
          'Missed a check-in (every $checkInHours h)',
          kind: HistoryKind.safety,
        );
        act.tellSub('Check in with your Dom. Now.');
        notifyListeners();
      }
    }
    if (due.isNotEmpty) {
      _save();
      notifyListeners();
    }
  }

  void _enforce(DomRule rule, String what) {
    final act = actions!;
    final done = <String>[];
    if (rule.minutes > 0 && act.locked) {
      final minutes = rule.minutes.clamp(0, addLeftToday);
      if (minutes > 0 &&
          act.addLockTime(minutes, 'Rule: ${rule.trigger.label}') == null) {
        final day = _day(_clock());
        _addedByDay[day] = (_addedByDay[day] ?? 0) + minutes;
        done.add('+${formatDomMinutes(minutes)}');
      }
    }
    if (rule.disciplineId.isNotEmpty &&
        act.imposeDiscipline(rule.disciplineId, 'Rule from your Dom') == null) {
      done.add(rule.disciplineTitle);
    }
    if (done.isEmpty) return;
    final message =
        'Rule broken (${rule.trigger.label.toLowerCase()}: $what): '
        '${done.join(' and ')}';
    _note(message, kind: HistoryKind.punishment);
    act.tellSub(message);
  }

  DomCommandResult _run(DomCommand command) {
    final act = actions;
    if (act == null) {
      return const DomCommandResult.refused('The app is still starting.');
    }
    final args = command.args;
    switch (command.type) {
      case DomCommandType.lockTime:
        final minutes = (args['minutes'] as num?)?.toInt() ?? 0;
        final reason = '${args['reason'] ?? ''}'.trim();
        if (minutes == 0) return const DomCommandResult.refused('No time.');
        if (!act.locked) {
          return const DomCommandResult.refused('No session is running.');
        }
        var applied = minutes.clamp(-singleOrderCap, singleOrderCap);
        if (applied > 0) {
          applied = applied.clamp(0, addLeftToday);
          if (applied == 0) {
            return const DomCommandResult.refused(
              'The daily limit of 12 h added by the Dom is reached.',
            );
          }
        }
        final why = reason.isEmpty ? 'Your Dom' : 'Your Dom: $reason';
        final error = act.addLockTime(applied, why);
        if (error != null) return DomCommandResult.refused(error);
        if (applied > 0) {
          final day = _day(_clock());
          _addedByDay[day] = (_addedByDay[day] ?? 0) + applied;
        }
        final capped = applied != minutes ? ' (capped)' : '';
        return DomCommandResult.done(
          applied > 0
              ? 'Your Dom added ${formatDomMinutes(applied)}$capped'
                    '${reason.isEmpty ? '' : ': $reason'}'
              : 'Your Dom took off ${formatDomMinutes(-applied)}$capped'
                    '${reason.isEmpty ? '' : ': $reason'}',
        );
      case DomCommandType.hideTimer:
        final hidden = args['hidden'] == true;
        final error = act.setTimerHidden(hidden);
        if (error != null) return DomCommandResult.refused(error);
        return DomCommandResult.done(
          hidden
              ? 'Your Dom hid your timer. You don\'t get to know.'
              : 'Your Dom lets you see your timer again.',
        );
      case DomCommandType.startSession:
        if (act.locked) {
          return const DomCommandResult.refused('A session is running already.');
        }
        final minutes = ((args['minutes'] as num?)?.toInt() ?? 0).clamp(
          0,
          singleOrderCap,
        );
        if (minutes < 15) {
          return const DomCommandResult.refused('At least 15 minutes.');
        }
        final modes = act.catalog().sessionModes;
        final wanted = '${args['mode'] ?? ''}';
        final mode = modes.contains(wanted)
            ? wanted
            : (modes.isEmpty ? wanted : modes.first);
        final hidden = args['hidden'] == true;
        final error = act.startSession(
          minutes: minutes,
          mode: mode,
          hidden: hidden,
          penaltyMinutes: ((args['penalty_minutes'] as num?)?.toInt() ?? 120)
              .clamp(0, 24 * 60),
        );
        if (error != null) return DomCommandResult.refused(error);
        return DomCommandResult.done(
          hidden
              ? 'Your Dom locked you up ($mode). When you get out is theirs '
                    'to know.'
              : 'Your Dom locked you up for ${formatDomMinutes(minutes)} '
                    '($mode).',
        );
      case DomCommandType.answerRelease:
        if (!releaseRequested) {
          return const DomCommandResult.refused('Nobody asked to be released.');
        }
        releaseRequested = false;
        if (args['approve'] != true) {
          return const DomCommandResult.done(
            'Your Dom said no. You stay locked.',
          );
        }
        final error = act.releaseByDom();
        if (error != null) return DomCommandResult.refused(error);
        return const DomCommandResult.done('Your Dom let you out.');
      case DomCommandType.assignTask:
        final id = '${args['task_id'] ?? ''}';
        final error = act.assignTask(id);
        if (error != null) return DomCommandResult.refused(error);
        final title = act.catalog().tasks
            .where((t) => t.id == id)
            .map((t) => t.title)
            .firstOrNull;
        return DomCommandResult.done('Your Dom orders: ${title ?? 'a task'}');
      case DomCommandType.setQueue:
        final ids = [
          for (final id in args['task_ids'] as List? ?? const []) '$id',
        ];
        final known = act.catalog().tasks.map((t) => t.id).toSet();
        queue
          ..clear()
          ..addAll(ids.where(known.contains));
        return DomCommandResult.done(
          queue.isEmpty
              ? 'Your Dom cleared your queue.'
              : 'Your Dom lined up ${queue.length} task(s) for you.',
        );
      case DomCommandType.discipline:
        final id = '${args['item_id'] ?? ''}';
        final item = act.catalog().discipline
            .where((d) => d.id == id)
            .firstOrNull;
        if (item == null) {
          return const DomCommandResult.refused('Not on the list anymore.');
        }
        final error = act.imposeDiscipline(id, 'From your Dom');
        if (error != null) return DomCommandResult.refused(error);
        return DomCommandResult.done(
          item.punishment
              ? 'Your Dom punishes you: ${item.title}'
              : 'Your Dom rewards you: ${item.title}',
        );
      case DomCommandType.suggest:
        final raw = args['suggestion'];
        if (raw is! Map) return const DomCommandResult.refused('Empty.');
        final suggestion = Suggestion.fromJson(
          Map<String, dynamic>.from(raw),
        );
        if (suggestion.title.trim().isEmpty) {
          return const DomCommandResult.refused('A suggestion needs a title.');
        }
        suggestions
          ..removeWhere((s) => s.id == suggestion.id)
          ..insert(0, suggestion);
        return DomCommandResult.done(
          'Your Dom wants something new: ${suggestion.title}. Answer them.',
        );
      case DomCommandType.toyLevel:
        final level = ((args['level'] as num?)?.toDouble() ?? 0).clamp(
          0.0,
          act.toyLimit,
        );
        final error = act.toyLevel(level);
        if (error != null) return DomCommandResult.refused(error);
        return DomCommandResult.done('Toy at ${(level * 100).round()}%');
      case DomCommandType.toyStop:
        act.toyStop();
        return const DomCommandResult.done('Your Dom stopped your toy.');
      case DomCommandType.setRules:
        rules
          ..clear()
          ..addAll([
            for (final r in args['rules'] as List? ?? const [])
              DomRule.fromJson(Map<String, dynamic>.from(r as Map)),
          ]);
        return DomCommandResult.done(
          rules.isEmpty
              ? 'Your Dom dropped all standing rules.'
              : 'Your Dom set ${rules.length} standing rule(s). Break one and '
                    'it bites on its own.',
        );
      case DomCommandType.demandPhoto:
        final what = '${args['what'] ?? ''}'.trim();
        if (what.isEmpty) return const DomCommandResult.refused('Of what?');
        photos.insert(0, PhotoDemand(id: command.id, what: what, at: _clock()));
        return DomCommandResult.done('Your Dom wants a photo: $what. Now.');
      case DomCommandType.message:
        final text = '${args['text'] ?? ''}'.trim();
        if (text.isEmpty) return const DomCommandResult.refused('Say what?');
        final short = text.length > 280 ? text.substring(0, 280) : text;
        return DomCommandResult.done('Your Dom: $short');
      case DomCommandType.answerBeg:
        final beg = SubBeg.byName(args['beg']);
        if (beg == null || begging.remove(beg) == null) {
          return const DomCommandResult.refused('Nobody begged for that.');
        }
        final yes = args['approve'] == true;
        return DomCommandResult.done(switch ((beg, yes)) {
          (SubBeg.orgasm, true) => 'Your Dom lets you cum. Now, and say thank you.',
          (SubBeg.orgasm, false) => "Denied. You don't get to cum.",
          (SubBeg.touch, true) => 'Your Dom lets you touch yourself. No cumming.',
          (SubBeg.touch, false) => 'Denied. Hands off.',
        });
      case DomCommandType.schedule:
        final raw = args['command'];
        if (raw is! Map) return const DomCommandResult.refused('Plan what?');
        final DomCommand inner;
        try {
          inner = DomCommand.fromJson(Map<String, dynamic>.from(raw));
        } on FormatException {
          return const DomCommandResult.refused('This app does not know it.');
        }
        if (!inner.type.canBePlanned) {
          return const DomCommandResult.refused('That cannot be planned.');
        }
        final when = DateTime.tryParse('${args['run_at']}')?.toLocal();
        if (when == null) return const DomCommandResult.refused('When?');
        final now = _clock();
        if (when.isAfter(now.add(const Duration(days: 30)))) {
          return const DomCommandResult.refused('At most 30 days ahead.');
        }
        var order = ScheduledOrder(
          id: command.id,
          command: inner,
          runAt: when,
          daily: args['daily'] == true,
        );
        if (!when.isAfter(now)) {
          if (!order.daily) {
            return const DomCommandResult.refused('That time is gone.');
          }
          order = order.nextDay(now);
        }
        if (scheduled.length >= 30) {
          return const DomCommandResult.refused('30 planned orders at most.');
        }
        scheduled
          ..add(order)
          ..sort((a, b) => a.runAt.compareTo(b.runAt));
        return DomCommandResult.done('Your Dom planned: ${order.label}');
      case DomCommandType.cancelScheduled:
        final id = '${args['id'] ?? ''}';
        final order = scheduled.where((o) => o.id == id).firstOrNull;
        if (order == null) {
          return const DomCommandResult.refused('Nothing planned under that.');
        }
        scheduled.remove(order);
        return DomCommandResult.done('Your Dom called off: ${order.label}');
      case DomCommandType.ritual:
        final name = '${args['name'] ?? ''}'.trim().isEmpty
            ? 'Ritual'
            : '${args['name']}'.trim();
        final steps = (args['steps'] as List? ?? const []).take(12).toList();
        if (steps.isEmpty) {
          return const DomCommandResult.refused('A ritual needs steps.');
        }
        final done = <String>[], skipped = <String>[];
        for (final (i, raw) in steps.indexed) {
          DomCommand step;
          try {
            final json = Map<String, dynamic>.from(raw as Map);
            step = DomCommand.fromJson({
              'id': '${command.id}#$i',
              'type': json['type'],
              'args': json['args'] ?? const {},
            });
          } catch (_) {
            skipped.add('an unknown step');
            continue;
          }
          if (!step.type.canBePlanned || step.type == DomCommandType.ritual) {
            skipped.add(step.label);
            continue;
          }
          final result = _run(step);
          if (result.ok) {
            done.add(result.message);
          } else {
            skipped.add('${step.label} (${result.message})');
          }
        }
        if (done.isEmpty) {
          return DomCommandResult.refused(
            'Nothing in "$name" could be done: ${skipped.join('; ')}',
          );
        }
        return DomCommandResult.done(
          'Ritual "$name": ${done.join(' · ')}'
          '${skipped.isEmpty ? '' : ' · skipped: ${skipped.join(', ')}'}',
        );
      case DomCommandType.setCheckIn:
        final hours = ((args['hours'] as num?)?.toInt() ?? 0).clamp(0, 24);
        checkInHours = hours;
        lastCheckIn = _clock();
        _checkInMissed = false;
        return DomCommandResult.done(
          hours == 0
              ? 'Your Dom stopped the check-ins.'
              : 'Check in with your Dom every $hours h while you are locked. '
                    'Miss one and they know.',
        );
      case DomCommandType.watchMedia:
        final path = '${args['path'] ?? ''}'.trim();
        if (path.isEmpty) return const DomCommandResult.refused('Watch what?');
        final title = '${args['title'] ?? ''}'.trim().isEmpty
            ? 'a video'
            : '${args['title']}'.trim();
        watchOrders.insert(
          0,
          WatchOrder(id: command.id, title: title, path: path, at: _clock()),
        );
        return DomCommandResult.done('Your Dom wants you to watch: $title. Now.');
      case DomCommandType.trance:
        final minutes = ((args['minutes'] as num?)?.toInt() ?? 10).clamp(1, 60);
        final mantra = '${args['mantra'] ?? ''}'.trim();
        tranceOrders.insert(
          0,
          TranceOrder(
            id: command.id,
            minutes: minutes,
            mantra: mantra,
            at: _clock(),
          ),
        );
        return DomCommandResult.done(
          'Your Dom sends you under: ${formatDomMinutes(minutes)} of trance'
          '${mantra.isEmpty ? '' : ', and you will come back saying "$mantra"'}.',
        );
      case DomCommandType.demandVideo:
        final what = '${args['what'] ?? ''}'.trim();
        if (what.isEmpty) return const DomCommandResult.refused('Of what?');
        photos.insert(
          0,
          PhotoDemand(id: command.id, what: what, at: _clock(), video: true),
        );
        return DomCommandResult.done('Your Dom wants a video: $what. Film it.');
      case DomCommandType.setDailyGoal:
        final goal = ((args['goal'] as num?)?.toInt() ?? 1).clamp(1, 20);
        final error = act.setDailyGoal(goal);
        if (error != null) return DomCommandResult.refused(error);
        return DomCommandResult.done(
          'Your Dom wants $goal task(s) a day from you now.',
        );
      case DomCommandType.setProfile:
        final profile = '${args['profile'] ?? ''}';
        if (profile != 'hard' && profile != 'extreme') {
          return const DomCommandResult.refused('Unknown profile.');
        }
        final error = act.setProfile(profile);
        if (error != null) return DomCommandResult.refused(error);
        return DomCommandResult.done(
          profile == 'extreme'
              ? 'Your Dom put you on Extreme. Expired tasks and missed days '
                    'get punished now.'
              : 'Your Dom put you back on Hard.',
        );
    }
  }
}
