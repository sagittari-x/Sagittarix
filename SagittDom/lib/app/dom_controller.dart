import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:sagittarix_core/dom_link.dart'
    show
        DiscoveredSub,
        DomCatalog,
        DomCommandResult,
        DomLink,
        DomLinkError,
        DomLinkInfo;
import 'package:sagittarix_core/sagittarix_core.dart'
    show SagittarixComponent, SharedProfileCard;

import '../data/demo_sub.dart';
import '../models/models.dart';

enum Section {
  overview('Your sub', 'Overview'),
  session('Lock & keys', 'Lock & keys'),
  orders('Orders', 'Orders'),
  discipline('Rewards & punishments', 'Discipline'),
  toy('Toy control', 'Toy'),
  suggestions('Suggestions', 'Suggestions'),
  rituals('Rituals & plans', 'Rituals'),
  history('What they did', 'History'),
  connection('Connection', 'Connection');

  const Section(this.title, this.label);

  /// Shown in the top bar.
  final String title;

  /// Shown in the navigation.
  final String label;
}

/// Reads the sub's status; [DomLink.status] outside tests.
typedef StatusFetcher =
    Future<SubStatus> Function(DomLinkInfo link, String deviceId);

/// Sends one order; [DomLink.command] outside tests.
typedef CommandSender =
    Future<(DomCommandResult, SubStatus)> Function(
      DomLinkInfo link,
      String deviceId,
      DomCommand command,
    );

/// Reads a proof picture; [DomLink.proof] outside tests.
typedef ProofFetcher =
    Future<List<int>?> Function(
      DomLinkInfo link,
      String deviceId,
      String proofId,
    );

/// Reads the sub's lists; [DomLink.catalog] outside tests.
typedef CatalogFetcher =
    Future<DomCatalog> Function(DomLinkInfo link, String deviceId);

/// The Dom app's state.
///
/// Until a sub is paired everything runs on demo data. Once paired, the
/// status comes from the sub's hub every few seconds (D1), orders go to the
/// sub's app through the outbox, which keeps them until the sub can be
/// reached (D2), and the toy is driven live (D3).
class DomController extends ChangeNotifier {
  DomController({
    DemoSub? demo,
    DateTime Function()? clock,
    this.store,
    StatusFetcher? fetchStatus,
    CommandSender? sendCommand,
    CatalogFetcher? fetchCatalog,
    ProofFetcher? fetchProof,
    Future<List<DiscoveredSub>> Function()? discover,
    this.pollEvery = const Duration(seconds: 5),
  }) : _clock = clock ?? DateTime.now,
       _fetchStatus = fetchStatus ?? DomLink.status,
       _sendCommand = sendCommand ?? DomLink.command,
       _fetchCatalog = fetchCatalog ?? DomLink.catalog,
       _fetchProof = fetchProof ?? DomLink.proof,
       _discover = discover ?? DomLink.discover {
    final seed = demo ?? DemoSub.build(_clock());
    _demo = seed;
    _sub = seed.status;
    library = seed.library;
    discipline = seed.discipline;
    queue = seed.queue;
    suggestions = seed.suggestions;
    history = seed.history;
    outbox = seed.outbox;
    _loadLink();
    _loadRituals();
  }

  final DateTime Function() _clock;
  /// Where the pairing is kept (null in tests: memory only).
  final SagittarixComponent? store;
  final StatusFetcher _fetchStatus;
  final CommandSender _sendCommand;
  final CatalogFetcher _fetchCatalog;
  final ProofFetcher _fetchProof;
  final _proofs = <String, Uint8List?>{};

  /// The picture the sub attached as proof; null when it is not there
  /// (taken on another device, deleted, or no sub paired).
  Future<Uint8List?> proof(String proofId) async {
    final current = link;
    if (current == null || proofId.isEmpty) return null;
    if (_proofs.containsKey(proofId)) return _proofs[proofId];
    final bytes = await _fetchProof(current, deviceId, proofId);
    final image = bytes == null ? null : Uint8List.fromList(bytes);
    if (_proofs.length > 20) _proofs.remove(_proofs.keys.first);
    return _proofs[proofId] = image;
  }
  final Future<List<DiscoveredSub>> Function() _discover;
  final Duration pollEvery;
  late final DemoSub _demo;

  static const _linkKey = 'link';

  Section _section = Section.overview;
  Section get section => _section;

  late SubStatus _sub;
  SubStatus get sub => _sub;
  late List<SubTask> library;
  late List<Discipline> discipline;
  late List<SubTask> queue;
  late List<Suggestion> suggestions;
  late List<HistoryEntry> history;
  late List<PendingCommand> outbox;

