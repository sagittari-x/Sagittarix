import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_dom/app/dom_controller.dart';
import 'package:sagitt_dom/models/models.dart';
import 'package:sagittarix_core/dom_link.dart'
    show DomCatalog, DomCommandResult, DomLinkError, DomLinkInfo;
import 'package:sagittarix_core/sagittarix_core.dart' show SagittarixComponent;

SubStatus _status({String task = 'Lick the plug clean'}) => SubStatus(
  name: 'Rex',
  app: SubApp.puppy,
  device: 'Desk PC',
  level: 7,
  xp: 3100,
  xpForNext: 400,
  coins: 55,
  streak: 12,
  doneToday: 1,
  dailyGoal: 2,
  activity: 'Caged by the keyholder · on a task',
  counters: const {'leaked': 2, 'cock mind': 5},
  task: ActiveTask(
    SubTask(
      id: 't9',
      title: task,
      description: 'Every inch.',
      category: 'Anal',
      intensity: 4,
      minutes: 20,
      xp: 35,
    ),
    DateTime(2026, 11, 19, 20),
  ),
  session: LockSession(
    startedAt: DateTime(2026, 11, 17),
    plannedEnd: DateTime(2026, 11, 22),
    hiddenFromSub: true,
    events: const [],
  ),
  recent: [
    HistoryEntry(DateTime(2026, 11, 19, 19), HistoryKind.skipped, 'Edge x5'),
  ],
  at: DateTime(2026, 11, 19, 20, 5),
);

class _MemoryStore implements SagittarixComponent {
  final _values = <String, String>{};
  @override
  String get id => 'dom';
  @override
  String get location => 'memory';
  @override
  Iterable<String> get keys => _values.keys;
  @override
  String? getString(String key) => _values[key];
  @override
  Future<bool> setString(String key, String value) async {
    _values[key] = value;
    return true;
  }

  @override
  Future<bool> remove(String key) async => _values.remove(key) != null;
}

DomLinkInfo _link() => DomLinkInfo(
  hubId: 'hub',
  name: 'Rex',
  app: SubApp.puppy,
  address: '192.168.1.20:47123',
  secret: 'c2VjcmV0',
);

