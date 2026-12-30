import '../models/models.dart';

/// A demo sub for the skeleton: a puppy, locked, mid-task, toy connected.
class DemoSub {
  const DemoSub({
    required this.status,
    required this.library,
    required this.discipline,
    required this.queue,
    required this.suggestions,
    required this.history,
    required this.outbox,
  });

  final SubStatus status;
  final List<SubTask> library;
  final List<Discipline> discipline;
  final List<SubTask> queue;
  final List<Suggestion> suggestions;
  final List<HistoryEntry> history;
  final List<PendingCommand> outbox;

  static DemoSub build(DateTime now) {
    const library = [
      SubTask(
        id: 't1',
        title: 'Kneel and wait, slut',
        description:
            'Naked on your knees by the door, hands behind your back, '
            'until your Dom says otherwise.',
        category: 'Obedience',
        intensity: 2,
        minutes: 20,
        xp: 30,
      ),
      SubTask(
        id: 't2',
        title: 'Plug in for the evening',
        description: 'Your plug goes in now and stays in until bedtime.',
        category: 'Anal',
        intensity: 3,
        minutes: 180,
        xp: 60,
      ),
      SubTask(
        id: 't3',
        title: 'Edge five times, no cumming',
        description:
            'Five edges, a full stop after each. Report how desperate '
            'you are.',
        category: 'Denial',
        intensity: 3,
        minutes: 30,
        xp: 45,
      ),
      SubTask(
        id: 't4',
        title: 'Write lines',
        description:
            '"I belong to my Dom" fifty times by hand. Photo as proof.',
        category: 'Humiliation',
        intensity: 2,
        minutes: 40,
        xp: 35,
      ),
      SubTask(
        id: 't5',
        title: 'Suck your dildo on camera',
        description: 'Ten sloppy minutes, phone propped up, sent to your Dom.',
        category: 'Oral',
        intensity: 4,
        minutes: 15,
        xp: 55,
      ),
      SubTask(
        id: 't6',
        title: 'Collar and panties all day',
        description: 'Under your clothes, wherever you go.',
        category: 'Public',
        intensity: 4,
        minutes: 480,
        xp: 80,
      ),
    ];
    const discipline = [
      Discipline(
        id: 'p1',
        title: 'Spanking ×50',
        description: 'Fifty swats, counted and thanked.',
        punishment: true,
      ),
      Discipline(
        id: 'p2',
        title: 'Corner time, naked',
        description: 'Fifteen minutes facing the corner, hands behind head.',
        punishment: true,
        minutes: 15,
      ),
      Discipline(
        id: 'p3',
        title: 'Clamps for ten minutes',
        description: 'Nipple clamps on, off slowly when time is up.',
        punishment: true,
        minutes: 10,
      ),
      Discipline(
        id: 'r1',
        title: 'Permission to cum',
        description: 'Once, tonight, however you like.',
        punishment: false,
      ),
      Discipline(
        id: 'r2',
        title: 'Two hours off the clock',
        description: 'Taken off the lock time as a treat.',
        punishment: false,
      ),
      Discipline(
        id: 'r3',
        title: 'Lingerie evening',
        description: 'Your prettiest set, all evening, for your Dom.',
        punishment: false,
      ),
    ];
    return DemoSub(
      status: SubStatus(
        name: 'Pup Rex',
        app: SubApp.puppy,
        device: 'Pixel 8 · on Wi-Fi',
        level: 7,
        xp: 2340,
        xpForNext: 3000,
        coins: 185,
        streak: 12,
        doneToday: 2,
        dailyGoal: 4,
        activity: 'Doing the task you set',
        counters: const {'Leaked': 1, 'Cock mind': 3},
        week: const SubWeek(
          done: 17,
          skipped: 3,
          expired: 1,
          lockedMinutes: 52 * 60,
          trainings: 5,
        ),
        task: ActiveTask(library[0], now.subtract(const Duration(minutes: 7))),
        session: LockSession(
          startedAt: now.subtract(const Duration(days: 3, hours: 4)),
          plannedEnd: now.add(const Duration(days: 2, hours: 6)),
          hiddenFromSub: true,
          releaseRequested: true,
          events: [
            LockEvent(
              now.subtract(const Duration(hours: 20)),
              120,
              'Skipped a task',
            ),
            LockEvent(
              now.subtract(const Duration(days: 2)),
              -60,
              'Good puppy',
              byDom: true,
            ),
          ],
        ),
        toy: const ToyState(
          connected: true,
          name: 'Lush 3',
          backend: 'Lovense Remote',
          limit: .8,
        ),
      ),
      library: library,
      discipline: discipline,
      queue: [library[2], library[3]],
      suggestions: [
        Suggestion(
          id: 's1',
          kind: SuggestionKind.task,
          title: 'Bark when you come home',
          description: 'Every time you walk in, on all fours, three barks.',
          onApproval: OnApproval.libraryOnly,
          sentAt: now.subtract(const Duration(hours: 3)),
        ),
        Suggestion(
          id: 's2',
          kind: SuggestionKind.punishment,
          title: 'No chair tomorrow',
          description: 'Floor only for the whole day.',
          onApproval: OnApproval.activate,
          sentAt: now.subtract(const Duration(days: 1)),
          state: SuggestionState.approved,
        ),
      ],
      history: [
        HistoryEntry(
          now.subtract(const Duration(minutes: 7)),
          HistoryKind.dom,
          'Task started: Kneel and wait, slut',
        ),
        HistoryEntry(
          now.subtract(const Duration(hours: 2)),
          HistoryKind.done,
          'Done: Shave everything smooth',
        ),
        HistoryEntry(
          now.subtract(const Duration(hours: 5)),
          HistoryKind.done,
          'Done: Ride your dildo for ten minutes',
        ),
        HistoryEntry(
          now.subtract(const Duration(hours: 20)),
          HistoryKind.skipped,
          'Skipped: Cold shower · +2 h on the lock',
        ),
        HistoryEntry(
          now.subtract(const Duration(days: 1, hours: 2)),
          HistoryKind.punishment,
          'Punishment: Spanking ×20',
        ),
        HistoryEntry(
          now.subtract(const Duration(days: 2)),
          HistoryKind.reward,
          'Reward: An hour off the clock',
        ),
      ],
      outbox: [
        PendingCommand(
          now.subtract(const Duration(minutes: 40)),
          'Add 1 h to the lock: Begged too much',
        ),
      ],
    );
  }
}
