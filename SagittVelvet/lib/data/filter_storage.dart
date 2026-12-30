import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'search.dart';

/// Keeps the user's saved search preferences on this device.
class FilterStorage {
  const FilterStorage();

  static const _key = 'velvet.saved_filters';

  Future<SearchFilters?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null) return null;
      return SearchFilters.fromJson(jsonDecode(raw) as Map<String, Object?>);
    } catch (_) {
      // Unreadable preferences only mean starting without them.
      return null;
    }
  }

  Future<void> save(SearchFilters? filters) async {
    final prefs = await SharedPreferences.getInstance();
    if (filters == null) {
      await prefs.remove(_key);
    } else {
      await prefs.setString(_key, jsonEncode(filters.toJson()));
    }
  }
}
