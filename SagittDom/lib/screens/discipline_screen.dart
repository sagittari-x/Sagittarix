import 'dart:math';

import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../app/dom_theme.dart';
import '../models/models.dart';
import '../widgets/common.dart';

/// Punishments and rewards from the sub's own lists.
class DisciplineScreen extends StatefulWidget {
  const DisciplineScreen({super.key});

  @override
  State<DisciplineScreen> createState() => _DisciplineScreenState();
}

class _DisciplineScreenState extends State<DisciplineScreen> {
  bool _punishments = true;

  @override
  Widget build(BuildContext context) {
    final dom = context.dom;
    final items = [
      for (final item in dom.discipline)
        if (item.punishment == _punishments) item,
    ];
    return DomPage(
      banner: const SectionBanner(
        art: 'card_discipline',
        eyebrow: 'CRIME AND REWARD',
        title: 'Discipline',
        text:
            'Punish a slip or reward a good one, straight from the lists your '
            'sub already keeps. New ones go through Suggestions.',
      ),
      children: [
        const Columns(minWidth: 340, children: [_RulesCard(), _GoalCard()]),
        Row(
          children: [
            Expanded(
              child: PillTabs<bool>(
                value: _punishments,
                options: const {true: 'Punishments', false: 'Rewards'},
                onChanged: (value) => setState(() => _punishments = value),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonalIcon(
              onPressed: items.isEmpty
                  ? null
                  : () {
                      final item = items[Random().nextInt(items.length)];
                      dom.impose(item);
                      orderNotice(
                        context,
                        '${item.punishment ? 'punishment' : 'reward'} '
                        '"${item.title}" (picked for you).',
                      );
                    },
              icon: const Icon(Icons.casino_rounded),
              label: const Text('Pick for me'),
            ),
          ],
        ),
        Columns(
          minWidth: 300,
          children: [for (final item in items) _DisciplineCard(item: item)],
        ),
      ],
    );
  }
}

class _DisciplineCard extends StatelessWidget {
  const _DisciplineCard({required this.item});

  final Discipline item;

  @override
  Widget build(BuildContext context) => GlassSurface(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              item.punishment ? Icons.gavel_rounded : Icons.favorite_rounded,
              color: accentLight(domAccent),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                item.title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          item.description,
          style: const TextStyle(color: SagittarixColors.muted),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () {
            context.readDom.impose(item);
            orderNotice(
              context,
              '${item.punishment ? 'punishment' : 'reward'} '
              '"${item.title}".',
            );
          },
          child: Text(item.punishment ? 'Punish' : 'Reward'),
        ),
      ],
    ),
  );
}

/// Standing rules the sub's app enforces on its own.
class _RulesCard extends StatelessWidget {
  const _RulesCard();

