import 'dart:async';

import 'package:flutter/widgets.dart';

import 'module.dart';

abstract class ModuleView extends StatefulWidget {
  const ModuleView(this.c, {super.key});
  final ModuleContext c;
}

/// For modules that run by themselves for a while: ticks while started, waits
/// while the widgets are hidden, ends on STOP and when the widget is removed.
abstract class RunningState<T extends ModuleView> extends State<T> {
  Timer? _timer;

  ModuleContext get c => widget.c;
  bool get running => _timer != null;

  /// Whether ticks are skipped right now.
  bool get held => c.host.hidden.value;

  void tick();

  @override
  void initState() {
    super.initState();
    c.host.stopped.addListener(halt);
  }

  @override
  void dispose() {
    c.host.stopped.removeListener(halt);
    _timer?.cancel();
    super.dispose();
  }

  void run([Duration every = const Duration(seconds: 1)]) {
    _timer?.cancel();
    setState(() {
      _timer = Timer.periodic(every, (_) {
        if (!held) setState(tick);
      });
    });
  }

  void halt() {
    if (!running) return;
    setState(() {
      _timer?.cancel();
      _timer = null;
    });
  }
}

/// Rebuilds every so often, for widgets that show the clock or the date.
mixin Ticking<T extends StatefulWidget> on State<T> {
  Duration get every;
  void onTick() => setState(() {});

  late final Timer _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(every, (_) => onTick());
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }
}