  /// Whether the sub's hub can be reached right now.
  bool connected = true;

  // ---- Link to the sub (stage D1)

  String deviceId = '';
  String deviceName = '';

  /// The paired sub, or null while on demo data.
  DomLinkInfo? link;

  /// Why the last status read failed (null when it worked).
  String? linkError;

  /// When the last status arrived.
  DateTime? statusAt;

  Timer? _poll;
  bool _polling = false;
  bool _flushing = false;

  /// When the sub's lists were last read.
  DateTime? catalogAt;

  static const _catalogEvery = Duration(minutes: 2);

  bool get isDemo => link == null;

  void _loadLink() {
    try {
      final raw = store?.getString(_linkKey);
      final json = raw == null
          ? const <String, dynamic>{}
          : jsonDecode(raw) as Map<String, dynamic>;
      deviceId = json['device_id'] as String? ?? '';
      deviceName = json['device_name'] as String? ?? '';
      final saved = json['link'];
      if (saved is Map) {
        link = DomLinkInfo.fromJson(Map<String, dynamic>.from(saved));
        final last = json['last_status'];
        outbox = [
          for (final item in json['outbox'] as List? ?? const [])
            PendingCommand.fromJson(Map<String, dynamic>.from(item as Map)),
        ];
        _safetySeen = DateTime.tryParse('${json['safety_seen']}');
        if (last is Map) {
          connected = false;
          _showStatus(SubStatus.fromJson(Map<String, dynamic>.from(last)));
        }
        final catalog = json['catalog'];
        if (catalog is Map) {
          _useCatalog(DomCatalog.fromJson(Map<String, dynamic>.from(catalog)));
        }
      }
    } catch (_) {
      // A damaged pairing starts over; the Dom pairs again.
      link = null;
    }
    if (deviceId.isEmpty) {
      final rnd = Random.secure();
      deviceId = base64Url.encode(List.generate(12, (_) => rnd.nextInt(256)));
    }
    // Android always reports "localhost", so only a PC uses its host name.
    if (deviceName.isEmpty || deviceName == 'localhost') {
      deviceName =
          kIsWeb || !Platform.isWindows || Platform.localHostname.isEmpty
          ? 'Dom'
          : Platform.localHostname;
    }
    _saveLink();
  }

  void _saveLink() {
    unawaited(
      store?.setString(
            _linkKey,
            jsonEncode({
              'device_id': deviceId,
              'device_name': deviceName,
              'link': link?.toJson(),
              'last_status': link == null ? null : _sub.toJson(),
              'safety_seen': _safetySeen?.toUtc().toIso8601String(),
              'catalog': link == null
                  ? null
                  : DomCatalog(
                      tasks: library,
                      discipline: discipline,
                      sessionModes: sessionModes,
                      card: subCard,
                      media: media,
                    ).toJson(),
              'outbox': [
                for (final item in outbox)
                  if (item.command != null) item.toJson(),
              ],
            }),
          ) ??
          Future.value(),
    );
  }

  /// Starts reading the sub's status every [pollEvery].
  void startPolling() {
    _poll?.cancel();
    if (link == null) return;
    _poll = Timer.periodic(pollEvery, (_) => unawaited(refresh()));
    unawaited(refresh());
  }

  void stopPolling() {
    _poll?.cancel();
    _poll = null;
  }

  @override
  void dispose() {
    stopPolling();
    _pattern?.cancel();
    unawaited(_notices.close());
    super.dispose();
  }

  /// Reads the sub's status once.
  Future<void> refresh() async {
    final current = link;
    if (current == null || _polling) return;
    _polling = true;
    try {
      final status = await _fetchStatus(current, deviceId);
      if (link != current) return; // forgotten meanwhile
      _showStatus(status);
      connected = true;
      linkError = null;
      final lists = catalogAt;
      if (lists == null || _clock().difference(lists) > _catalogEvery) {
        await _refreshCatalog(current);
      }
      _saveLink();
      if (outbox.isNotEmpty) unawaited(flush());
    } on DomLinkError catch (error) {
      if (link != current) return;
      connected = false;
      linkError = error.message;
      if (error.unpaired) _dropLink(error.message);
    } catch (error) {
      if (link != current) return;
      connected = false;
      linkError = 'Your sub cannot be reached right now.';
    } finally {
      _polling = false;
      notifyListeners();
    }
  }

  /// What changed at the sub's since the last status, as short notices for
  /// the Dom (the shell shows them as they come).
  final _notices = StreamController<String>.broadcast();
  Stream<String> get notices => _notices.stream;

  /// Notices since the Dom last opened History.
  int unseen = 0;