  @override
  Widget build(BuildContext context) {
    final dom = context.dom;
    return GlassSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardTitle(
            'Standing rules',
            subtitle: 'Their app enforces these even when you are not looking.',
            trailing: IconButton(
              tooltip: 'New rule',
              onPressed: () => _newRule(context),
              icon: const Icon(Icons.add_rounded),
            ),
          ),
          if (dom.rules.isEmpty)
            const Text(
              'No rules yet. Make every slip cost them.',
              style: TextStyle(color: SagittarixColors.muted),
            ),
          for (final rule in dom.rules)
            Row(
              children: [
                Icon(Icons.rule_rounded, color: accentLight(domAccent)),
                const SizedBox(width: 10),
                Expanded(child: Text(rule.label)),
                IconButton(
                  tooltip: 'Drop this rule',
                  onPressed: () => dom.removeRule(rule.id),
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _newRule(BuildContext context) async {
    final dom = context.readDom;
    final rule = await showDialog<DomRule>(
      context: context,
      builder: (_) => _RuleDialog(
        counters: dom.sub.counters.keys.toList(),
        punishments: [
          for (final d in dom.discipline)
            if (d.punishment) d,
        ],
      ),
    );
    if (rule == null || !context.mounted) return;
    dom.addRule(rule);
    orderNotice(context, 'new rule: ${rule.label}');
  }
}

class _RuleDialog extends StatefulWidget {
  const _RuleDialog({required this.counters, required this.punishments});

  final List<String> counters;
  final List<Discipline> punishments;

  @override
  State<_RuleDialog> createState() => _RuleDialogState();
}

class _RuleDialogState extends State<_RuleDialog> {
  DomRuleTrigger _trigger = DomRuleTrigger.skipped;
  String _counter = '';
  int _minutes = 120;
  String _punishment = '';

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('New rule'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('When they…'),
            const SizedBox(height: 6),
            GlassDropdown<DomRuleTrigger>(
              value: _trigger,
              expanded: true,
              items: {for (final t in DomRuleTrigger.values) t: t.label},
              onChanged: (v) => setState(() => _trigger = v),
            ),
            if (_trigger == DomRuleTrigger.counter) ...[
              const SizedBox(height: 8),
              GlassDropdown<String>(
                value: _counter,
                expanded: true,
                items: {
                  '': 'Any counter',
                  for (final c in widget.counters) c: c,
                },
                onChanged: (v) => setState(() => _counter = v),
              ),
            ],
            const SizedBox(height: 14),
            const Text('…add to their lock'),
            const SizedBox(height: 6),
            GlassDropdown<int>(
              value: _minutes,
              expanded: true,
              items: const {
                0: 'Nothing',
                30: '30 min',
                60: '1 h',
                120: '2 h',
                240: '4 h',
                720: '12 h',
              },
              onChanged: (v) => setState(() => _minutes = v),
            ),
            const SizedBox(height: 14),
            const Text('…and punish them with'),
            const SizedBox(height: 6),
            GlassDropdown<String>(
              value: _punishment,
              expanded: true,
              items: {
                '': 'No punishment',
                for (final p in widget.punishments) p.id: p.title,
              },
              onChanged: (v) => setState(() => _punishment = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _minutes == 0 && _punishment.isEmpty
              ? null
              : () => Navigator.pop(
                  context,
                  DomRule(
                    id: '${DateTime.now().microsecondsSinceEpoch}',
                    trigger: _trigger,
                    counter: _trigger == DomRuleTrigger.counter ? _counter : '',
                    minutes: _minutes,
                    disciplineId: _punishment,
                    disciplineTitle:
                        widget.punishments
                            .where((p) => p.id == _punishment)
                            .map((p) => p.title)
                            .firstOrNull ??
                        '',
                  ),
                ),
          child: const Text('Make it a rule'),
        ),
      ],
    );
  }
}

/// How much the sub owes each day, and how hard their app plays.
class _GoalCard extends StatelessWidget {
  const _GoalCard();

  @override
  Widget build(BuildContext context) {
    final dom = context.dom;
    final sub = dom.sub;
    return GlassSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardTitle(
            'Daily quota',
            subtitle: 'Tasks they must finish every day.',
          ),
          Row(
            children: [
              IconButton.outlined(
                onPressed: sub.dailyGoal <= 1
                    ? null
                    : () => dom.setDailyGoal(sub.dailyGoal - 1),
                tooltip: 'One task less a day',
                icon: const Icon(Icons.remove_rounded),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Text(
                  '${sub.dailyGoal}',
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              IconButton.outlined(
                onPressed: sub.dailyGoal >= 20
                    ? null
                    : () => dom.setDailyGoal(sub.dailyGoal + 1),
                tooltip: 'One task more a day',
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Text(
            'Their profile',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          PillTabs<String>(
            value: sub.profile == 'extreme' ? 'extreme' : 'hard',
            options: const {'hard': 'Hard', 'extreme': 'Extreme'},
            onChanged: dom.setProfile,
          ),
          const SizedBox(height: 6),
          const Text(
            'Extreme punishes expired tasks and missed days and raises the '
            'quota to at least 3.',
            style: TextStyle(color: SagittarixColors.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
