import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sagittarix_core/dom_link.dart';
import 'package:sagittarix_core/lan_sync.dart';

class _FakeSub implements DomSubActions {
  final tasks = <SubTask>[
    for (final id in ['a', 'b', 'c'])
      SubTask(
        id: id,
        title: 'Task $id',
        description: '',
        category: 'Test',
        intensity: 3,
        minutes: 30,
        xp: 20,
      ),
  ];
  final items = <Discipline>[
    const Discipline(
      id: 'spank',
      title: '50 spanks',
      description: '',
      punishment: true,
    ),
  ];
  bool hasSession = true;
  int lockShift = 0;
  bool hidden = false;
  bool released = false;
  String current = '';
  final imposed = <String>[];
  final told = <String>[];
  double toy = 0;

  @override
  DomCatalog catalog() => DomCatalog(
    tasks: tasks,
    discipline: items,
    sessionModes: const ['Cage', 'Belt'],
  );

  @override
  bool get locked => hasSession;

  @override
  String? addLockTime(int minutes, String reason) {
    lockShift += minutes;
    return null;
  }

  @override
  String? setTimerHidden(bool value) {
    hidden = value;
    return null;
  }

  String startedMode = '';
  int goal = 1;
  String profile = 'hard';

  @override
  String? setDailyGoal(int value) {
    goal = value;
    return null;
  }

  @override
  String? setProfile(String value) {
    profile = value;
    return null;
  }

  @override
  String? startSession({
    required int minutes,
    required String mode,
    required bool hidden,
    required int penaltyMinutes,
  }) {
    hasSession = true;
    startedMode = mode;
    return null;
  }

  @override
  String? releaseByDom() {
    released = true;
    hasSession = false;
    return null;
  }

  @override
  String? assignTask(String taskId) {
    if (!tasks.any((t) => t.id == taskId)) return 'No such task.';
    current = taskId;
    return null;
  }

  @override
  String? imposeDiscipline(String itemId, String source) {
    imposed.add(itemId);
    return null;
  }

  @override
  String? addSuggested(Suggestion s) {
    final id = 'new-${s.id}';
    if (s.kind == SuggestionKind.task) {
      tasks.add(
        SubTask(
          id: id,
          title: s.title,
          description: s.description,
          category: 'From your Dom',
          intensity: s.intensity,
          minutes: s.minutes,
          xp: 30,
        ),
      );
    } else {
      items.add(
        Discipline(
          id: id,
          title: s.title,
          description: s.description,
          punishment: s.kind == SuggestionKind.punishment,
        ),
      );
    }
    return id;
  }

  @override
  double get toyLimit => .6;

  @override
  String? toyLevel(double level) {
    toy = level;
    return null;
  }

  @override
  void toyStop() => toy = 0;

  @override
  void tellSub(String message) => told.add(message);
}

DomCommand _cmd(String id, DomCommandType type, [Map<String, Object?>? a]) =>
    DomCommand(id: id, type: type, at: DateTime.now(), args: a ?? const {});