  void markSeen() {
    if (unseen == 0) return;
    unseen = 0;
    notifyListeners();
  }

  static String _safetyNotice(String name, HistoryEntry entry) =>
      '$name: ${entry.text}. Stop and check on them, aftercare first.';

  /// Compares two statuses of the same sub and words what happened.
  static List<String> changes(SubStatus before, SubStatus after) {
    final name = after.name;
    final out = <String>[];
    final seen = {for (final e in before.recent) '${e.at}|${e.text}'};
    for (final entry in after.recent.reversed) {
      if (seen.contains('${entry.at}|${entry.text}')) continue;
      if (entry.at.isBefore(before.at ?? DateTime(0))) continue;
      switch (entry.kind) {
        case HistoryKind.done:
          out.add('$name did it: ${entry.text}');
        case HistoryKind.skipped:
          out.add('$name skipped ${entry.text}. Punish them?');
        case HistoryKind.expired:
          out.add('$name let ${entry.text} expire. Punish them?');
        case HistoryKind.safety:
          out.add(_safetyNotice(name, entry));
        default:
          break;
      }
    }
    for (final beg in after.begging.keys) {
      if (!before.begging.containsKey(beg)) out.add('$name begs you ${beg.what}.');
    }
    final wasBegging = before.session?.releaseRequested ?? false;
    final begs = after.session?.releaseRequested ?? false;
    if (begs && !wasBegging) out.add('$name begs you to let them out.');
    if (before.session == null && after.session != null) {
      out.add('$name is ${after.app.sessionState.toLowerCase()} now.');
    }
    if (before.session != null && after.session == null) {
      out.add(
        "$name's ${after.app.sessionName.toLowerCase()} session ended.",
      );
    }
    final answered = {
      for (final s in before.suggestions)
        if (s.state == SuggestionState.waiting) s.id,
    };
    for (final s in after.suggestions) {
      if (!answered.contains(s.id)) continue;
      if (s.state == SuggestionState.approved) {
        out.add('$name accepted: ${s.title}');
      } else if (s.state == SuggestionState.refused) {
        out.add('$name refused: ${s.title}. Make them regret it?');
      }
    }
    for (final e in after.counters.entries) {
      final was = before.counters[e.key] ?? 0;
      if (e.value > was) out.add('$name: ${e.key} ${e.value} today.');
    }
    if (before.task?.task.id != after.task?.task.id && after.task != null) {
      out.add('$name has a new task: ${after.task!.task.title}');
    }
    return out;
  }

  /// The sub's latest safeword, emergency release, panic or missed
  /// check-in the Dom has not acknowledged yet. Shown on top of Overview.
  HistoryEntry? safety;

  /// Whose alert it is; it outlives the pairing.
  String safetyName = '';

  /// Safety entries up to here are acknowledged (the sub's clock).
  DateTime? _safetySeen;

  void acknowledgeSafety() {
    final alert = safety;
    if (alert == null) return;
    if (link != null) _safetySeen = alert.at;
    safety = null;
    _saveLink();
    notifyListeners();
  }

  void _showStatus(SubStatus status) {
    if (link != null &&
        connected &&
        statusAt != null &&
        status.name == _sub.name) {
      final news = changes(_sub, status);
      if (news.isNotEmpty) {
        unseen += news.length;
        news.forEach(_notices.add);
      }
    }
    // Whether or not the sub could be reached when it happened.
    final seen = _safetySeen ??= status.at ?? _clock();
    for (final entry in status.recent) {
      if (entry.kind != HistoryKind.safety ||
          !entry.at.isAfter(seen) ||
          !entry.at.isAfter(safety?.at ?? seen)) {
        continue;
      }
      safety = entry;
      safetyName = status.name;
      if (!connected) _notices.add(_safetyNotice(status.name, entry));
    }
    _sub = _withPending(status);
    statusAt = status.at ?? _clock();
    history = [...status.recent]
      ..sort((a, b) => b.at.compareTo(a.at));
    queue = _sub.queue;
    // Suggestions still in the outbox show as waiting on top.
    suggestions = [
      for (final item in outbox)
        if (item.command?.type == DomCommandType.suggest)
          Suggestion.fromJson(
            Map<String, dynamic>.from(item.command!.args['suggestion'] as Map),
          ),
      ...status.suggestions,
    ];
  }

  void _useCatalog(DomCatalog catalog) {
    media = catalog.media;
    library = catalog.tasks;
    discipline = catalog.discipline;
    if (catalog.sessionModes.isNotEmpty) sessionModes = catalog.sessionModes;
    subCard = catalog.card;
  }

