import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../data/ecosystem.dart';
import '../ui/widget_shell.dart';
import 'module.dart';

const _size = NumberSetting(
  'size',
  'Text size',
  min: 12,
  max: 28,
  fallback: 19,
  unit: ' px',
);

final phraseModule = WidgetModule(
  id: 'phrase',
  name: 'Phrase',
  about: 'The phrase you live by right now, with a reroll.',
  icon: Icons.format_quote_rounded,
  cols: 4,
  rows: 2,
  need: ModuleNeed.app,
  settings: const [_size],
  build: (c) => PhraseWidget(
    s: c.s,
    e: c.e,
    neutral: c.neutral,
    motion: c.motion,
    size: c.data.number(_size).toDouble(),
  ),
);

class PhraseWidget extends StatefulWidget {
  const PhraseWidget({
    super.key,
    required this.s,
    required this.e,
    required this.neutral,
    required this.motion,
    required this.size,
  });

  final EcosystemState s;
  final Ecosystem e;
  final bool neutral;
  final bool motion;
  final double size;

  @override
  State<PhraseWidget> createState() => _PhraseWidgetState();
}

class _PhraseWidgetState extends State<PhraseWidget> {
  bool _reveal = false;

  @override
  Widget build(BuildContext context) {
    final app = widget.s.app;
    final text = widget.s.phraseText;
    final index = app?.phrases.indexWhere((p) => p.text == text) ?? -1;
    final hidden = widget.neutral && !_reveal;
    final style = TextStyle(fontSize: widget.size, fontWeight: FontWeight.w800, height: 1.2);
    final Widget body;
    if (text == null) {
      body = const MutedText('No phrase yet', size: 13);
    } else if (hidden) {
      body = const Row(
        children: [
          Icon(Icons.visibility_off_outlined, size: 16, color: SagittarixColors.muted),
          SizedBox(width: 8),
          MutedText('Hidden · hover to reveal', size: 13),
        ],
      );
    } else if (widget.neutral) {
      body = Text(text, style: style, maxLines: 2, overflow: TextOverflow.ellipsis);
    } else {
      body = NeonTitle(text, style: style);
    }
    return MouseRegion(
      onEnter: (_) => setState(() => _reveal = true),
      onExit: (_) => setState(() => _reveal = false),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WidgetHeader(
            widget.neutral ? 'Note' : 'Phrase',
            trailing: index < 0 ? null : '${index + 1} / ${app!.phrases.length}',
          ),
          const SizedBox(height: 10),
          Expanded(
            child: AnimatedSwitcher(
              duration: Duration(milliseconds: widget.motion ? 300 : 0),
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topLeft,
                children: [...previous, ?current],
              ),
              child: KeyedSubtree(key: ValueKey('$hidden$text'), child: body),
            ),
          ),
          if (app != null && app.phrases.isNotEmpty)
            PillButton(
              icon: Icons.shuffle_rounded,
              label: 'Reroll',
              filled: !widget.neutral,
              motion: widget.motion,
              onTap: widget.e.reroll,
            ),
        ],
      ),
    );
  }
}
