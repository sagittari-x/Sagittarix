import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../app/dom_controller.dart';
import '../app/dom_theme.dart';
import '../models/models.dart';
import '../widgets/common.dart';

/// Planned orders, check-ins and the Dom's rituals: control that keeps
/// running when the Dom is not there.
class RitualsScreen extends StatelessWidget {
  const RitualsScreen({super.key});

  @override
  Widget build(BuildContext context) => const DomPage(
    banner: SectionBanner(
      art: 'card_session',
      eyebrow: 'WHILE YOU ARE AWAY',
      title: 'Rituals & plans',
      text:
          'Plan orders for later and bundle them into rituals. Their app '
          'keeps the plan and runs it on time, even when you are not there.',
    ),
    children: [_PlannedCard(), _CheckInCard(), _RitualsCard()],
  );
}

/// When to run a plan: a date, a time and whether it repeats daily.
Future<(DateTime, bool)?> pickPlanTime(BuildContext context) async {
  final now = DateTime.now();
  final day = await showDatePicker(
    context: context,
    initialDate: now,
    firstDate: DateTime(now.year, now.month, now.day),
    lastDate: now.add(const Duration(days: 30)),
    helpText: 'Which day',
  );
  if (day == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 1))),
    helpText: 'At what time',
  );
  if (time == null || !context.mounted) return null;
  final at = DateTime(day.year, day.month, day.day, time.hour, time.minute);
  var daily = false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) => AlertDialog(
        title: Text('Plan for ${domWhen(at)}'),
        content: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: daily,
          onChanged: (value) => setState(() => daily = value),
          title: const Text('Every day at this time'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Plan it'),
          ),
        ],
      ),
    ),
  );
  if (ok != true) return null;
  if (!daily && !at.isAfter(DateTime.now())) {
    if (context.mounted) demoNotice(context, 'That time is gone.');
    return null;
  }
  return (at, daily);
}

class _PlannedCard extends StatelessWidget {
  const _PlannedCard();

  @override
  Widget build(BuildContext context) {
    final dom = context.dom;
    final plans = dom.scheduled;
    return GlassSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardTitle(
            'Planned',
            subtitle:
                '${dom.sub.name} sees what is coming. A safeword calls it all '
                'off.',
          ),
          if (plans.isEmpty)
            const Text(
              'Nothing planned. Plan a ritual below.',
              style: TextStyle(color: SagittarixColors.muted),
            ),
          for (final order in plans)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                order.daily
                    ? Icons.event_repeat_rounded
                    : Icons.schedule_rounded,
                color: accentLight(domAccent),
              ),
              title: Text(order.command.label),
              subtitle: Text(
                order.daily
                    ? 'Every day ${domClock(order.runAt)} · next '
                          '${domWhen(order.runAt)}'
                    : domWhen(order.runAt),
                style: const TextStyle(color: SagittarixColors.muted),
              ),
              trailing: IconButton(
                tooltip: 'Call it off',
                onPressed: () {
                  dom.cancelScheduled(order);
                  orderNotice(context, 'called off');
                },
                icon: const Icon(Icons.close_rounded),
              ),
            ),
        ],
      ),
    );
  }
}

class _CheckInCard extends StatelessWidget {
  const _CheckInCard();

  static const _choices = [0, 1, 2, 3, 4, 6, 8, 12];

  @override
  Widget build(BuildContext context) {
    final dom = context.dom;
    final sub = dom.sub;
    final hours = dom.checkInHours;
    final due = sub.checkInDue;
    final now = DateTime.now();
    return GlassSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardTitle(
            'Check-ins',
            subtitle:
                'In a long session ${sub.name} has to check in this often. '
                'A missed one alerts you; it never punishes them.',
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final h in _choices)
                ChoiceChip(
                  label: Text(h == 0 ? 'Off' : 'Every $h h'),
                  selected: hours == h,
                  onSelected: (_) {
                    dom.setCheckIn(h);
                    orderNotice(
                      context,
                      h == 0 ? 'check-ins off' : 'check in every $h h',
                    );
                  },
                ),
            ],
          ),
          if (hours > 0) ...[
            const SizedBox(height: 10),
            Text(
              due == null
                  ? 'Counts once they are ${sub.app.sessionState.toLowerCase()}.'
                  : due.isBefore(now)
                  ? 'Overdue since ${ago(due, now)}. Check on them.'
                  : 'Last check-in ${ago(sub.lastCheckIn ?? now, now)}, next by '
                        '${domClock(due)}.',
              style: const TextStyle(color: SagittarixColors.muted),
            ),
          ],
        ],
      ),
    );
  }
}

Future<void> _deleteRitual(BuildContext context, DomRitual ritual) async {
  final dom = context.readDom;
  final sure = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('Delete "${ritual.name}"?'),
      content: const Text('Its steps are gone for good.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Keep it'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Delete it'),
        ),
      ],
    ),
  );
  if (sure == true) dom.deleteRitual(ritual);
}