  /// The sub's profile card, when they have one.
  SharedProfileCard? subCard;

  /// Videos from the sub's Library the Dom can order them to watch.
  List<DomMedia> media = const [];

  /// How the sub's app can run a session; the demo uses sagitt.puppy's.
  List<String> sessionModes = const ['Cage', 'Belt', 'Cage + plug', 'Plug only'];

  Future<void> _refreshCatalog(DomLinkInfo current) async {
    try {
      final catalog = await _fetchCatalog(current, deviceId);
      if (link != current) return;
      _useCatalog(catalog);
      catalogAt = _clock();
    } catch (_) {
      // The lists are a convenience; the status still counts.
    }
  }

  /// Sends what waits in the outbox, oldest first. Stops at the first
  /// order the sub's app cannot be reached for.
  Future<void> flush() async {
    final current = link;
    if (current == null || _flushing) return;
    _flushing = true;
    try {
      while (outbox.isNotEmpty && link == current) {
        final pending = outbox.first;
        final command = pending.command;
        if (command == null) {
          outbox = outbox.sublist(1);
          continue;
        }
        final (result, status) = await _sendCommand(current, deviceId, command);
        if (link != current) return;
        outbox = [
          for (final item in outbox)
            if (item.command?.id != command.id) item,
        ];
        // What was ordered is not always what was done: say so.
        if (!result.ok) {
          _notices.add('Refused: ${command.label} (${result.message})');
        } else if (result.message.contains('(capped)')) {
          _notices.add('${command.label}: ${result.message}');
        }
        connected = true;
        linkError = null;
        _showStatus(status);
        _saveLink();
        notifyListeners();
      }
    } on DomLinkError catch (error) {
      if (link == current) {
        connected = false;
        linkError = error.message;
        if (error.unpaired) _dropLink(error.message);
      }
    } catch (error) {
      if (link == current) {
        connected = false;
        linkError = 'Your sub cannot be reached right now.';
      }
    } finally {
      _flushing = false;
      notifyListeners();
    }
  }

  /// Looks for subs' hubs on the network.
  Future<List<DiscoveredSub>> discover() => _discover();

  /// Pairs with the sub's hub using the code they read out.
  Future<void> pair({
    required SubApp app,
    required String address,
    required String code,
  }) async {
    final paired = await DomLink.pair(
      app: app,
      address: address,
      code: code,
      deviceId: deviceId,
      deviceName: deviceName,
    );
    usePairing(paired);
  }

  /// Switches from the demo to [paired] and starts reading their status.
  @visibleForTesting
  void usePairing(DomLinkInfo paired) {
    link = paired;
    linkError = null;
    connected = false; // until their first status
    _safetySeen = null;
    outbox = [];
    queue = [];
    suggestions = [];
    catalogAt = null;
    _saveLink();
    notifyListeners();
    startPolling();
  }

  /// Forgets the paired sub and goes back to the demo.
  void forget() => _dropLink(null);

  void _dropLink(String? reason) {
    stopPolling();
    _pattern?.cancel();
    _pattern = null;
    activePattern = null;
    link = null;
    linkError = reason;
    connected = true;
    _safetySeen = null;
    _sub = _demo.status;
    history = _demo.history;
    outbox = _demo.outbox;
    library = _demo.library;
    discipline = _demo.discipline;
    queue = _demo.queue;
    suggestions = _demo.suggestions;
    subCard = null;
    media = const [];
    catalogAt = null;
    _demoScheduled = [];
    _saveLink();
    notifyListeners();
  }

  static final _ids = Random.secure();

  /// While paired, an order goes to the outbox and out to the sub's app.
  /// Returns true when it was sent that way (and the demo must not change).
  bool _order(DomCommandType type, Map<String, Object?> args) {
    if (link == null) return false;
    final now = _clock();
    final command = DomCommand(
      id: '${now.microsecondsSinceEpoch}-${_ids.nextInt(1 << 32)}',
      type: type,
      at: now,
      args: args,
    );
    outbox = [...outbox, PendingCommand(now, command.label, command: command)];
    _sub = _withPending(_sub);
    _saveLink();
    notifyListeners();
    unawaited(flush());
    return true;
  }

  /// [status] with the settings still in the outbox applied, so the next
  /// change builds on them.
  SubStatus _withPending(SubStatus status) {
    final changed = <String, Object?>{};
    for (final item in outbox) {
      final args = item.command?.args ?? const {};
      switch (item.command?.type) {
        case DomCommandType.setRules:
          changed['rules'] = args['rules'];
        case DomCommandType.setDailyGoal:
          changed['daily_goal'] = args['goal'];
        case DomCommandType.setProfile:
          changed['profile'] = args['profile'];
        case DomCommandType.setQueue:
          changed['queue'] = [
            for (final id in args['task_ids'] as List? ?? const [])
              ...[...library, ...status.queue]
                  .where((task) => task.id == id)
                  .take(1)
                  .map((task) => task.toJson()),
          ];
        default:
      }
    }
    return changed.isEmpty
        ? status
        : SubStatus.fromJson({...status.toJson(), ...changed});
  }

