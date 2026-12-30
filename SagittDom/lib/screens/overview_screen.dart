import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../app/dom_controller.dart';
import '../app/dom_theme.dart';
import '../models/models.dart';
import '../widgets/common.dart';

/// Everything about the sub at a glance.
class OverviewScreen extends StatelessWidget {
  const OverviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final dom = context.dom;
    final sub = dom.sub;
    final now = DateTime.now();
    return DomPage(
      banner: SectionBanner(
        art: 'hero',
        eyebrow:
            'YOUR ${sub.app.pet.toUpperCase()} · ${sub.device.toUpperCase()}',
        title: sub.name,
        text: sub.activity,
      ),
      children: [
        if (dom.safety case final alert?)
          GlassSurface(
            child: Row(
              children: [
                const Icon(
                  Icons.health_and_safety_rounded,
                  color: Colors.redAccent,
                  size: 32,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${sub.name}: ${alert.text}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${ago(alert.at, now)}. Play is over until you have '
                        'checked on them. Talk to them, aftercare first.',
                        style: const TextStyle(color: SagittarixColors.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: dom.acknowledgeSafety,
                  child: const Text("I'm on it"),
                ),
              ],
            ),
          ),
        if (sub.begging.isNotEmpty)
          GlassSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CardTitle(
                  '${sub.name} is begging',
                  subtitle: 'Your call. They wait.',
                ),
                for (final e in sub.begging.entries)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        Icon(
                          Icons.front_hand_rounded,
                          color: accentLight(domAccent),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '${e.key.what[0].toUpperCase()}${e.key.what.substring(1)} · '
                            '${ago(e.value, now)}',
                          ),
                        ),
                        TextButton(
                          onPressed: () =>
                              dom.answerBeg(e.key, approve: false),
                          child: const Text('Deny'),
                        ),
                        FilledButton(
                          onPressed: () => dom.answerBeg(e.key, approve: true),
                          child: const Text('Allow'),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        if (dom.subCard case final card?)
          GlassSurface(child: SagittarixProfileCardView(card: card)),
        Columns(
          minWidth: 200,
          children: [
            StatTile(
              icon: Icons.military_tech_rounded,
              value: 'Level ${sub.level}',
              label: '${sub.xp} / ${sub.xpForNext} XP',
            ),
            StatTile(
              icon: Icons.local_fire_department_rounded,
              value: '${sub.streak} days',
              label: 'Obedience streak',
            ),
            StatTile(
              icon: Icons.task_alt_rounded,
              value: '${sub.doneToday} / ${sub.dailyGoal}',
              label: 'Orders done today',
            ),
            StatTile(
              icon: Icons.toll_rounded,
              value: '${sub.coins}',
              label: 'Coins to spend',
            ),
          ],
        ),
        Columns(
          minWidth: 340,
          children: [
            _TaskCard(now: now),
            _SessionCard(now: now),
          ],
        ),
        Columns(minWidth: 340, children: [const _RightNowCard(), _QueueCard()]),
        if (sub.week case final week?) _WeekCard(week: week),
        const _SayCard(),
      ],
    );
  }
}

/// The last 7 days: how obedient the sub really was.
class _WeekCard extends StatelessWidget {
  const _WeekCard({required this.week});

  final SubWeek week;

