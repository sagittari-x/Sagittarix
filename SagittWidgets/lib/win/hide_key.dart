// The system-wide "hide all" shortcut and changing it.
import 'dart:ffi';

import 'package:flutter/services.dart';
import 'package:hotkey_manager/hotkey_manager.dart';

import '../layout_store.dart';

const defaultHideKey = (usage: 0x0007000b, modifiers: ['control', 'alt']); // H

const _modifierLabels = {'control': 'Ctrl', 'alt': 'Alt', 'shift': 'Shift', 'meta': 'Win'};
const _modifierFlags = {'alt': 1, 'control': 2, 'shift': 4, 'meta': 8}; // MOD_*

/// Windows key code of a letter, digit or F1-F12 (by USB code); null for
/// anything else, which is not allowed in the shortcut.
int? _virtualKey(int usage) => switch (usage & 0xffff) {
  final u when usage >> 16 != 7 || u < 0x04 => null,
  final u when u <= 0x1d => 0x41 + u - 0x04, // A-Z
  0x27 => 0x30, // 0
  final u when u <= 0x26 => 0x31 + u - 0x1e, // 1-9
  final u when u >= 0x3a && u <= 0x45 => 0x70 + u - 0x3a, // F1-F12
  _ => null,
};

String hideKeyLabel(SavedHotKey k) {
  final vk = _virtualKey(k.usage) ?? 0x3f;
  return [
    for (final e in _modifierLabels.entries)
      if (k.modifiers.contains(e.key)) e.value,
    vk >= 0x70 ? 'F${vk - 0x6f}' : String.fromCharCode(vk),
  ].join('+');
}

/// The shortcut in a key press: a letter, digit or F-key held with Ctrl, Alt
/// or Win. Null while it is not complete.
SavedHotKey? hideKeyFrom(PhysicalKeyboardKey key, Set<PhysicalKeyboardKey> held) {
  if (_virtualKey(key.usbHidUsage) == null) return null;
  final modifiers = [
    for (final m in HotKeyModifier.values)
      if (_modifierFlags.containsKey(m.name) && m.physicalKeys.any(held.contains)) m.name,
  ];
  if (modifiers.every((m) => m == 'shift')) return null;
  return (usage: key.usbHidUsage, modifiers: modifiers);
}

final _user32 = DynamicLibrary.open('user32.dll');
final _registerHotKey = _user32.lookupFunction<
    Int32 Function(IntPtr, Int32, Uint32, Uint32),
    int Function(int, int, int, int)>('RegisterHotKey');
final _unregisterHotKey = _user32.lookupFunction<Int32 Function(IntPtr, Int32),
    int Function(int, int)>('UnregisterHotKey');

/// The plugin never says that another app owns a shortcut, so try it first.
bool _isFree(SavedHotKey k) {
  final flags = k.modifiers.fold(0, (sum, m) => sum | (_modifierFlags[m] ?? 0));
  const id = 0x5a57;
  if (_registerHotKey(0, id, flags, _virtualKey(k.usage)!) == 0) return false;
  _unregisterHotKey(0, id);
  return true;
}

class HideKey {
  HideKey(this._store, this._onPressed);

  final LayoutStore _store;
  final void Function() _onPressed;
  HotKey? _registered;

  SavedHotKey get _current => _store.hideKey ?? defaultHideKey;

  Future<void> start() => _register(_current);

  /// False when another app already uses [k]; the old shortcut stays then.
  Future<bool> change(SavedHotKey k) async {
    if (hideKeyLabel(k) == hideKeyLabel(_current) && _registered != null) return true;
    if (!_isFree(k)) return false;
    if (_registered case final old?) await hotKeyManager.unregister(old);
    await _register(k);
    await _store.setHideKey(k);
    return true;
  }

  Future<void> stop() => hotKeyManager.unregisterAll();

  Future<void> _register(SavedHotKey k) async {
    _registered = null;
    final key = PhysicalKeyboardKey.findKeyByCode(k.usage);
    if (key == null || _virtualKey(k.usage) == null || !_isFree(k)) return;
    final hotKey = HotKey(
      key: key,
      modifiers: [
        for (final m in HotKeyModifier.values)
          if (k.modifiers.contains(m.name)) m,
      ],
    );
    try {
      await hotKeyManager.register(hotKey, keyDownHandler: (_) => _onPressed());
      _registered = hotKey;
    } catch (_) {
      // Without the shortcut the tray item still works.
    }
  }
}