  /// Sends the whole queue in its new order. Shown at once, confirmed by
  /// the next status.
  bool _sendQueue(List<SubTask> next) {
    if (link == null) return false;
    queue = next;
    return _order(DomCommandType.setQueue, {
      'task_ids': [for (final t in next) t.id],
    });
  }

  // ---- Standing rules, goal and profile

  /// The rules the sub's app enforces; demo rules while unpaired.
  List<DomRule> get rules => link == null ? _demoRules : _sub.rules;
  List<DomRule> _demoRules = const [];

  void setRules(List<DomRule> next) {
    if (_order(DomCommandType.setRules, {
      'rules': [for (final r in next) r.toJson()],
    })) {
      return;
    }
    _demoRules = next;
    _log(HistoryKind.dom, 'Rules set: ${next.length}');
    notifyListeners();
  }

  void addRule(DomRule rule) => setRules([...rules, rule]);

  void removeRule(String id) =>
      setRules([for (final r in rules) if (r.id != id) r]);

  /// Allows or denies what the sub begs for.
  void answerBeg(SubBeg beg, {required bool approve}) {
    if (!_sub.begging.containsKey(beg)) return;
    if (_order(DomCommandType.answerBeg, {
      'beg': beg.name,
      'approve': approve,
    })) {
      return;
    }
    _sub = SubStatus.fromJson({
      ..._sub.toJson(),
      'begging': {
        for (final e in _sub.begging.entries)
          if (e.key != beg) e.key.name: e.value.toUtc().toIso8601String(),
      },
    });
    _log(
      HistoryKind.dom,
      '${approve ? 'You allowed them' : 'You denied them'} ${beg.what}',
    );
    notifyListeners();
  }

  /// Says [text] to the sub: it pops up on their screen.
  void say(String text) {
    if (text.trim().isEmpty) return;
    if (_order(DomCommandType.message, {'text': text.trim()})) return;
    _log(HistoryKind.dom, 'You said: ${text.trim()}');
    notifyListeners();
  }

  /// Makes the sub take a picture of [what]; it shows up in History.
  void demandPhoto(String what) {
    if (what.trim().isEmpty) return;
    if (_order(DomCommandType.demandPhoto, {'what': what.trim()})) return;
    _log(HistoryKind.dom, 'Demanded a photo: ${what.trim()}');
    notifyListeners();
  }

  void setDailyGoal(int goal) {
    if (_order(DomCommandType.setDailyGoal, {'goal': goal})) return;
    _sub = SubStatus.fromJson({..._sub.toJson(), 'daily_goal': goal});
    _log(HistoryKind.dom, 'Daily goal: $goal');
    notifyListeners();
  }

  void setProfile(String profile) {
    if (_order(DomCommandType.setProfile, {'profile': profile})) return;
    _sub = SubStatus.fromJson({..._sub.toJson(), 'profile': profile});
    _log(HistoryKind.dom, 'Profile: $profile');
    notifyListeners();
  }

  void go(Section section) {
    if (section == _section) return;
    _section = section;
    if (section == Section.history) unseen = 0;
    notifyListeners();
  }

  void _log(HistoryKind kind, String text) =>
      history = [HistoryEntry(_clock(), kind, text), ...history];

  SubStatus _withSub({
    ActiveTask? task,
    LockSession? session,
    ToyState? toy,
    int? coins,
    int? xp,
  }) => SubStatus.fromJson({
    ..._sub.toJson(),
    'task': ?task?.toJson(),
    'session': ?session?.toJson(),
    'toy': ?toy?.toJson(),
    'coins': ?coins,
    'xp': ?xp,
  });

  // ---- Orders

  void assign(SubTask task) {
    if (_order(DomCommandType.assignTask, {
      'task_id': task.id,
      'title': task.title,
    })) {
      return;
    }
    _sub = _withSub(task: ActiveTask(task, _clock(), byDom: true));
    _log(HistoryKind.dom, 'You ordered: ${task.title}');
    notifyListeners();
  }

  void enqueue(SubTask task) {
    if (_sendQueue([...queue, task])) return;
    queue = [...queue, task];
    _log(HistoryKind.dom, 'Queued: ${task.title}');
    notifyListeners();
  }

