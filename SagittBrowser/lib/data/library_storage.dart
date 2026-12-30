import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sagittarix_core/sagittarix_core.dart';

/// Where SagittBrowser keeps its library: string documents by key.
abstract class LibraryStorage {
  String? read(String key);

  Future<void> write(String key, String value);

  Future<void> remove(String key);

  /// For the settings screen: where the data lives.
  String get location;

  /// The shared Sagittarix database (component `browser`), with the data of
  /// earlier versions moved over from SharedPreferences on first start.
  /// Falls back to SharedPreferences when the database can't be opened, so
  /// the app still starts.
  static Future<LibraryStorage> open() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final component = await openSagittarixComponent(
        'browser',
        name: 'SagittBrowser',
        version: 1,
        legacy: () async => legacyDocuments(prefs),
      );
      // Moved: the old copy would only linger and go stale.
      if (component.keys.isNotEmpty) {
        for (final key in legacyKeys) {
          await prefs.remove(key);
        }
      }
      return ComponentLibraryStorage(component);
    } catch (e) {
      debugPrint(
        'SagittBrowser: shared database unavailable, using '
        'local preferences: $e',
      );
      return PrefsLibraryStorage(prefs);
    }
  }

  /// Keys the app used in SharedPreferences before the shared database.
  static const legacyKeys = [
    'sagitt_browser_state_v1',
    'sagitt_browser_tag_types_v1',
    'offline_folders',
  ];

  /// The documents to import from SharedPreferences (string lists become
  /// JSON arrays, the store keeps strings only).
  @visibleForTesting
  static Map<String, String> legacyDocuments(SharedPreferences prefs) => {
    for (final key in legacyKeys)
      if (prefs.get(key) case final Object value)
        key: value is String ? value : jsonEncode(value),
  };
}

/// [LibraryStorage] over the shared Sagittarix database.
class ComponentLibraryStorage implements LibraryStorage {
  ComponentLibraryStorage(this._component);

  final SagittarixComponent _component;

  @override
  String? read(String key) => _component.getString(key);

  @override
  Future<void> write(String key, String value) async {
    if (!await _component.setString(key, value)) {
      debugPrint('SagittBrowser: could not save $key');
    }
  }

  @override
  Future<void> remove(String key) => _component.remove(key);

  @override
  String get location => _component.location;
}

/// [LibraryStorage] over SharedPreferences (tests, and the fallback).
class PrefsLibraryStorage implements LibraryStorage {
  PrefsLibraryStorage(this._prefs);

  final SharedPreferences _prefs;

  @override
  String? read(String key) {
    final value = _prefs.get(key);
    if (value is List) return jsonEncode(value);
    return value as String?;
  }

  @override
  Future<void> write(String key, String value) => _prefs.setString(key, value);

  @override
  Future<void> remove(String key) => _prefs.remove(key);

  @override
  String get location => 'local preferences';
}
