import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../data/ecosystem.dart';
import '../ui/widget_shell.dart';
import 'module.dart';

final progressModule = WidgetModule(
  id: 'progress',
  name: 'Level',
  about: 'Your level, XP and streak.',
  icon: Icons.trending_up_rounded,
  cols: 2,
  rows: 2,
  need: ModuleNeed.app,
  build: (c) => ProgressWidget(s: c.s, neutral: c.neutral, motion: c.motion),
);

class ProgressWidget extends StatelessWidget {
  const ProgressWidget({
    super.key,
    required this.s,
    required this.neutral,
    required this.motion,
  });

  final EcosystemState s;
  final bool neutral;
  final bool motion;

  @override
  Widget build(BuildContext context) {
    final app = s.app;
    if (app == null) {
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WidgetHeader('Level'),
          SizedBox(height: 12),
          MutedText('No app data yet'),
        ],
      );
    }
    final sub = app.subStatus;
    final share = sub.xpForNext > 0 ? sub.xp / sub.xpForNext : 0.0;
    const big = TextStyle(fontSize: 30, fontWeight: FontWeight.w900, height: 1.1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WidgetHeader(neutral ? 'Level' : app.app),
        const SizedBox(height: 8),
        neutral ? Text('Lv ${sub.level}', style: big) : NeonTitle('Lv ${sub.level}', style: big),
        const Spacer(),
        WidgetBar(share, motion: motion),
        const SizedBox(height: 6),
        MutedText(
          neutral
              ? '${(share * 100).round()}%'
              : '${sub.xp} / ${sub.xpForNext} XP',
        ),
        const Spacer(),
        Row(
          children: [
            Icon(
              Icons.local_fire_department_outlined,
              size: 15,
              color: neutral
                  ? SagittarixColors.muted
                  : accentLight(Theme.of(context).colorScheme.primary),
            ),
            const SizedBox(width: 6),
            Text(
              neutral ? '${sub.streak} d' : '${sub.streak}-day streak',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ],
    );
  }
}