void main() {
  test('a paired sub replaces the demo with their real status', () async {
    var reply = _status();
    Object? failure;
    final sent = <DomCommand>[];
    final dom = DomController(
      fetchStatus: (link, deviceId) async {
        if (failure != null) throw failure;
        return reply;
      },
      sendCommand: (link, deviceId, command) async {
        if (failure != null) throw failure;
        sent.add(command);
        // The sub's own log carries what the order did.
        reply = SubStatus.fromJson({
          ...reply.toJson(),
          'recent': [
            HistoryEntry(
              DateTime(2026, 11, 19, 20, 6),
              HistoryKind.dom,
              'Done: ${command.label}',
            ).toJson(),
            for (final e in reply.recent) e.toJson(),
          ],
        });
        return (DomCommandResult.done('Done: ${command.label}'), reply);
      },
      fetchCatalog: (link, deviceId) async => DomCatalog(
        tasks: [reply.task!.task],
        discipline: const [],
      ),
      pollEvery: const Duration(hours: 1),
    );
    addTearDown(dom.dispose);
    expect(dom.isDemo, isTrue);
    final demoName = dom.sub.name;

    dom.usePairing(_link());
    await pumpEventQueue();
    expect(dom.isDemo, isFalse);
    expect(dom.connected, isTrue);
    expect(dom.sub.name, 'Rex');
    expect(dom.sub.task!.task.title, 'Lick the plug clean');
    expect(dom.history.single.text, 'Edge x5');

    expect(dom.library.single.id, 't9'); // the sub's own lists

    // Orders go out at once.
    dom.changeLockTime(60, 'Leaked twice');
    await dom.flush();
    expect(sent.single.type, DomCommandType.lockTime);
    expect(sent.single.args['minutes'], 60);
    expect(dom.outbox, isEmpty);
    expect(
      dom.history.where((e) => e.text == 'Done: Add 1 h: Leaked twice'),
      hasLength(1), // once, not twice
    );

    // A session is running: locking up again is not possible.
    dom.startSession(minutes: 60, mode: 'Cage', hidden: true);
    expect(sent, hasLength(1));

    // Out of reach: the last status stays, marked offline.
    failure = const DomLinkError('Rex is out of reach.');
    await dom.refresh();
    expect(dom.connected, isFalse);
    expect(dom.linkError, 'Rex is out of reach.');
    expect(dom.sub.name, 'Rex');

    // Orders wait while the sub is out of reach...
    dom.setTimerHidden(false);
    await dom.flush();
    expect(dom.outbox.single.text, 'Show the timer');

    // Back in reach with news.
    failure = null;
    reply = _status(task: 'Kneel by the door');
    await dom.refresh();
    await dom.flush();
    expect(dom.connected, isTrue);
    // ...and go out once they are back.
    expect(dom.outbox, isEmpty);
    expect(sent.last.type, DomCommandType.hideTimer);
    expect(dom.sub.task!.task.title, 'Kneel by the door');

    // The sub took control back: the Dom is out and sees the demo again.
    failure = const DomLinkError('Your sub has unpaired you.', unpaired: true);
    await dom.refresh();
    expect(dom.isDemo, isTrue);
    expect(dom.sub.name, demoName);
    expect(dom.linkError, 'Your sub has unpaired you.');
  });

  test('forgetting a sub goes back to the demo', () async {
    final dom = DomController(
      fetchStatus: (link, deviceId) async => _status(),
      fetchCatalog: (link, deviceId) async =>
          const DomCatalog(tasks: [], discipline: []),
      pollEvery: const Duration(hours: 1),
    );
    addTearDown(dom.dispose);
    dom.usePairing(_link());
    await dom.refresh();
    dom.forget();
    expect(dom.isDemo, isTrue);
    expect(dom.link, isNull);
  });

  test("the Dom hears what changed at the sub's", () {
    final before = _status();
    final after = SubStatus(
      name: 'Rex',
      app: SubApp.puppy,
      device: 'Desk PC',
      level: 7,
      xp: 3140,
      xpForNext: 360,
      coins: 55,
      streak: 12,
      doneToday: 2,
      dailyGoal: 2,
      activity: 'idle',
      counters: const {'leaked': 3, 'cock mind': 5},
      session: LockSession(
        startedAt: DateTime(2026, 11, 17),
        plannedEnd: DateTime(2026, 11, 22),
        hiddenFromSub: true,
        events: const [],
        releaseRequested: true,
      ),
      recent: [
        HistoryEntry(
          DateTime(2026, 11, 19, 20, 10),
          HistoryKind.done,
          'Lick the plug clean',
        ),
        ...before.recent,
      ],
      at: DateTime(2026, 11, 19, 20, 11),
    );
    expect(DomController.changes(before, after), [
      'Rex did it: Lick the plug clean',
      'Rex begs you to let them out.',
      'Rex: leaked 3 today.',
    ]);
  });

  test('every new order leaves as the right command', () async {
    final sent = <DomCommand>[];
    var reply = _status();
    final dom = DomController(
      fetchStatus: (link, deviceId) async => reply,
      sendCommand: (link, deviceId, command) async {
        sent.add(command);
        return (DomCommandResult.done('ok'), reply);
      },
      fetchCatalog: (link, deviceId) async =>
          const DomCatalog(tasks: [], discipline: []),
      pollEvery: const Duration(hours: 1),
    );
    addTearDown(dom.dispose);
    dom.usePairing(_link());
    await pumpEventQueue();

    dom.setRules([
      const DomRule(id: 'r', trigger: DomRuleTrigger.skipped, minutes: 60),
    ]);
    dom.setDailyGoal(4);
    dom.setProfile('extreme');
    dom.demandPhoto('Your cage');
    dom.say('Good boy.');
    await dom.flush();
    await pumpEventQueue();
    expect(sent.map((c) => c.type), [
      DomCommandType.setRules,
      DomCommandType.setDailyGoal,
      DomCommandType.setProfile,
      DomCommandType.demandPhoto,
      DomCommandType.message,
    ]);
    expect(sent[1].args['goal'], 4);

    // Nobody begs: no answer goes out.
    dom.answerBeg(SubBeg.orgasm, approve: false);
    await dom.flush();
    await pumpEventQueue();
    expect(sent, hasLength(5));

    reply = SubStatus.fromJson({
      ..._status().toJson(),
      'begging': {'orgasm': DateTime.now().toUtc().toIso8601String()},
    });
    await dom.refresh();
    dom.answerBeg(SubBeg.orgasm, approve: false);
    await dom.flush();
    await pumpEventQueue();
    expect(sent.last.type, DomCommandType.answerBeg);
    expect(sent.last.args, {'beg': 'orgasm', 'approve': false});
  });

  test('plans, rituals, check-ins and videos leave as the right orders', () async {
    final sent = <DomCommand>[];
    final reply = _status();
    final dom = DomController(
      fetchStatus: (link, deviceId) async => reply,
      sendCommand: (link, deviceId, command) async {
        sent.add(command);
        return (DomCommandResult.done('ok'), reply);
      },
      fetchCatalog: (link, deviceId) async =>
          const DomCatalog(tasks: [], discipline: []),
      pollEvery: const Duration(hours: 1),
    );
    addTearDown(dom.dispose);
    dom.usePairing(_link());
    await pumpEventQueue();

    final bedtime = dom.rituals.first;
    final at = DateTime(2026, 11, 23, 22);
    dom.planRitual(bedtime, at, daily: true);
    dom.runRitual(bedtime);
    dom.setCheckIn(3);
    dom.watchMedia(const DomMedia(path: '/v/a.mp4', title: 'a.mp4'));
    dom.demandVideo('Edging');
    dom.sendUnder(20, ' I obey ');
    await dom.flush();
    await pumpEventQueue();
    expect(sent.map((c) => c.type), [
      DomCommandType.schedule,
      DomCommandType.ritual,
      DomCommandType.setCheckIn,
      DomCommandType.watchMedia,
      DomCommandType.demandVideo,
      DomCommandType.trance,
    ]);
    expect(sent.last.args, {'minutes': 20, 'mantra': 'I obey'});
    final plan = sent.first.args;
    expect(plan['daily'], isTrue);
    expect(DateTime.parse('${plan['run_at']}').toLocal(), at);
    final inner = DomCommand.fromJson(
      Map<String, dynamic>.from(plan['command'] as Map),
    );
    expect(inner.type, DomCommandType.ritual);
    expect((inner.args['steps'] as List).first, {
      'type': 'startSession',
      'args': {'minutes': 540, 'hidden': true, 'penalty_minutes': 60},
    });
  });

  test('a safeword in the status raises the alert until the Dom answers', () {
    final before = _status();
    final after = SubStatus.fromJson({
      ...before.toJson(),
      'at': DateTime(2026, 11, 19, 20, 10).toUtc().toIso8601String(),
      'recent': [
        HistoryEntry(
          DateTime(2026, 11, 19, 20, 8),
          HistoryKind.safety,
          'Emergency release, cage off',
        ).toJson(),
      ],
    });
    final news = DomController.changes(before, after);
    expect(news.single, contains('aftercare first'));
  });

  test('orders wait while the sub is away, go out oldest first and a refusal '
      'is never resent', () async {
    Object? failure = const DomLinkError('Cannot reach the sub.');
    final sent = <DomCommand>[];
    final refuse = <String>{};
    final dom = DomController(
      fetchStatus: (link, deviceId) async => _status(),
      sendCommand: (link, deviceId, command) async {
        if (failure != null) throw failure;
        sent.add(command);
        final result = refuse.contains(command.id)
            ? const DomCommandResult.refused('Panic: the toy stays off.')
            : DomCommandResult.done('Done: ${command.label}');
        return (result, _status());
      },
      fetchCatalog: (link, deviceId) async =>
          const DomCatalog(tasks: [], discipline: []),
      pollEvery: const Duration(hours: 1),
    );
    addTearDown(dom.dispose);
    final notices = <String>[];
    dom.notices.listen(notices.add);
    dom.usePairing(_link());
    await pumpEventQueue();

    // The sub's phone is away: both orders stay in the outbox, in order.
    dom.changeLockTime(60, 'Leaked');
    dom.changeLockTime(-30, 'Good boy');
    await dom.flush();
    expect(dom.connected, isFalse);
    expect(dom.outbox, hasLength(2));
    expect(sent, isEmpty);

    // Back on the Wi-Fi: oldest first; the refused one is dropped, not kept.
    failure = null;
    refuse.add(dom.outbox.first.command!.id);
    await dom.flush();
    expect(dom.connected, isTrue);
    expect(dom.outbox, isEmpty);
    expect(sent.map((c) => c.args['minutes']), [60, -30]);
    expect(notices.where((text) => text.startsWith('Refused:')), hasLength(1));
    await dom.flush();
    expect(sent, hasLength(2)); // nothing is sent twice

    // The sub cut the Dom off: back to the demo, nothing left to send.
    failure = const DomLinkError('Removed by the sub.', unpaired: true);
    dom.changeLockTime(15, 'Again');
    await dom.flush();
    expect(dom.isDemo, isTrue);
    expect(sent, hasLength(2));
  });

  SubStatus panicked() => SubStatus.fromJson({
    ..._status().toJson(),
    'at': DateTime(2026, 11, 19, 20, 10).toUtc().toIso8601String(),
    'recent': [
      HistoryEntry(
        DateTime(2026, 11, 19, 20, 8),
        HistoryKind.safety,
        'Safeword used',
      ).toJson(),
    ],
  });

  test('a safeword used out of reach alerts the Dom once they are back, and '
      'stays until acknowledged', () async {
    final store = _MemoryStore();
    Object? failure;
    var reply = _status();
    DomController open() => DomController(
      store: store,
      fetchStatus: (link, deviceId) async {
        if (failure != null) throw failure;
        return reply;
      },
      fetchCatalog: (link, deviceId) async =>
          const DomCatalog(tasks: [], discipline: []),
      pollEvery: const Duration(hours: 1),
    );
    final dom = open();
    dom.usePairing(_link());
    await pumpEventQueue();
    expect(dom.safety, isNull);
    failure = const DomLinkError('Out of reach.');
    await dom.refresh();
    failure = null;
    reply = panicked();
    final notices = <String>[];
    dom.notices.listen(notices.add);
    await dom.refresh();
    await pumpEventQueue();
    expect(dom.safety?.text, 'Safeword used');
    expect(notices.single, contains('aftercare first'));
    dom.dispose();

    // Not acknowledged: it is still there after a restart.
    final again = open();
    expect(again.safety?.text, 'Safeword used');
    again.acknowledgeSafety();
    await again.refresh();
    expect(again.safety, isNull);
    again.dispose();
    final third = open();
    addTearDown(third.dispose);
    await third.refresh();
    expect(third.safety, isNull);
  });

  test('quick changes to rules, goal and queue build on each other', () async {
    Object? failure = const DomLinkError('Out of reach.');
    final sent = <DomCommand>[];
    const rules = [
      DomRule(id: 'a', trigger: DomRuleTrigger.skipped, minutes: 10),
      DomRule(id: 'b', trigger: DomRuleTrigger.expired, minutes: 10),
    ];
    final reply = SubStatus.fromJson({
      ..._status().toJson(),
      'rules': [for (final r in rules) r.toJson()],
    });
    final dom = DomController(
      fetchStatus: (link, deviceId) async => reply,
      sendCommand: (link, deviceId, command) async {
        if (failure != null) throw failure;
        sent.add(command);
        return (DomCommandResult.done('Done'), reply);
      },
      fetchCatalog: (link, deviceId) async =>
          const DomCatalog(tasks: [], discipline: []),
      pollEvery: const Duration(hours: 1),
    );
    addTearDown(dom.dispose);
    dom.usePairing(_link());
    await pumpEventQueue();
    dom.removeRule('a');
    dom.removeRule('b');
    for (var i = 0; i < 3; i++) {
      dom.setDailyGoal(dom.sub.dailyGoal + 1);
    }
    expect(dom.rules, isEmpty);
    expect(dom.sub.dailyGoal, 5);
    // A status from before the changes does not undo them on screen.
    await dom.refresh();
    expect(dom.sub.dailyGoal, 5);
    expect(dom.rules, isEmpty);
    await pumpEventQueue();
    failure = null;
    await dom.flush();
    await pumpEventQueue();
    expect(sent[1].args['rules'], isEmpty);
    expect(sent.last.args['goal'], 5);
  });

  test('driving a toy keeps the rules, the queue and the week', () async {
    final before = SubStatus.fromJson({
      ..._status().toJson(),
      'rules': [
        const DomRule(
          id: 'a',
          trigger: DomRuleTrigger.skipped,
          minutes: 10,
        ).toJson(),
      ],
      'profile': 'extreme',
      'toy': const ToyState(
        connected: true,
        name: 'Hush',
        backend: 'Test',
        limit: 1,
        level: 0,
      ).toJson(),
    });
    final dom = DomController(
      fetchStatus: (link, deviceId) async => before,
      sendCommand: (link, deviceId, command) async =>
          (DomCommandResult.done('Done'), before),
      fetchCatalog: (link, deviceId) async =>
          const DomCatalog(tasks: [], discipline: []),
      pollEvery: const Duration(hours: 1),
    );
    addTearDown(dom.dispose);
    dom.usePairing(_link());
    await pumpEventQueue();
    dom.setToyLevel(.5);
    expect(dom.sub.toy!.level, .5);
    expect(dom.rules, hasLength(1));
    expect(dom.sub.profile, 'extreme');
  });

  test('a capped or refused order is reported as it really went', () async {
    final dom = DomController(
      fetchStatus: (link, deviceId) async => _status(),
      sendCommand: (link, deviceId, command) async => (
        const DomCommandResult.done('Your Dom added 12 h (capped)'),
        _status(),
      ),
      fetchCatalog: (link, deviceId) async =>
          const DomCatalog(tasks: [], discipline: []),
      pollEvery: const Duration(hours: 1),
    );
    addTearDown(dom.dispose);
    dom.usePairing(_link());
    await pumpEventQueue();
    final notices = <String>[];
    dom.notices.listen(notices.add);
    dom.changeLockTime(24 * 60, 'Leaked');
    await dom.flush();
    await pumpEventQueue();
    expect(notices.single, contains('12 h (capped)'));
  });
}
