import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import 'lovense_hub.dart' show LovenseToyPrefs;

/// One toy as the settings and status screens list it.
class ToyInfo {
  const ToyInfo(this.name, this.detail);

  final String name;
  final String detail;
}

/// The app's toy settings the backends need. Read fresh on every use, so a
/// change in the app applies to the next command.
class ToySettings {
  const ToySettings({
    required this.devicesEnabled,
    required this.deviceBackend,
    required this.deviceMaxPower,
    required this.lovenseAddress,
    required this.lovenseAutoConnect,
    required this.toyPrefs,
  });

  final bool devicesEnabled;

  /// 'lovense' or 'intiface'.
  final String deviceBackend;

  /// Global power limit in percent.
  final int deviceMaxPower;
  final String lovenseAddress;
  final bool lovenseAutoConnect;

  /// Per-toy choices: Lovense toys by id, Intiface devices by
  /// [intifaceMotorKey].
  final Map<String, LovenseToyPrefs> toyPrefs;

  LovenseToyPrefs prefsFor(String key) =>
      toyPrefs[key] ?? const LovenseToyPrefs();
}

/// What a toy backend needs from the app around it.
class ToyHost {
  ToyHost({
    required this.clientName,
    required this.settings,
    bool Function()? stopped,
    bool Function()? quiet,
    void Function(String message)? notify,
  }) : stopped = stopped ?? _never,
       quiet = quiet ?? _never,
       notify = notify ?? _ignore;

  /// How the app introduces itself to Lovense Remote and Intiface Central.
  final String clientName;
  final ToySettings Function() settings;

  /// True during a safe stop: nothing may drive a toy then.
  final bool Function() stopped;

  /// True while the app is locked: no notices on screen then.
  final bool Function() quiet;

  /// Shows a short notice to the user.
  final void Function(String message) notify;

  static bool _never() => false;
  static void _ignore(String _) {}
}

/// A toy backend. Intiface Central and Lovense Remote share this interface,
/// so trainers, the toy control page and rewards work the same with either.
abstract class ToyHub extends ChangeNotifier {
  ToyHub(this.host);

  final ToyHost host;

  String get label;
  bool get connected;
  String get status;
  String? get error;
  bool get scanning;
  List<ToyInfo> get toys;

  Future<void> connect(String address);
  void scan();

  /// Sets every toy to [value] (0–1). Callers pass a capped value.
  void vibrate(double value);
  void stopAll();
  Future<void> disconnect();

  /// Screens stop their toy while they close, when nothing may rebuild:
  /// the news then waits for the end of the frame.
  @override
  void notifyListeners() {
    if (_frameRunning) {
      SchedulerBinding.instance.addPostFrameCallback(
        (_) => super.notifyListeners(),
      );
    } else {
      super.notifyListeners();
    }
  }

  // Without listeners there may be no binding to ask either.
  bool get _frameRunning =>
      hasListeners &&
      SchedulerBinding.instance.schedulerPhase ==
          SchedulerPhase.persistentCallbacks;
}
