import 'package:flutter/foundation.dart';

/// The safe stop shared by everything that can drive a toy or play media:
/// from a panic or lock until the user is back in the unlocked app, nothing
/// may drive a toy, whatever timers are still running.
abstract final class ToySafety {
  /// True while a safe stop holds.
  static bool active = false;

  /// Bumped on every safe stop, so running screens can stop their own work.
  static final signal = ValueNotifier<int>(0);
}
