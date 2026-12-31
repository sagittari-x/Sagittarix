import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../app/dom_controller.dart';
import '../app/dom_theme.dart';
import '../widgets/common.dart';

/// The remote keyholder: time, the hidden timer and early release.
class SessionScreen extends StatelessWidget {
  const SessionScreen({super.key});

  Future<void> _change(BuildContext context, int minutes) async {
    final dom = context.readDom;
    final reason = TextEditingController(
      text: minutes > 0 ? 'Because I can' : 'Good behaviour',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(
          minutes > 0
              ? 'Add ${formatMinutes(minutes)}'
              : 'Take off ${formatMinutes(-minutes)}',
        ),
        content: TextField(
          controller: reason,
          decoration: const InputDecoration(labelText: 'Reason your sub sees'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Do it'),
          ),
        ],
      ),
    );
    if (ok == true) {
      dom.changeLockTime(minutes, reason.text.trim());
      if (context.mounted) {
        orderNotice(
          context,
          '${minutes > 0 ? 'added' : 'took off'} ${formatMinutes(minutes.abs())}.',
        );
      }
    }
  }

  /// Picks the exact release time; the difference goes out as time added
  /// or taken off (within the daily limit the sub's app enforces).
  Future<void> _setEnd(BuildContext context, DateTime end) async {
    final dom = context.readDom;
    final now = DateTime.now();
    final latest = now.add(const Duration(days: 60));
    final day = await showDatePicker(
      context: context,
      initialDate: end.isBefore(now) ? now : end,
      firstDate: now,
      lastDate: end.isAfter(latest) ? end : latest,
      helpText: 'Release on',
    );
    if (day == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(end),
      helpText: 'Release at',
    );
    if (time == null || !context.mounted) return;
    final target = DateTime(
      day.year,
      day.month,
      day.day,
      time.hour,
      time.minute,
    );
    final minutes = minutesToRelease(end, target, DateTime.now());
    if (minutes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('That time is gone. To end it now, let them out.'),
        ),
      );
      return;
    }
    if (minutes == 0) return;
    dom.changeLockTime(minutes, 'New release time');
    orderNotice(
      context,
      '${minutes > 0 ? 'added' : 'took off'} ${formatMinutes(minutes.abs())}.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final dom = context.dom;
    final sub = dom.sub;
    final session = sub.session;
    final now = DateTime.now();
    return DomPage(
      banner: SectionBanner(
        art: 'card_session',
        eyebrow: 'REMOTE KEYHOLDER',
        title: 'You hold the keys',
        text:
            'Add or take time, hide the clock from your ${sub.app.pet}, and '
            'decide when they get out. Their safeword and emergency release '
            'always work.',
      ),
      children: [
        if (session == null)
          const _LockUpCard()
        else ...[
          Columns(
            minWidth: 340,
            children: [
              GlassSurface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CardTitle(
                      'Release in',
                      subtitle:
                          '${session.plannedEnd == null ? 'No release time' : 'Ends ${_dateTime(session.plannedEnd!)}'} · '
                          '${sub.app.sessionState.toLowerCase()} since '
                          '${_dateTime(session.startedAt)}',
                    ),
                    Text(
                      session.plannedEnd == null
                          ? 'Open-ended'
                          : countdown(session.plannedEnd!.difference(now)),
                      style: const TextStyle(
                        fontSize: 40,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -1,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        // Their app takes at most 12 h more a day.
                        for (final m in const [30, 60, 240, 720])
                          FilledButton.tonal(
                            onPressed: () => _change(context, m),
                            child: Text('+ ${formatMinutes(m)}'),
                          ),
                        for (final m in const [-30, -60])
                          OutlinedButton(
                            onPressed: () => _change(context, m),
                            child: Text('− ${formatMinutes(-m)}'),
                          ),
                        if (session.plannedEnd != null)
                          OutlinedButton.icon(
                            onPressed: () =>
                                _setEnd(context, session.plannedEnd!),
                            icon: const Icon(Icons.event_rounded, size: 18),
                            label: const Text('Set the end…'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Material(
                      type: MaterialType.transparency,
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Hide the timer from your sub'),
                        subtitle: const Text(
                          'They only know it is not over yet. You always '
                          'see the real end.',
                        ),
                        value: session.hiddenFromSub,
                        onChanged: dom.setTimerHidden,
                      ),
                    ),
                  ],
                ),
              ),
              GlassSurface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const CardTitle(
                      'Early release',
                      subtitle: 'Replaces the keyholder PIN',
                    ),
                    if (session.releaseRequested) ...[
                      const Text(
                        'Your sub asked to be let out early. Your call.',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton(
                            onPressed: () => dom.answerRelease(approve: false),
                            child: const Text('Refuse'),
                          ),
                          OutlinedButton(
                            onPressed: () => dom.answerRelease(approve: true),
                            child: const Text('Let them out'),
                          ),
                        ],
                      ),
                    ] else
                      const Text(
                        'No request waiting. When your sub begs, it shows '
                        'up here while the app is open.',
                        style: TextStyle(color: SagittarixColors.muted),
                      ),
                    const SizedBox(height: 14),
                    Text(
                      session.onBreak
                          ? 'On a short break right now.'
                          : 'Not on a break.',
                      style: const TextStyle(color: SagittarixColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          GlassSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CardTitle('Time changes'),
                for (final event in session.events)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      event.minutes == 0
                          ? Icons.info_rounded
                          : event.minutes > 0
                          ? Icons.add_circle_rounded
                          : Icons.remove_circle_rounded,
                      color: accentLight(domAccent),
                    ),
                    title: Text(
                      event.minutes == 0
                          ? event.reason
                          : '${event.minutes > 0 ? '+' : '−'}'
                                '${formatMinutes(event.minutes.abs())} · '
                                '${event.reason}',
                    ),
                    subtitle: Text(
                      '${ago(event.at, now)}'
                      '${event.byDom ? ' · by you' : ' · by the app'}',
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

String _dateTime(DateTime at) =>
    '${at.day}.${at.month.toString().padLeft(2, '0')} '
    '${at.hour.toString().padLeft(2, '0')}:'
    '${at.minute.toString().padLeft(2, '0')}';

/// No session running: the Dom locks their sub up with their own settings.
class _LockUpCard extends StatefulWidget {
  const _LockUpCard();

  @override
  State<_LockUpCard> createState() => _LockUpCardState();
}

class _LockUpCardState extends State<_LockUpCard> {
  static const _lengths = {
    120: '2 h',
    480: '8 h',
    1440: '1 day',
    4320: '3 days',
    10080: '7 days',
  };
  static const _penalties = {
    0: 'Nothing',
    30: '+30 min',
    60: '+1 h',
    120: '+2 h',
    240: '+4 h',
  };

  int _minutes = 1440;
  int _penalty = 120;
  bool _hidden = true;
  String? _mode;

  @override
  Widget build(BuildContext context) {
    final dom = context.dom;
    final sub = dom.sub;
    final modes = dom.sessionModes;
    final mode = modes.contains(_mode) ? _mode! : modes.first;
    return GlassSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardTitle(
            'Lock ${sub.name} up',
            subtitle:
                'No ${sub.app.sessionName.toLowerCase()} session running. '
                'Start one with your rules.',
          ),
          const Text('How long', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in _lengths.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: _minutes == e.key,
                  onSelected: (_) => setState(() => _minutes = e.key),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Columns(
            minWidth: 220,
            children: [
              GlassDropdown<String>(
                value: mode,
                expanded: true,
                items: {for (final m in modes) m: m},
                onChanged: (value) => setState(() => _mode = value),
              ),
              GlassDropdown<int>(
                value: _penalty,
                expanded: true,
                items: {
                  for (final e in _penalties.entries)
                    e.key: 'Skipped task: ${e.value}',
                },
                onChanged: (value) => setState(() => _penalty = value),
              ),
            ],
          ),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Hide the end from them'),
              subtitle: const Text('You always see it.'),
              value: _hidden,
              onChanged: (value) => setState(() => _hidden = value),
            ),
          ),
          const SizedBox(height: 6),
          FilledButton.icon(
            onPressed: () {
              dom.startSession(
                minutes: _minutes,
                mode: mode,
                hidden: _hidden,
                penaltyMinutes: _penalty,
              );
              orderNotice(context, '${sub.name} goes into $mode.');
            },
            icon: const Icon(Icons.lock_rounded),
            label: const Text('Lock them up'),
          ),
        ],
      ),
    );
  }
}

/// Minutes to add (or take off) so that a lock ending at [end] ends at
/// [target]; null when that time has passed.
int? minutesToRelease(DateTime end, DateTime target, DateTime now) =>
    target.isBefore(now)
    ? null
    : target
          .difference(
            DateTime(end.year, end.month, end.day, end.hour, end.minute),
          )
          .inMinutes;