  void removeFromQueue(int index) {
    if (_sendQueue([...queue]..removeAt(index))) return;
    queue = [...queue]..removeAt(index);
    notifyListeners();
  }

  /// Moves a queued task; [to] is its index after the move.
  void moveInQueue(int from, int to) {
    final list = [...queue];
    final item = list.removeAt(from);
    list.insert(to, item);
    if (_sendQueue(list)) return;
    queue = list;
    notifyListeners();
  }

  // ---- Lock & keys

  void changeLockTime(int minutes, String reason) {
    final session = _sub.session;
    final end = session?.plannedEnd;
    if (session == null || end == null) return;
    if (_order(DomCommandType.lockTime, {
      'minutes': minutes,
      'reason': reason,
    })) {
      return;
    }
    _sub = _withSub(
      session: session.copyWith(
        plannedEnd: end.add(Duration(minutes: minutes)),
        events: [
          LockEvent(_clock(), minutes, reason, byDom: true),
          ...session.events,
        ],
      ),
    );
    _log(
      HistoryKind.lock,
      '${minutes > 0 ? 'Added' : 'Took off'} ${_duration(minutes.abs())}: '
      '$reason',
    );
    notifyListeners();
  }

  /// Locks the sub up: [minutes] in [mode], the end hidden from them when
  /// [hidden], [penaltyMinutes] added for every skipped task.
  void startSession({
    required int minutes,
    required String mode,
    required bool hidden,
    int penaltyMinutes = 120,
  }) {
    if (_sub.session != null) return;
    if (_order(DomCommandType.startSession, {
      'minutes': minutes,
      'mode': mode,
      'hidden': hidden,
      'penalty_minutes': penaltyMinutes,
    })) {
      return;
    }
    final now = _clock();
    _sub = _withSub(
      session: LockSession(
        startedAt: now,
        plannedEnd: now.add(Duration(minutes: minutes)),
        hiddenFromSub: hidden,
        events: [LockEvent(now, 0, 'Locked up by you · $mode', byDom: true)],
      ),
    );
    _log(HistoryKind.lock, 'You locked them up: $mode, ${_duration(minutes)}');
    notifyListeners();
  }

  void setTimerHidden(bool hidden) {
    final session = _sub.session;
    if (session == null) return;
    if (_order(DomCommandType.hideTimer, {'hidden': hidden})) return;
    _sub = _withSub(session: session.copyWith(hiddenFromSub: hidden));
    _log(
      HistoryKind.dom,
      hidden ? 'Hid the timer from your sub' : 'Showed your sub the timer',
    );
    notifyListeners();
  }

  void answerRelease({required bool approve}) {
    final session = _sub.session;
    if (session == null || !session.releaseRequested) return;
    if (_order(DomCommandType.answerRelease, {'approve': approve})) return;
    _sub = approve
        ? SubStatus.fromJson({..._sub.toJson(), 'session': null})
        : _withSub(session: session.copyWith(releaseRequested: false));
    _log(
      HistoryKind.dom,
      approve ? 'You granted early release' : 'You refused early release',
    );
    notifyListeners();
  }

  // ---- Discipline

  void impose(Discipline item) {
    if (_order(DomCommandType.discipline, {
      'item_id': item.id,
      'title': item.title,
      'punishment': item.punishment,
    })) {
      return;
    }
    _log(
      item.punishment ? HistoryKind.punishment : HistoryKind.reward,
      '${item.punishment ? 'Punishment' : 'Reward'}: ${item.title}',
    );
    notifyListeners();
  }

  // ---- Toy

  /// The toy level the Dom set last, while paired (0–1).
  double? _toyWanted;
  bool _toySending = false;

  /// Why the last toy order did not go through (null when it did).
  String? toyError;

  void setToyLevel(double level) {
    final toy = _sub.toy;
    if (toy == null || !toy.connected) return;
    final capped = level.clamp(0.0, toy.limit);
    _sub = _withSub(
      toy: ToyState(
        connected: toy.connected,
        name: toy.name,
        backend: toy.backend,
        limit: toy.limit,
        level: capped,
      ),
    );
    notifyListeners();
    if (link != null) {
      // Live: only the newest level matters, nothing waits in the outbox.
      _toyWanted = capped;
      unawaited(_pushToy());
    }
  }

