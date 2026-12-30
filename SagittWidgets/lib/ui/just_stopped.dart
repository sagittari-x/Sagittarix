import 'dart:async';

import 'package:flutter/widgets.dart';

import '../host.dart';

/// Builds with true for two seconds after STOP, so a press always answers.
class JustStopped extends StatefulWidget {
  const JustStopped({super.key, required this.host, required this.builder});

  final WidgetsHost host;
  final Widget Function(BuildContext context, bool stopped) builder;

  @override
  State<JustStopped> createState() => _JustStoppedState();
}

class _JustStoppedState extends State<JustStopped> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    widget.host.stopped.addListener(_show);
  }

  @override
  void dispose() {
    widget.host.stopped.removeListener(_show);
    _timer?.cancel();
    super.dispose();
  }

  void _show() {
    _timer?.cancel();
    setState(() {
      _timer = Timer(const Duration(seconds: 2), () => setState(() => _timer = null));
    });
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _timer != null);
}