  @override
  Widget build(BuildContext context) {
    final obedience = week.obedience;
    final verdict = obedience == null
        ? 'No tasks this week. Give them some.'
        : obedience >= 90
        ? 'Obedient. Reward them, or raise the bar.'
        : obedience >= 70
        ? 'Slipping. Remind them who decides.'
        : 'Disobedient. Punish them.';
    return GlassSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardTitle(
            'This week',
            subtitle: verdict,
            trailing: obedience == null
                ? null
                : AccentTag(label: '$obedience% obedient'),
          ),
          Columns(
            minWidth: 140,
            children: [
              StatTile(
                icon: Icons.check_circle_rounded,
                value: '${week.done}',
                label: 'Done',
              ),
              StatTile(
                icon: Icons.do_not_disturb_on_rounded,
                value: '${week.skipped}',
                label: 'Skipped',
              ),
              StatTile(
                icon: Icons.timer_off_rounded,
                value: '${week.expired}',
                label: 'Let expire',
              ),
              StatTile(
                icon: Icons.lock_clock_rounded,
                value: formatMinutes(week.lockedMinutes),
                label: 'Locked',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A few words from the Dom, popping up on the sub's screen.
class _SayCard extends StatefulWidget {
  const _SayCard();

  @override
  State<_SayCard> createState() => _SayCardState();
}

class _SayCardState extends State<_SayCard> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _send(String text) {
    if (text.trim().isEmpty) return;
    context.readDom.say(text);
    _text.clear();
    orderNotice(context, '"$text"');
  }

  @override
  Widget build(BuildContext context) {
    final sub = context.dom.sub;
    final presets = sub.app == SubApp.kitty
        ? const [
            'Good girl.',
            "Hands off. You don't get to touch.",
            "You're dripping for me, aren't you, slut?",
            'On your knees when I walk in.',
            'Pathetic. Try harder.',
          ]
        : const [
            'Good boy.',
            'That cage stays on. You belong to me.',
            'Leaking again, pathetic little pup?',
            'On your knees when I walk in.',
            "You don't cum until I say so.",
          ];
    return GlassSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardTitle(
            'Say it to them',
            subtitle: "Pops up on ${sub.name}'s screen, wherever they are.",
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in presets)
                ActionChip(label: Text(p), onPressed: () => _send(p)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _text,
                  maxLength: 280,
                  decoration: const InputDecoration(
                    labelText: 'Your own words',
                    counterText: '',
                  ),
                  onSubmitted: _send,
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () => _send(_text.text),
                child: const Text('Say it'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({required this.now});

  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final dom = context.dom;
    final task = dom.sub.task;
    return GlassSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardTitle(
            'Current order',
            subtitle: task == null
                ? 'Nothing assigned right now'
                : 'Started ${ago(task.startedAt, now)}',
            trailing: task?.byDom ?? false
                ? const AccentTag(label: 'Yours')
                : null,
          ),
          if (task == null)
            const Text(
              'Your sub is idle. Give them something to do.',
              style: TextStyle(color: SagittarixColors.muted),
            )
          else ...[
            Text(
              task.task.title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              task.task.description,
              style: const TextStyle(color: SagittarixColors.muted),
            ),
            const SizedBox(height: 10),
            Text(
              'Due in ${countdown(task.dueAt.difference(now))} · '
              '${task.task.xp} XP',
              style: TextStyle(
                color: accentLight(domAccent),
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => dom.go(Section.orders),
            icon: const Icon(Icons.assignment_rounded, size: 18),
            label: Text(task == null ? 'Give an order' : 'Change the order'),
          ),
        ],
      ),
    );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({required this.now});

  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final dom = context.dom;
    final sub = dom.sub;
    final session = sub.session;
    return GlassSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardTitle(
            '${sub.app.sessionName} session',
            subtitle: session == null
                ? 'Not ${sub.app.sessionState.toLowerCase()} right now'
                : '${sub.app.sessionState} for '
                      '${countdown(now.difference(session.startedAt))}',
            trailing: session?.hiddenFromSub ?? false
                ? const AccentTag(label: 'Timer hidden')
                : null,
          ),
          if (session != null) ...[
            Text(
              session.plannedEnd == null
                  ? 'Open-ended'
                  : countdown(session.plannedEnd!.difference(now)),
              style: const TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w900,
                letterSpacing: -.5,
              ),
            ),
            Text(
              session.plannedEnd == null
                  ? 'no release time: it ends when you say so'
                  : 'left until release',
              style: const TextStyle(color: SagittarixColors.muted),
            ),
            if (session.releaseRequested) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: domAccent.withValues(alpha: .14),
                  borderRadius: SagittarixShapes.smallRadius,
                  border: Border.all(color: domAccent.withValues(alpha: .5)),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.front_hand_rounded,
                      color: accentLight(domAccent),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Your sub is begging to be released early.',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => dom.go(Section.session),
            icon: const Icon(Icons.key_rounded, size: 18),
            label: const Text('Hold the keys'),
          ),
        ],
      ),
    );
  }
}

class _RightNowCard extends StatelessWidget {
  const _RightNowCard();

  @override
  Widget build(BuildContext context) {
    final dom = context.dom;
    final sub = dom.sub;
    final toy = sub.toy;
    return GlassSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardTitle('Right now'),
          _Line(Icons.visibility_rounded, sub.activity),
          _Line(
            Icons.vibration_rounded,
            toy == null || !toy.connected
                ? 'No toy connected'
                : '${toy.name} via ${toy.backend} · '
                      '${(toy.level * 100).round()}%',
          ),
          for (final entry in sub.counters.entries)
            _Line(
              Icons.water_drop_rounded,
              '${entry.key} today: ${entry.value}',
            ),
          const SizedBox(height: 8),
          if (toy?.connected ?? false)
            OutlinedButton.icon(
              onPressed: () => dom.go(Section.toy),
              icon: const Icon(Icons.tune_rounded, size: 18),
              label: const Text('Take over the toy'),
            ),
        ],
      ),
    );
  }
}

class _QueueCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final dom = context.dom;
    return GlassSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardTitle(
            'Up next',
            subtitle: dom.queue.isEmpty
                ? 'The app draws at random'
                : '${dom.queue.length} queued by you',
          ),
          for (final (i, task) in dom.queue.take(4).indexed)
            _Line(Icons.looks_one_rounded, '${i + 1}. ${task.title}'),
          if (dom.queue.isEmpty)
            const Text(
              'Queue orders so your sub gets yours, not the dice.',
              style: TextStyle(color: SagittarixColors.muted),
            ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => dom.go(Section.orders),
            child: const Text('Manage the queue'),
          ),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Icon(icon, size: 18, color: accentLight(domAccent)),
        const SizedBox(width: 10),
        Expanded(child: Text(text)),
      ],
    ),
  );
}
