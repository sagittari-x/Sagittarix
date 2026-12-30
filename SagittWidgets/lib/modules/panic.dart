import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../ui/just_stopped.dart';
import '../ui/widget_shell.dart';
import 'module.dart';

final panicModule = WidgetModule(
  id: 'panic',
  name: 'Stop',
  about: 'Your safeword. It is always in the tray menu too.',
  icon: Icons.dangerous_outlined,
  cols: 1,
  rows: 1,
  color: panicColor,
  alwaysFull: true,
  build: (c) => PanicWidget(host: c.host, motion: c.motion),
);

/// Safeword. Looks the same in every mode and always wins.
class PanicWidget extends StatelessWidget {
  const PanicWidget({super.key, required this.host, required this.motion});

  final WidgetsHost host;
  final bool motion;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: host.stop,
    child: JustStopped(
      host: host,
      builder: (context, stopped) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          NeonPulse(
            radius: 14,
            enabled: motion,
            child: Icon(
              stopped ? Icons.check_rounded : Icons.dangerous_outlined,
              size: 24,
              color: panicColor,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            stopped ? 'STOPPED' : 'STOP',
            style: const TextStyle(
              color: panicColor,
              fontSize: 10,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.2,
            ),
          ),
        ],
      ),
    ),
  );
}
