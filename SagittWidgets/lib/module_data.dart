// A module's settings and counters: one json document under `module:<id>` in
// the widgets component. Removing the widget keeps it.
import 'dart:convert';

import 'package:sagittarix_core/sagittarix_core.dart';

/// Something the user can change about a module in the settings panel.
sealed class ModuleSetting {
  const ModuleSetting(this.key, this.label);
  final String key;
  final String label;
}

class NumberSetting extends ModuleSetting {
  const NumberSetting(
    super.key,
    super.label, {
    required this.min,
    required this.max,
    required this.fallback,
    this.unit = '',
  });

  final int min;
  final int max;
  final int fallback;

  /// Written right after the number, with its own space (' min', '%').
  final String unit;
}

/// A list of lines the user can replace with their own.
class TextsSetting extends ModuleSetting {
  const TextsSetting(super.key, super.label, {required this.fallback});
  final List<String> fallback;
}

class ModuleData {
  const ModuleData(this._component, this._id, this._changed);

  final SagittarixComponent _component;
  final String _id;
  final void Function() _changed;

  Map<String, dynamic> get _doc {
    try {
      return jsonDecode(_component.getString('module:$_id') ?? '{}')
          as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  Object? operator [](String key) => _doc[key];

  /// Stores [values]; a null removes its key.
  Future<void> put(Map<String, Object?> values) async {
    final doc = {..._doc, ...values}..removeWhere((_, v) => v == null);
    await _component.setString('module:$_id', jsonEncode(doc));
    _changed();
  }

  int number(NumberSetting s) => switch (this[s.key]) {
    final num v => v.round().clamp(s.min, s.max),
    _ => s.fallback,
  };

  List<String> texts(TextsSetting s) {
    final own = switch (this[s.key]) {
      final List v => [
        for (final line in v)
          if ('$line'.trim().isNotEmpty) '$line'.trim(),
      ],
      _ => const <String>[],
    };
    return own.isEmpty ? s.fallback : own;
  }

  int count(String key) => switch (this[key]) {
    final num v => v.toInt(),
    _ => 0,
  };

  DateTime? date(String key) => DateTime.tryParse('${this[key]}')?.toLocal();
}
