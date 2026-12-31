// SagittWidgets' own settings, in its own `widgets` component. Tells its
// listeners about every change.
import 'dart:convert';

import 'package:flutter/material.dart' show ChangeNotifier, DateUtils;
import 'package:sagittarix_core/sagittarix_core.dart';
import 'package:sagittarix_core/widget_bridge.dart';

import 'module_data.dart';

/// Where a widget was saved. Which widgets exist is not the store's business.
typedef SavedPlacement = ({String id, int col, int row});

/// Hide/show shortcut: a USB key code and modifier names ('control', 'alt').
typedef SavedHotKey = ({int usage, List<String> modifiers});

class LayoutStore extends ChangeNotifier {
  LayoutStore(this.component);

  static Future<LayoutStore> open() async {
    final before = await sagittarixComponentVersion(widgetsComponentId);
    final store = LayoutStore(
      await openSagittarixComponent(
        widgetsComponentId,
        name: 'SagittWidgets',
        version: 2,
      ),
    );
    // 1.0 saved a layout only after the first drag, so an update may find
    // none although the seven widgets were on the desktop.
    if (before == 1 && store.load() == null) await store._put('from_v1', true);
    return store;
  }

  final SagittarixComponent component;

  Map<String, dynamic> get _doc {
    try {
      return jsonDecode(component.getString('layout') ?? '{}')
          as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  Future<void> _put(String key, Object? value) async {
    await component.setString('layout', jsonEncode({..._doc, key: value}));
    notifyListeners();
  }

  /// Settings and counters of one module.
  ModuleData module(String id) => ModuleData(component, id, notifyListeners);

  /// Saved placements, or null before the first save. With [screen], the ones
  /// saved by [saveScreen].
  List<SavedPlacement>? load([String? screen]) {
    final screens = _doc['screens'];
    final list = screen == null
        ? _doc['placements']
        : screens is Map
        ? screens[screen]
        : null;
    if (list is! List) return null;
    return [
      for (final item in list)
        if (item is Map)
          (
            id: '${item['kind']}',
            col: (item['col'] as num?)?.toInt() ?? 0,
            row: (item['row'] as num?)?.toInt() ?? 0,
          ),
    ];
  }

  Future<void> save(List<SavedPlacement> placements) =>
      _put('placements', _json(placements));

  /// Where the widgets are on a screen of one size, such as '17x12' cells.
  Future<void> saveScreen(String screen, List<SavedPlacement> placements) {
    final screens = _doc['screens'];
    return _put('screens', {
      if (screens is Map) ...screens,
      screen: _json(placements),
    });
  }

  static List<Map<String, Object>> _json(List<SavedPlacement> placements) => [
    for (final p in placements) {'kind': p.id, 'col': p.col, 'row': p.row},
  ];

  /// Updated from 1.0, which had all its widgets on the desktop.
  bool get fromV1 => _doc['from_v1'] == true;

  bool get neutral => _doc['neutral'] == true;
  Future<void> setNeutral(bool value) => _put('neutral', value);

  bool get motion => _doc['motion'] != false;
  Future<void> setMotion(bool value) => _put('motion', value);

  /// Which app the widgets show: 'puppy' or 'kitty'; null = first found.
  String? get source => _doc['source'] as String?;
  Future<void> setSource(String value) => _put('source', value);

  /// The user's own hide/show shortcut; null = Ctrl+Alt+H.
  SavedHotKey? get hideKey => switch (_doc['hide_key']) {
    {'usage': final int usage, 'modifiers': final List modifiers} => (
      usage: usage,
      modifiers: [for (final m in modifiers) '$m'],
    ),
    _ => null,
  };
  Future<void> setHideKey(SavedHotKey k) =>
      _put('hide_key', {'usage': k.usage, 'modifiers': k.modifiers});

  /// STOP keeps the modules from calling the user for the rest of that day,
  /// and for twelve hours at least: midnight may be minutes away.
  bool quietAfterStop(DateTime now) {
    final at = DateTime.tryParse('${_doc['stopped_at']}')?.toLocal();
    return at != null &&
        (DateUtils.isSameDay(at, now) || now.difference(at).inHours < 12);
  }

  Future<void> setStoppedAt(DateTime at) =>
      _put('stopped_at', at.toUtc().toIso8601String());
}