  Future<void> _pushToy() async {
    final current = link;
    if (current == null || _toySending) return;
    _toySending = true;
    try {
      while (_toyWanted != null && link == current) {
        final level = _toyWanted!;
        _toyWanted = null;
        final now = _clock();
        final (result, _) = await _sendCommand(
          current,
          deviceId,
          DomCommand(
            id: 'toy-${now.microsecondsSinceEpoch}',
            type: level <= 0 ? DomCommandType.toyStop : DomCommandType.toyLevel,
            at: now,
            args: {'level': level},
          ),
        );
        toyError = result.ok ? null : result.message;
      }
    } catch (error) {
      toyError = error is DomLinkError ? error.message : '$error';
      _toyWanted = null;
    } finally {
      _toySending = false;
      notifyListeners();
    }
  }

  void stopToy() {
    _pattern?.cancel();
    _pattern = null;
    activePattern = null;
    setToyLevel(0);
  }

  // ---- Toy patterns (driven from the Dom's side, step by step)

  static const patterns = ['Pulse', 'Wave', 'Tease', 'Escalate'];

  Timer? _pattern;

  /// The pattern running now, or null.
  String? activePattern;

  /// Level 0–1 of [name] at [t] seconds; the sub's limit caps it later.
  static double patternLevel(String name, double t) => switch (name) {
    'Pulse' => (t % 2) < 1 ? 1 : .15,
    'Wave' => .55 + .45 * sin(t / 6 * 2 * pi),
    'Tease' => (t % 9) > 7.5 ? 1 : .2 + .1 * sin(t * 2),
    'Escalate' => min(1, .1 + t / 90),
    _ => 0,
  };

  void startPattern(String name) {
    final toy = _sub.toy;
    if (toy == null || !toy.connected) return;
    _pattern?.cancel();
    activePattern = name;
    final started = _clock();
    void step() {
      final t = _clock().difference(started).inMilliseconds / 1000;
      final toyNow = _sub.toy;
      if (toyNow == null || !toyNow.connected) {
        stopToy();
        return;
      }
      setToyLevel(patternLevel(name, t) * toyNow.limit);
    }

    step();
    _pattern = Timer.periodic(const Duration(milliseconds: 400), (_) => step());
    notifyListeners();
  }

  // ---- Suggestions

  void suggest({
    required SuggestionKind kind,
    required String title,
    required String description,
    required OnApproval onApproval,
    int intensity = 3,
    int minutes = 30,
  }) {
    final suggestion = Suggestion(
      id: '${_clock().microsecondsSinceEpoch}',
      kind: kind,
      title: title,
      description: description,
      onApproval: onApproval,
      sentAt: _clock(),
      intensity: intensity,
      minutes: minutes,
    );
    if (_order(DomCommandType.suggest, {'suggestion': suggestion.toJson()})) {
      suggestions = [suggestion, ...suggestions];
      notifyListeners();
      return;
    }
    suggestions = [suggestion, ...suggestions];
    _log(HistoryKind.dom, 'Suggested: $title');
    notifyListeners();
  }

  // ---- Videos

  /// Orders the sub to watch [video] from their own Library.
  void watchMedia(DomMedia video) {
    if (_order(DomCommandType.watchMedia, video.toJson())) return;
    _log(HistoryKind.dom, 'Ordered to watch: ${video.title}');
    notifyListeners();
  }

  /// Sends the sub into a trance for [minutes]; they come back typing
  /// [mantra] (empty: their own), and the score shows up in History.
  void sendUnder(int minutes, String mantra) {
    final args = {'minutes': minutes.clamp(1, 60), 'mantra': mantra.trim()};
    if (_order(DomCommandType.trance, args)) return;
    _log(
      HistoryKind.dom,
      'Sent under: ${formatDomMinutes(minutes)}'
      '${mantra.trim().isEmpty ? '' : ' · "${mantra.trim()}"'}',
    );
    notifyListeners();
  }

  /// Makes the sub film [what]; the video shows up in History.
  void demandVideo(String what) {
    if (what.trim().isEmpty) return;
    if (_order(DomCommandType.demandVideo, {'what': what.trim()})) return;
    _log(HistoryKind.dom, 'Demanded a video: ${what.trim()}');
    notifyListeners();
  }

  // ---- Check-ins

  int _demoCheckIn = 0;

  /// During a session the sub checks in this often (0 = off).
  int get checkInHours => link == null ? _demoCheckIn : _sub.checkInHours;

  void setCheckIn(int hours) {
    if (_order(DomCommandType.setCheckIn, {'hours': hours})) return;
    _demoCheckIn = hours;
    _log(
      HistoryKind.dom,
      hours == 0 ? 'Check-ins off' : 'Check in every $hours h',
    );
    notifyListeners();
  }

  // ---- Plans: orders the sub's app runs at a set time

  List<ScheduledOrder> _demoScheduled = [];

