// What the base offers its modules: the app data, the settings, STOP, and
// whether this is a good moment to bother the user.
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'data/ecosystem.dart';
import 'layout_store.dart';

/// [WidgetsHost.panel] values that are not a module id.
const panelWidgets = '';
const panelGeneral = '#general';

class _Signal extends ChangeNotifier {
  void fire() => notifyListeners();
}

class WidgetsHost {
  WidgetsHost({
    required this.store,
    required this.eco,
    bool Function()? busy,
    this.clock = DateTime.now,
    Random? random,
  }) : _busy = busy ?? (() => false),
       random = random ?? Random();

  final LayoutStore store;
  final Ecosystem eco;
  final bool Function() _busy;
  final DateTime Function() clock;
  final Random random;

  /// "Hide all": nothing is visible, running modules wait.
  final hidden = ValueNotifier(false);

  /// The settings panel: null = closed, else the module shown in it (or
  /// [panelWidgets] / [panelGeneral]).
  final panel = ValueNotifier<String?>(null);

  /// The module that is calling the user right now: shown above other windows.
  final summoned = ValueNotifier<String?>(null);

  final _stopped = _Signal();

  /// Fires on STOP: running modules end at once.
  Listenable get stopped => _stopped;

  bool get neutral => store.neutral || (eco.value.app?.neutral ?? false);

  /// No calls now: neutral, hidden, stopped today, away or in full screen.
  bool get quiet =>
      neutral || hidden.value || store.quietAfterStop(clock()) || _busy();

  Future<void> stop() async {
    _stopped.fire();
    summoned.value = null;
    try {
      await eco.panic();
    } finally {
      await store.setStoppedAt(clock());
    }
  }
}
