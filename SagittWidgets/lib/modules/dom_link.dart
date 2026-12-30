import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../data/ecosystem.dart';
import '../ui/widget_shell.dart';
import 'module.dart';

final domLinkModule = WidgetModule(
  id: 'domLink',
  name: 'Dom link',
  about: 'Whether your sub is connected and what they are doing.',
  icon: Icons.link_rounded,
  cols: 3,
  rows: 2,
  need: ModuleNeed.dom,
  color: domColor,
  build: (c) => DomLinkWidget(s: c.s, e: c.e, neutral: c.neutral),
);

class DomLinkWidget extends StatelessWidget {
  const DomLinkWidget({
    super.key,
    required this.s,
    required this.e,
    required this.neutral,
  });

  final EcosystemState s;
  final Ecosystem e;
  final bool neutral;

  @override
  Widget build(BuildContext context) {
    final dom = s.dom;
    final at = dom?.at;
    final connected =
        at != null && DateTime.now().difference(at) < const Duration(minutes: 2);
    final String title;
    var detail = '';
    if (dom == null) {
      title = 'Not paired';
    } else {
      title = neutral
          ? (connected ? 'Connected' : 'Offline')
          : connected
          ? '${dom.app.pet} · connected'
          : 'last seen ${at == null ? '—' : hhmm(at)}';
      final session = dom.session;
      final minutes = session == null
          ? null
          : DateTime.now().difference(session.startedAt).inMinutes;
      if (neutral) {
        detail = minutes == null ? '' : '1 active · $minutes min';
      } else {
        detail = minutes != null ? 'In session $minutes min' : dom.activity;
      }
    }
    void open() => e.open('dom');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WidgetHeader(neutral ? 'Link' : 'Dom · Link', trailing: 'LAN'),
        const SizedBox(height: 10),
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: connected ? const Color(0xFF84CC16) : SagittarixColors.muted,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        MutedText(detail),
        const Spacer(),
        Row(
          children: [
            Flexible(
              child: PillButton(
                icon: Icons.notifications_none_rounded,
                label: neutral ? null : 'Check-in',
                filled: !neutral,
                onTap: open,
              ),
            ),
            const SizedBox(width: 6),
            PillButton(icon: Icons.near_me_outlined, onTap: open),
            const SizedBox(width: 6),
            PillButton(icon: Icons.visibility_outlined, onTap: open),
          ],
        ),
      ],
    );
  }
}
