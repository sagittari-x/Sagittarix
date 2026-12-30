import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../app/dom_theme.dart';
import '../models/models.dart';
import '../widgets/common.dart';

/// New tasks, punishments and rewards the sub has to accept first.
class SuggestionsScreen extends StatefulWidget {
  const SuggestionsScreen({super.key});

  @override
  State<SuggestionsScreen> createState() => _SuggestionsScreenState();
}

class _SuggestionsScreenState extends State<SuggestionsScreen> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  SuggestionKind _kind = SuggestionKind.task;
  OnApproval _onApproval = OnApproval.activate;
  int _intensity = 3;
  int _minutes = 30;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  void _send() {
    if (_title.text.trim().isEmpty) return;
    context.readDom.suggest(
      kind: _kind,
      title: _title.text.trim(),
      description: _description.text.trim(),
      onApproval: _onApproval,
      intensity: _intensity,
      minutes: _minutes,
    );
    _title.clear();
    _description.clear();
    demoNotice(
      context,
      context.readDom.isDemo
          ? 'Demo: suggestion sent. Your sub has to accept it.'
          : 'Sent. Now they have to say yes.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final dom = context.dom;
    final now = DateTime.now();
    return DomPage(
      banner: const SectionBanner(
        art: 'card_suggestions',
        eyebrow: 'NEW RULES',
        title: 'Suggestions',
        text:
            'Write something new for your sub. They accept or refuse; once '
            'accepted it starts right away unless you choose otherwise.',
      ),
      children: [
        GlassSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const CardTitle('Write a new one'),
              PillTabs<SuggestionKind>(
                value: _kind,
                options: const {
                  SuggestionKind.task: 'Task',
                  SuggestionKind.punishment: 'Punishment',
                  SuggestionKind.reward: 'Reward',
                },
                onChanged: (value) => setState(() => _kind = value),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _title,
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _description,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'What exactly they must do',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Text('Intensity'),
                  Expanded(
                    child: Slider(
                      value: _intensity.toDouble(),
                      min: 1,
                      max: 5,
                      divisions: 4,
                      label: '$_intensity',
                      onChanged: (v) => setState(() => _intensity = v.round()),
                    ),
                  ),
                  SizedBox(
                    width: 130,
                    child: GlassDropdown<int>(
                      value: _minutes,
                      expanded: true,
                      items: const {
                        0: 'No set time',
                        10: '10 min',
                        30: '30 min',
                        60: '1 h',
                        180: '3 h',
                        1440: 'All day',
                      },
                      onChanged: (v) => setState(() => _minutes = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'Once they accept',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              GlassDropdown<OnApproval>(
                value: _onApproval,
                expanded: true,
                items: {
                  OnApproval.activate: switch (_kind) {
                    SuggestionKind.task => 'Becomes the current order',
                    SuggestionKind.punishment => 'Punishment starts at once',
                    SuggestionKind.reward => 'Reward is given at once',
                  },
                  OnApproval.libraryOnly: 'Only added to their library',
                  OnApproval.queue: 'Goes to the queue',
                },
                onChanged: (value) => setState(() => _onApproval = value),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _send,
                icon: const Icon(Icons.send_rounded, size: 18),
                label: const Text('Send to your sub'),
              ),
            ],
          ),
        ),
        GlassSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const CardTitle('Sent'),
              for (final s in dom.suggestions)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(switch (s.state) {
                    SuggestionState.waiting => Icons.hourglass_top_rounded,
                    SuggestionState.approved => Icons.check_circle_rounded,
                    SuggestionState.refused => Icons.cancel_rounded,
                  }, color: accentLight(domAccent)),
                  title: Text(s.title),
                  subtitle: Text(
                    '${s.kind.name} · ${switch (s.state) {
                      SuggestionState.waiting => 'waiting for them',
                      SuggestionState.approved => 'accepted',
                      SuggestionState.refused => 'refused',
                    }} · ${ago(s.sentAt, now)}',
                  ),
                ),
              if (dom.suggestions.isEmpty)
                const Text(
                  'Nothing sent yet.',
                  style: TextStyle(color: SagittarixColors.muted),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