class _RitualsCard extends StatelessWidget {
  const _RitualsCard();

  @override
  Widget build(BuildContext context) {
    final dom = context.dom;
    return GlassSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardTitle(
            'Rituals',
            subtitle:
                'Several orders under one name. Each step runs on its own.',
            trailing: FilledButton.icon(
              onPressed: () => _editRitual(context, null),
              icon: const Icon(Icons.add_rounded),
              label: const Text('New'),
            ),
          ),
          if (dom.rituals.isEmpty)
            const Text(
              'No rituals yet.',
              style: TextStyle(color: SagittarixColors.muted),
            ),
          for (final ritual in dom.rituals)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: SagittarixColors.glass,
                  borderRadius: SagittarixShapes.smallRadius,
                  border: Border.all(color: SagittarixColors.glassBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            ritual.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Edit',
                          onPressed: () => _editRitual(context, ritual),
                          icon: const Icon(Icons.edit_rounded, size: 20),
                        ),
                        IconButton(
                          tooltip: 'Delete',
                          onPressed: () => _deleteRitual(context, ritual),
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                    for (final step in ritual.steps)
                      Text(
                        '· ${step.label}',
                        style: const TextStyle(color: SagittarixColors.muted),
                      ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton(
                          onPressed: ritual.steps.isEmpty
                              ? null
                              : () {
                                  dom.runRitual(ritual);
                                  orderNotice(context, ritual.name);
                                },
                          child: const Text('Run now'),
                        ),
                        OutlinedButton.icon(
                          onPressed: ritual.steps.isEmpty
                              ? null
                              : () async {
                                  final plan = await pickPlanTime(context);
                                  if (plan == null || !context.mounted) return;
                                  dom.planRitual(
                                    ritual,
                                    plan.$1,
                                    daily: plan.$2,
                                  );
                                  orderNotice(
                                    context,
                                    '${ritual.name} planned',
                                  );
                                },
                          icon: const Icon(Icons.schedule_rounded),
                          label: const Text('Plan'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

Future<void> _editRitual(BuildContext context, DomRitual? ritual) async {
  final dom = context.readDom;
  final name = TextEditingController(text: ritual?.name ?? '');
  var steps = [...?ritual?.steps];
  final saved = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) => AlertDialog(
        scrollable: true,
        title: Text(ritual == null ? 'New ritual' : 'Edit ritual'),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: 12),
              for (final (i, step) in steps.indexed)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(step.label),
                  trailing: IconButton(
                    onPressed: () =>
                        setState(() => steps = [...steps]..removeAt(i)),
                    icon: const Icon(Icons.remove_circle_outline_rounded),
                  ),
                ),
              if (steps.length < 12)
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final step = await _pickStep(dialogContext, dom);
                      if (step != null) {
                        setState(() => steps = [...steps, step]);
                      }
                    },
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add a step'),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: steps.isEmpty
                ? null
                : () => Navigator.pop(dialogContext, true),
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  final title = name.text.trim();
  if (saved != true || steps.isEmpty) return;
  dom.saveRitual(
    DomRitual(
      id: ritual?.id ?? '${DateTime.now().microsecondsSinceEpoch}',
      name: title.isEmpty ? 'Ritual' : title,
      steps: steps,
    ),
  );
}

enum _StepKind {
  lockUp('Lock them up'),
  addTime('Add time'),
  hideTimer('Hide the timer'),
  showTimer('Show the timer'),
  task('Order a task'),
  discipline('Punish or reward'),
  message('Say something'),
  photo('Demand a photo'),
  video('Demand a video'),
  goal('Daily goal'),
  checkIn('Check-ins'),
  trance('Send into trance'),
  toyStop('Stop the toy');

  const _StepKind(this.label);
  final String label;
}

Future<DomCommand?> _pickStep(BuildContext context, DomController dom) async {
  var kind = _StepKind.lockUp;
  var minutes = 8 * 60;
  var add = 60;
  var mode = dom.sessionModes.isEmpty ? '' : dom.sessionModes.first;
  var hidden = true;
  var goal = 3;
  var hours = 2;
  var tranceMinutes = 10;
  SubTask? task = dom.library.firstOrNull;
  Discipline? item = dom.discipline.firstOrNull;
  final text = TextEditingController();
  DomCommand make() {
    final now = DateTime.now();
    DomCommand c(DomCommandType type, Map<String, Object?> args) =>
        DomCommand(id: '', type: type, at: now, args: args);
    return switch (kind) {
      _StepKind.lockUp => c(DomCommandType.startSession, {
        'minutes': minutes,
        'mode': mode,
        'hidden': hidden,
        'penalty_minutes': 60,
      }),
      _StepKind.addTime => c(DomCommandType.lockTime, {
        'minutes': add,
        'reason': text.text.trim(),
      }),
      _StepKind.hideTimer => c(DomCommandType.hideTimer, {'hidden': true}),
      _StepKind.showTimer => c(DomCommandType.hideTimer, {'hidden': false}),
      _StepKind.task => c(DomCommandType.assignTask, {
        'task_id': task?.id ?? '',
        'title': task?.title ?? '',
      }),
      _StepKind.discipline => c(DomCommandType.discipline, {
        'item_id': item?.id ?? '',
        'title': item?.title ?? '',
        'punishment': item?.punishment ?? true,
      }),
      _StepKind.message => c(DomCommandType.message, {
        'text': text.text.trim(),
      }),
      _StepKind.photo => c(DomCommandType.demandPhoto, {
        'what': text.text.trim(),
      }),
      _StepKind.video => c(DomCommandType.demandVideo, {
        'what': text.text.trim(),
      }),
      _StepKind.goal => c(DomCommandType.setDailyGoal, {'goal': goal}),
      _StepKind.checkIn => c(DomCommandType.setCheckIn, {'hours': hours}),
      _StepKind.trance => c(DomCommandType.trance, {
        'minutes': tranceMinutes,
        'mantra': text.text.trim(),
      }),
      _StepKind.toyStop => c(DomCommandType.toyStop, const {}),
    };
  }

  bool ready() => switch (kind) {
    _StepKind.task => task != null,
    _StepKind.discipline => item != null,
    _StepKind.message ||
    _StepKind.photo ||
    _StepKind.video => text.text.trim().isNotEmpty,
    _ => true,
  };

  final step = await showDialog<DomCommand>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) {
        DropdownButtonFormField<T> pick<T>(
          String label,
          T value,
          Map<T, String> options,
          ValueChanged<T> onChanged,
        ) => DropdownButtonFormField<T>(
          initialValue: value,
          isExpanded: true,
          decoration: InputDecoration(labelText: label),
          items: [
            for (final e in options.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: (v) {
            if (v != null) setState(() => onChanged(v));
          },
        );
        final fields = <Widget>[
          if (kind == _StepKind.lockUp) ...[
            pick('For', minutes, {
              for (final h in [1, 2, 4, 8, 9, 12, 24, 48])
                h * 60: formatDomMinutes(h * 60),
            }, (v) => minutes = v),
            if (dom.sessionModes.isNotEmpty)
              pick('How', mode, {
                for (final m in dom.sessionModes) m: m,
              }, (v) => mode = v),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: hidden,
              onChanged: (v) => setState(() => hidden = v),
              title: const Text('Hide the end from them'),
            ),
          ],
          if (kind == _StepKind.addTime)
            pick('How much', add, {
              for (final m in [15, 30, 60, 120, 240]) m: formatDomMinutes(m),
            }, (v) => add = v),
          if (kind == _StepKind.task && dom.library.isNotEmpty)
            pick('Task', task!, {
              for (final t in dom.library) t: t.title,
            }, (v) => task = v),
          if (kind == _StepKind.discipline && dom.discipline.isNotEmpty)
            pick('From their list', item!, {
              for (final d in dom.discipline)
                d: '${d.punishment ? 'Punishment' : 'Reward'}: ${d.title}',
            }, (v) => item = v),
          if (kind == _StepKind.goal)
            pick('Orders a day', goal, {
              for (final g in List.generate(10, (i) => i + 1)) g: '$g',
            }, (v) => goal = v),
          if (kind == _StepKind.checkIn)
            pick('Check in', hours, {
              0: 'Off',
              for (final h in [1, 2, 3, 4, 6, 8, 12]) h: 'Every $h h',
            }, (v) => hours = v),
          if (kind == _StepKind.trance)
            pick('For', tranceMinutes, {
              for (final m in [5, 10, 20, 30]) m: formatDomMinutes(m),
            }, (v) => tranceMinutes = v),
          if (kind == _StepKind.addTime ||
              kind == _StepKind.trance ||
              kind == _StepKind.message ||
              kind == _StepKind.photo ||
              kind == _StepKind.video)
            TextField(
              controller: text,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: kind == _StepKind.addTime
                    ? 'Why (optional)'
                    : kind == _StepKind.trance
                    ? 'Mantra they come back with (optional)'
                    : kind == _StepKind.message
                    ? 'What you say'
                    : 'Of what',
              ),
            ),
        ];
        return AlertDialog(
          scrollable: true,
          title: const Text('Add a step'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                pick('Step', kind, {
                  for (final k in _StepKind.values) k: k.label,
                }, (v) => kind = v),
                for (final field in fields) ...[
                  const SizedBox(height: 10),
                  field,
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: ready()
                  ? () => Navigator.pop(dialogContext, make())
                  : null,
              child: const Text('Add'),
            ),
          ],
        );
      },
    ),
  );
  return step;
}