void main() {
  test('time orders respect the daily cap and run once', () {
    final sub = _FakeSub();
    final inbox = DomInbox()..actions = sub;
    final add = _cmd('1', DomCommandType.lockTime, {
      'minutes': 600,
      'reason': 'Leaked',
    });
    expect(inbox.run(add).ok, isTrue);
    expect(inbox.run(add).ok, isTrue); // resent: answered, not run again
    expect(sub.lockShift, 600);

    final more = inbox.run(
      _cmd('2', DomCommandType.lockTime, {'minutes': 600}),
    );
    expect(more.ok, isTrue);
    expect(more.message, contains('capped'));
    expect(sub.lockShift, 720);

    final none = inbox.run(_cmd('3', DomCommandType.lockTime, {'minutes': 5}));
    expect(none.ok, isFalse);
    // Taking time off is never capped by the daily limit.
    expect(
      inbox.run(_cmd('4', DomCommandType.lockTime, {'minutes': -120})).ok,
      isTrue,
    );
    expect(sub.lockShift, 600);
    expect(sub.told.first, 'Your Dom added 10 h: Leaked');
    expect(inbox.log.first.text, startsWith('Your Dom took off 2 h'));
  });

  test('release only answers a request, and no means no', () {
    final sub = _FakeSub();
    final inbox = DomInbox()..actions = sub;
    expect(
      inbox.run(_cmd('1', DomCommandType.answerRelease, {'approve': true})).ok,
      isFalse,
    );
    inbox.requestRelease();
    inbox.run(_cmd('2', DomCommandType.answerRelease, {'approve': false}));
    expect(sub.released, isFalse);
    expect(inbox.releaseRequested, isFalse);
    inbox.requestRelease();
    inbox.run(_cmd('3', DomCommandType.answerRelease, {'approve': true}));
    expect(sub.released, isTrue);

    // Out: the Dom can lock them right back up, in one of their modes.
    final lockUp = inbox.run(
      _cmd('4', DomCommandType.startSession, {
        'minutes': 60 * 24 * 30,
        'mode': 'Spikes',
        'hidden': true,
      }),
    );
    expect(lockUp.ok, isTrue);
    expect(sub.startedMode, 'Cage');
    expect(
      inbox.run(_cmd('5', DomCommandType.startSession, {'minutes': 60})).ok,
      isFalse,
    );
  });

  test('queue, tasks, discipline and the toy cap', () {
    final sub = _FakeSub();
    final inbox = DomInbox()..actions = sub;
    inbox.run(
      _cmd('1', DomCommandType.setQueue, {
        'task_ids': ['c', 'gone', 'a'],
      }),
    );
    expect(inbox.queue, ['c', 'a']);
    expect(inbox.queuedTasks(sub.catalog()).map((t) => t.id), ['c', 'a']);
    expect(inbox.takeQueued((id) => id != 'c'), 'a');
    expect(inbox.queue, isEmpty);

    expect(
      inbox.run(_cmd('2', DomCommandType.assignTask, {'task_id': 'b'})).message,
      'Your Dom orders: Task b',
    );
    expect(sub.current, 'b');
    inbox.run(_cmd('3', DomCommandType.discipline, {'item_id': 'spank'}));
    expect(sub.imposed, ['spank']);

    inbox.run(_cmd('4', DomCommandType.toyLevel, {'level': 1}));
    expect(sub.toy, .6); // never above the sub's own limit
    inbox.run(_cmd('5', DomCommandType.toyStop));
    expect(sub.toy, 0);
  });

  test('suggestions wait for the sub and then do what the Dom chose', () {
    final sub = _FakeSub();
    final inbox = DomInbox()..actions = sub;
    Suggestion s(String id, SuggestionKind kind, OnApproval then) =>
        Suggestion(
          id: id,
          kind: kind,
          title: 'Wear the plug to work',
          description: 'All day.',
          onApproval: then,
          sentAt: DateTime.now(),
        );
    inbox.run(
      _cmd('1', DomCommandType.suggest, {
        'suggestion': s('s1', SuggestionKind.task, OnApproval.activate)
            .toJson(),
      }),
    );
    inbox.run(
      _cmd('2', DomCommandType.suggest, {
        'suggestion': s('s2', SuggestionKind.task, OnApproval.queue).toJson(),
      }),
    );
    inbox.run(
      _cmd('3', DomCommandType.suggest, {
        'suggestion': s(
          's3',
          SuggestionKind.punishment,
          OnApproval.activate,
        ).toJson(),
      }),
    );
    expect(sub.tasks, hasLength(3)); // nothing happens before the answer

    inbox.answerSuggestion('s1', approve: true);
    expect(sub.current, 'new-s1');
    inbox.answerSuggestion('s2', approve: true);
    expect(inbox.queue, ['new-s2']);
    inbox.answerSuggestion('s3', approve: false);
    expect(sub.imposed, isEmpty);
    expect(
      inbox.suggestions.firstWhere((x) => x.id == 's3').state,
      SuggestionState.refused,
    );
  });

  test('orders travel over the network, sealed', () async {
    HttpOverrides.global = null;
    final port = 48010 + DateTime.now().millisecond % 20 * 2;
    final sub = _FakeSub();
    final inbox = DomInbox()..actions = sub;
    final hub =
        SyncService(
            rules: const SyncRules(),
            prefsKey: 'sync',
            port: port,
            discoveryPort: port + 1,
            discoveryTag: 'SAGITTTEST',
            appId: 'sagitt-test',
            canHost: false,
            readState: () => const {},
          )
          ..deviceId = 'sub'
          ..deviceName = 'Rex'
          ..domInbox = inbox
          ..readProof = ((id) async => id == 'pic' ? [1, 2, 3] : null)
          ..readSubStatus = () => SubStatus(
            name: 'Rex',
            app: SubApp.puppy,
            device: 'PC',
            level: 1,
            xp: 0,
            xpForNext: 500,
            coins: 0,
            streak: 0,
            doneToday: 0,
            dailyGoal: 1,
            activity: 'idle',
            counters: const {},
            queue: inbox.queuedTasks(sub.catalog()),
          ).toJson();
    addTearDown(hub.stopHub);
    final code = await hub.startDomPairing();
    final link = await DomLink.pair(
      app: SubApp.puppy,
      address: '127.0.0.1:$port',
      code: code,
      deviceId: 'dom',
      deviceName: 'Sir',
    );
    final catalog = await DomLink.catalog(link, 'dom');
    expect(catalog.tasks.map((t) => t.id), ['a', 'b', 'c']);
    final (result, status) = await DomLink.command(
      link,
      'dom',
      _cmd('q', DomCommandType.setQueue, {
        'task_ids': ['b', 'a'],
      }),
    );
    expect(result.ok, isTrue);
    expect(status.queue.map((t) => t.id), ['b', 'a']);
    // Given an hour ago, before the safeword that just happened.
    inbox.safetyAlert('Safeword used', callOff: true);
    final (late, _) = await DomLink.command(
      link,
      'dom',
      DomCommand(
        id: 'late',
        type: DomCommandType.assignTask,
        at: DateTime.now().subtract(const Duration(hours: 1)),
        args: const {'task_id': 'a'},
      ),
    );
    expect(late.ok, isFalse);
    expect(sub.current, '');
    expect(await DomLink.proof(link, 'dom', 'pic'), [1, 2, 3]);
    expect(await DomLink.proof(link, 'dom', 'gone'), isNull);
    hub.removePaired(hub.pairedDoms.single);
    expect(inbox.queue, isEmpty);
  });

  test('standing rules bite on their own', () {
    final sub = _FakeSub();
    final inbox = DomInbox()..actions = sub;
    inbox.run(
      _cmd('r', DomCommandType.setRules, {
        'rules': [
          const DomRule(
            id: '1',
            trigger: DomRuleTrigger.skipped,
            minutes: 120,
          ).toJson(),
          const DomRule(
            id: '2',
            trigger: DomRuleTrigger.counter,
            counter: 'leaked',
            disciplineId: 'spank',
            disciplineTitle: '50 spanks',
          ).toJson(),
          const DomRule(
            id: '3',
            trigger: DomRuleTrigger.missedGoal,
            minutes: 60,
          ).toJson(),
        ],
      }),
    );
    expect(inbox.rules, hasLength(3));
    inbox.run(_cmd('g', DomCommandType.setDailyGoal, {'goal': 3}));
    inbox.run(_cmd('p', DomCommandType.setProfile, {'profile': 'extreme'}));
    expect(sub.goal, 3);
    expect(sub.profile, 'extreme');

    SubStatus status({
      int leaked = 0,
      int done = 0,
      List<HistoryEntry> recent = const [],
    }) => SubStatus(
      name: 'Rex',
      app: SubApp.puppy,
      device: 'PC',
      level: 1,
      xp: 0,
      xpForNext: 500,
      coins: 0,
      streak: 0,
      doneToday: done,
      dailyGoal: 3,
      activity: '',
      counters: {'leaked': leaked},
      recent: recent,
    );
    final old = HistoryEntry(DateTime(2026, 11, 18), HistoryKind.skipped, 'Old');
    inbox.watch(status(recent: [old], done: 2)); // first look: notes only
    expect(sub.lockShift, 0);

    final skip = HistoryEntry(DateTime(2026, 11, 19), HistoryKind.skipped, 'Gag');
    inbox.watch(status(recent: [skip, old], done: 2, leaked: 1));
    expect(sub.lockShift, 120);
    expect(sub.imposed, ['spank']);
    inbox.watch(status(recent: [skip, old], done: 2, leaked: 1));
    expect(sub.lockShift, 120); // nothing new, nothing more

    // A new day with 2 of 3 done yesterday: the goal rule bites.
    inbox.watch(status(recent: [skip, old], leaked: 1));
    expect(sub.lockShift, 180);
    expect(inbox.log.first.text, startsWith('Rule broken'));
  });

  test('a demanded photo is owed until taken, then the Dom can see it', () {
    final sub = _FakeSub();
    final inbox = DomInbox()..actions = sub;
    inbox.run(_cmd('d1', DomCommandType.demandPhoto, {'what': 'Your cage'}));
    expect(inbox.owedPhotos.single.what, 'Your cage');
    expect(sub.told.last, contains('Your cage'));
    inbox.photoTaken('d1', '/proofs/dom_1.jpg');
    expect(inbox.owedPhotos, isEmpty);
    final entry = inbox.log.first;
    expect(entry.kind, HistoryKind.done);
    expect(entry.proofId, DomInbox.photoProofId('d1'));
    expect(inbox.photoPath(entry.proofId), '/proofs/dom_1.jpg');
    expect(inbox.photoPath('2026-11-20T10:00:00.000'), isNull);
  });

  test('begging to cum waits for the Dom, who can say no', () {
    final sub = _FakeSub();
    final inbox = DomInbox()..actions = sub;
    expect(
      inbox.run(_cmd('a0', DomCommandType.answerBeg, {
        'beg': 'orgasm',
        'approve': true,
      })).ok,
      isFalse,
    );
    inbox.beg(SubBeg.orgasm);
    inbox.beg(SubBeg.touch);
    expect(inbox.begging.keys, containsAll(SubBeg.values));
    final no = inbox.run(
      _cmd('a1', DomCommandType.answerBeg, {'beg': 'orgasm', 'approve': false}),
    );
    expect(no.message, contains('Denied'));
    expect(inbox.begging.containsKey(SubBeg.orgasm), isFalse);
    expect(inbox.begging.containsKey(SubBeg.touch), isTrue);
    final yes = inbox.run(
      _cmd('a2', DomCommandType.answerBeg, {'beg': 'touch', 'approve': true}),
    );
    expect(yes.message, contains('No cumming'));
    expect(inbox.begging, isEmpty);
  });

  SubStatus blank() => const SubStatus(
    name: 'Rex',
    app: SubApp.puppy,
    device: 'PC',
    level: 1,
    xp: 0,
    xpForNext: 500,
    coins: 0,
    streak: 0,
    doneToday: 0,
    dailyGoal: 1,
    activity: '',
    counters: {},
  );

  test('planned orders run on time, daily ones come back, late ones do not', () {
    var now = DateTime(2026, 11, 23, 20);
    final sub = _FakeSub()..hasSession = false;
    final inbox = DomInbox(clock: () => now)..actions = sub;
    Map<String, Object?> plan(DomCommandType type, Map<String, Object?> args,
            DateTime at, {bool daily = false}) =>
        {
          'command': _cmd('x', type, args).toJson(),
          'run_at': at.toUtc().toIso8601String(),
          'daily': daily,
        };

    final lockUp = inbox.run(
      _cmd('s1', DomCommandType.schedule, plan(DomCommandType.startSession, {
        'minutes': 480,
        'mode': 'Cage',
      }, DateTime(2026, 11, 23, 22), daily: true)),
    );
    expect(lockUp.ok, isTrue);
    expect(lockUp.message, contains('Every day 22:00'));
    expect(inbox.needsWatch, isTrue);
    // Answers and live toy levels cannot be planned; the past is gone.
    expect(
      inbox.run(_cmd('s2', DomCommandType.schedule,
          plan(DomCommandType.toyLevel, {'level': 1}, now.add(const Duration(hours: 1))))).ok,
      isFalse,
    );
    expect(
      inbox.run(_cmd('s3', DomCommandType.schedule,
          plan(DomCommandType.message, {'text': 'Hi'}, DateTime(2026, 11, 23, 19)))).ok,
      isFalse,
    );

    inbox.watch(blank());
    expect(sub.startedMode, ''); // not yet
    now = DateTime(2026, 11, 23, 22, 0, 30);
    inbox.watch(blank());
    expect(sub.startedMode, 'Cage');
    expect(inbox.scheduled.single.runAt, DateTime(2026, 11, 24, 22));

    // Next day the app was off until after midnight: missed, not run late.
    sub
      ..hasSession = false
      ..startedMode = '';
    now = DateTime(2026, 11, 25, 0, 30);
    inbox.watch(blank());
    expect(sub.startedMode, '');
    expect(inbox.log.first.text, startsWith('Missed while the app was off'));
    expect(inbox.scheduled.single.runAt, DateTime(2026, 11, 25, 22));

    final id = inbox.scheduled.single.id;
    expect(
      inbox.run(_cmd('c1', DomCommandType.cancelScheduled, {'id': id})).ok,
      isTrue,
    );
    expect(inbox.scheduled, isEmpty);
  });

  test('a ritual runs its steps and skips what cannot be done', () {
    final sub = _FakeSub();
    final inbox = DomInbox()..actions = sub;
    final result = inbox.run(
      _cmd('r1', DomCommandType.ritual, {
        'name': 'Bedtime',
        'steps': [
          {'type': 'lockTime', 'args': {'minutes': 60}},
          {'type': 'discipline', 'args': {'item_id': 'spank'}},
          {'type': 'answerBeg', 'args': {'beg': 'orgasm', 'approve': true}},
          {'type': 'noSuchOrder', 'args': {}},
          {'type': 'demandPhoto', 'args': {'what': 'Your cage'}},
        ],
      }),
    );
    expect(result.ok, isTrue);
    expect(result.message, startsWith('Ritual "Bedtime"'));
    expect(result.message, contains('skipped'));
    expect(sub.lockShift, 60);
    expect(sub.imposed, ['spank']);
    expect(inbox.owedPhotos.single.id, 'r1#4');
    expect(sub.told, hasLength(1)); // one message for the whole ritual
    expect(
      inbox.run(_cmd('r2', DomCommandType.ritual, {'steps': []})).ok,
      isFalse,
    );
  });

  test('check-ins count during a session only, a missed one alerts once', () {
    var now = DateTime(2026, 11, 23, 10);
    final sub = _FakeSub()..hasSession = false;
    final inbox = DomInbox(clock: () => now)..actions = sub;
    inbox.run(_cmd('c', DomCommandType.setCheckIn, {'hours': 2}));
    now = DateTime(2026, 11, 23, 15);
    inbox.watch(blank()); // not locked: the clock waits for a session
    expect(inbox.log.where((e) => e.kind == HistoryKind.safety), isEmpty);

    sub.hasSession = true;
    now = DateTime(2026, 11, 23, 16);
    inbox.watch(blank());
    now = DateTime(2026, 11, 23, 18, 1);
    inbox.watch(blank());
    inbox.watch(blank());
    final missed = inbox.log.where((e) => e.kind == HistoryKind.safety);
    expect(missed, hasLength(1));
    expect(sub.told.last, 'Check in with your Dom. Now.');

    inbox.checkIn();
    expect(inbox.checkInDue, DateTime(2026, 11, 23, 20, 1));
  });

  test('safeword alerts the Dom and calls off their plans', () {
    final now = DateTime(2026, 11, 23, 20);
    final sub = _FakeSub();
    final inbox = DomInbox(clock: () => now)..actions = sub;
    inbox.run(
      _cmd('s', DomCommandType.schedule, {
        'command': _cmd('m', DomCommandType.message, {'text': 'Kneel'}).toJson(),
        'run_at': DateTime(2026, 11, 23, 21).toUtc().toIso8601String(),
      }),
    );
    inbox.safetyAlert('Hit panic');
    expect(inbox.scheduled, hasLength(1)); // panic alone keeps the plans
    inbox.safetyAlert('Safeword used', callOff: true);
    expect(inbox.scheduled, isEmpty);
    expect(
      inbox.log.firstWhere((e) => e.kind == HistoryKind.safety).text,
      'Safeword used',
    );
  });

  test('watching a video and filming one for the Dom', () {
    final sub = _FakeSub();
    final inbox = DomInbox()..actions = sub;
    inbox.run(_cmd('w', DomCommandType.watchMedia, {
      'path': '/videos/a.mp4',
      'title': 'a.mp4',
    }));
    expect(inbox.owedWatches.single.path, '/videos/a.mp4');
    inbox.watched('w');
    expect(inbox.owedWatches, isEmpty);
    expect(inbox.log.first.text, 'Watched for your Dom: a.mp4');

    inbox.run(_cmd('v', DomCommandType.demandVideo, {'what': 'Edging'}));
    expect(inbox.owedPhotos.single.video, isTrue);
    inbox.photoTaken('v', '/proofs/dom_2.mp4');
    expect(inbox.log.first.text, 'Video for your Dom: Edging');
    expect(inbox.photos.first.video, isTrue);

    expect(isProofVideo([0, 0, 0, 24, 0x66, 0x74, 0x79, 0x70, 0, 0, 0, 0]),
        isTrue);
    expect(isProofVideo([0xFF, 0xD8, 0xFF, 0xE0, 0, 0, 0, 0, 0, 0, 0, 0]),
        isFalse);
  });

  test('a trance the Dom orders stays owed until it is sat through', () {
    final inbox = DomInbox()..actions = _FakeSub();
    inbox.run(_cmd('t', DomCommandType.trance, {
      'minutes': 500,
      'mantra': 'I obey',
    }));
    final order = inbox.owedTrances.single;
    expect(order.minutes, 60); // capped
    expect(order.mantra, 'I obey');

    inbox.tranceDone('t', 'Trance stopped after 2 min', completed: false);
    expect(inbox.owedTrances, hasLength(1));
    expect(inbox.log.first.kind, HistoryKind.skipped);

    inbox.tranceDone('t', 'Trance 1 h · mantra 95%', completed: true);
    expect(inbox.owedTrances, isEmpty);
    expect(inbox.log.first.text, 'Trance 1 h · mantra 95%');
    expect(DomCommandType.trance.canBePlanned, isTrue);
  });

  test('an order given before the safeword does not run after it', () {
    var now = DateTime(2026, 11, 23, 20);
    final sub = _FakeSub()..hasSession = false;
    final inbox = DomInbox(clock: () => now)..actions = sub;
    inbox.safetyAlert('Safeword used', callOff: true);
    now = now.add(const Duration(minutes: 5));
    final lock = _cmd('l', DomCommandType.startSession, {
      'minutes': 540,
      'mode': 'Cage',
    });
    // Given six minutes ago, stuck in the Dom's outbox until now.
    final late = inbox.run(lock, waited: const Duration(minutes: 6));
    expect(late.ok, isFalse);
    expect(sub.hasSession, isFalse);
    expect(sub.told, isEmpty);
    // Stopping, comforting and letting out are never refused for that.
    expect(
      inbox
          .run(
            _cmd('m', DomCommandType.message, {'text': 'Are you all right?'}),
            waited: const Duration(minutes: 6),
          )
          .ok,
      isTrue,
    );
    expect(
      inbox
          .run(
            _cmd('t', DomCommandType.toyStop),
            waited: const Duration(minutes: 6),
          )
          .ok,
      isTrue,
    );
    // An order given after the safeword runs.
    final fresh = _cmd('n', DomCommandType.startSession, {
      'minutes': 60,
      'mode': 'Cage',
    });
    expect(inbox.run(fresh, waited: const Duration(minutes: 1)).ok, isTrue);
    expect(sub.hasSession, isTrue);
  });

  test('a safeword stays in what the Dom sees, however much happens', () {
    var now = DateTime(2026, 11, 23, 20);
    final inbox = DomInbox(clock: () => now)..actions = _FakeSub();
    inbox.safetyAlert('Safeword used');
    for (var i = 0; i < 30; i++) {
      now = now.add(const Duration(seconds: 1));
      inbox.run(_cmd('m$i', DomCommandType.message, {'text': 'Hey $i'}));
    }
    final recent = inbox.mergedRecent(const []);
    expect(recent, hasLength(15));
    expect(recent.last.text, 'Safeword used');
  });

  test('taking control back leaves nothing of the Dom behind', () {
    final inbox = DomInbox()..actions = _FakeSub();
    inbox.run(
      _cmd('q', DomCommandType.setQueue, {
        'task_ids': ['a', 'b'],
      }),
    );
    inbox.run(
      _cmd('r', DomCommandType.setRules, {
        'rules': [
          const DomRule(
            id: 'r',
            trigger: DomRuleTrigger.skipped,
            minutes: 60,
          ).toJson(),
        ],
      }),
    );
    inbox.run(_cmd('c', DomCommandType.setCheckIn, {'hours': 2}));
    inbox.run(_cmd('p', DomCommandType.demandPhoto, {'what': 'You'}));
    expect(inbox.needsWatch, isTrue);
    inbox.domGone();
    expect(inbox.queue, isEmpty);
    expect(inbox.rules, isEmpty);
    expect(inbox.needsWatch, isFalse);
    expect(inbox.owedPhotos, isEmpty);
    expect(inbox.log, isNotEmpty);
  });
}
