// Decides whether the widgets may animate: off when the user turned motion
// off, Windows limits animations, something runs full screen (a game, a
// presentation), or the laptop is on battery.
import 'dart:async';
import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

final _user32 = DynamicLibrary.open('user32.dll');
final _shell32 = DynamicLibrary.open('shell32.dll');
final _kernel32 = DynamicLibrary.open('kernel32.dll');

final _systemParametersInfo = _user32.lookupFunction<
    Int32 Function(Uint32, Uint32, Pointer<Void>, Uint32),
    int Function(int, int, Pointer<Void>, int)>('SystemParametersInfoW');
final _queryNotificationState = _shell32.lookupFunction<
    Int32 Function(Pointer<Int32>),
    int Function(Pointer<Int32>)>('SHQueryUserNotificationState');
final _getSystemPowerStatus = _kernel32.lookupFunction<
    Int32 Function(Pointer<Uint8>),
    int Function(Pointer<Uint8>)>('GetSystemPowerStatus');

const _spiGetClientAreaAnimation = 0x1042;

/// QUNS_BUSY, QUNS_RUNNING_D3D_FULL_SCREEN, QUNS_PRESENTATION_MODE.
const _fullScreenStates = {2, 3, 4};

/// QUNS_NOT_PRESENT: locked, screen saver or another user's session.
const _away = 1;

int _notificationState() => using((arena) {
  final state = arena<Int32>();
  return _queryNotificationState(state) == 0 ? state.value : 0;
});

/// Nobody would see a widget calling: away, or something runs full screen.
bool userBusy() {
  final state = _notificationState();
  return state == _away || _fullScreenStates.contains(state);
}

bool systemAllowsMotion() => using((arena) {
  final flag = arena<Int32>();
  if (_systemParametersInfo(_spiGetClientAreaAnimation, 0, flag.cast(), 0) != 0 &&
      flag.value == 0) {
    return false;
  }
  if (_fullScreenStates.contains(_notificationState())) return false;
  // SYSTEM_POWER_STATUS: ACLineStatus 0 = on battery; BatteryFlag 128 = none.
  final power = arena<Uint8>(12);
  if (_getSystemPowerStatus(power) != 0 && power[0] == 0 && power[1] != 128) {
    return false;
  }
  return true;
});

class MotionGate extends ValueNotifier<bool> {
  MotionGate({bool Function()? probe})
    : _probe = probe ?? systemAllowsMotion,
      super(true);

  final bool Function() _probe;
  Timer? _timer;

  void start() {
    check();
    _timer ??= Timer.periodic(const Duration(seconds: 5), (_) => check());
  }

  void check() => value = sagittarixMotion && _probe();

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