  /// What the sub's app will run and when, soonest first.
  List<ScheduledOrder> get scheduled =>
      link == null ? _demoScheduled : _sub.scheduled;

  /// Plans [type] with [args] for [at] (every day at that time when
  /// [daily]). The sub's app keeps it and runs it, the Dom need not be on.
  void schedule(
    DomCommandType type,
    Map<String, Object?> args,
    DateTime at, {
    bool daily = false,
  }) {
    final now = _clock();
    final inner = DomCommand(id: '', type: type, at: now, args: args);
    final planArgs = {
      'command': inner.toJson(),
      'run_at': at.toUtc().toIso8601String(),
      'daily': daily,
    };
    if (_order(DomCommandType.schedule, planArgs)) return;
    final order = ScheduledOrder(
      id: '${now.microsecondsSinceEpoch}',
      command: inner,
      runAt: at,
      daily: daily,
    );
    _demoScheduled = [..._demoScheduled, order]
      ..sort((a, b) => a.runAt.compareTo(b.runAt));
    _log(HistoryKind.dom, 'Planned: ${order.label}');
    notifyListeners();
  }

  void cancelScheduled(ScheduledOrder order) {
    if (_order(DomCommandType.cancelScheduled, {'id': order.id})) return;
    _demoScheduled = [
      for (final o in _demoScheduled)
        if (o.id != order.id) o,
    ];
    _log(HistoryKind.dom, 'Called off: ${order.label}');
    notifyListeners();
  }

  // ---- Rituals

  static const _ritualsKey = 'rituals';

  /// The Dom's rituals, kept in the Dom app.
  List<DomRitual> rituals = [];

  void _loadRituals() {
    try {
      final raw = store?.getString(_ritualsKey);
      if (raw != null) {
        rituals = [
          for (final r in jsonDecode(raw) as List)
            DomRitual.fromJson(Map<String, dynamic>.from(r as Map)),
        ];
        return;
      }
    } catch (_) {
      // Damaged rituals: the starters come back, the sub is untouched.
    }
    rituals = starterRituals(_clock());
  }

  void _saveRituals() => unawaited(
    store?.setString(
          _ritualsKey,
          jsonEncode([for (final r in rituals) r.toJson()]),
        ) ??
        Future.value(),
  );

  /// Two rituals to start from; the Dom edits or deletes them.
  static List<DomRitual> starterRituals(DateTime now) {
    DomCommand step(DomCommandType type, Map<String, Object?> args) =>
        DomCommand(id: '', type: type, at: now, args: args);
    return [
      DomRitual(
        id: 'bedtime',
        name: 'Bedtime',
        steps: [
          step(DomCommandType.startSession, {
            'minutes': 9 * 60,
            'hidden': true,
            'penalty_minutes': 60,
          }),
          step(DomCommandType.setCheckIn, {'hours': 0}),
          step(DomCommandType.message, {
            'text': 'Locked for the night. You sleep the way I keep you.',
          }),
        ],
      ),
      DomRitual(
        id: 'inspection',
        name: 'Morning inspection',
        steps: [
          step(DomCommandType.demandPhoto, {'what': 'Show me you are still locked'}),
          step(DomCommandType.setDailyGoal, {'goal': 3}),
          step(DomCommandType.message, {
            'text': 'Three orders today. Earn your evening.',
          }),
        ],
      ),
    ];
  }

  void saveRitual(DomRitual ritual) {
    final i = rituals.indexWhere((r) => r.id == ritual.id);
    rituals = [...rituals];
    if (i < 0) {
      rituals.add(ritual);
    } else {
      rituals[i] = ritual;
    }
    _saveRituals();
    notifyListeners();
  }

  void deleteRitual(DomRitual ritual) {
    rituals = [
      for (final r in rituals)
        if (r.id != ritual.id) r,
    ];
    _saveRituals();
    notifyListeners();
  }

  /// Runs every step of [ritual] on the sub now.
  void runRitual(DomRitual ritual) {
    if (_order(DomCommandType.ritual, ritual.toArgs())) return;
    _log(HistoryKind.dom, 'Ritual: ${ritual.name}');
    notifyListeners();
  }

  void planRitual(DomRitual ritual, DateTime at, {bool daily = false}) =>
      schedule(DomCommandType.ritual, ritual.toArgs(), at, daily: daily);

  // ---- Connection

  /// Demo only: shows the app as if the sub were out of reach.
  void setConnected(bool value) {
    if (link != null) return;
    connected = value;
    notifyListeners();
  }
}

String _duration(int minutes) {
  if (minutes < 60) return '$minutes min';
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '$h h' : '$h h $m min';
}

String formatMinutes(int minutes) => _duration(minutes);
