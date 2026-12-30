import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/post.dart';
import 'content_block.dart';
import 'library_storage.dart';

/// Posts opened in the viewer on this device: the recent ones in full (for
/// "Recently viewed") and many more as keys (to mark or hide what was seen).
/// It never leaves the device and is not part of the library sync.
class SeenHistory extends ChangeNotifier {
  SeenHistory(this._storage) {
    _read();
  }

  static const _key = 'sagitt_browser_seen_v1';
  static const maxRecent = 300;
  static const maxKeys = 20000;
  static const _saveDelay = Duration(seconds: 3);

  final LibraryStorage _storage;

  /// Newest first.
  final List<Post> _recent = [];

  /// Content keys (same file on any site counts once), oldest first.
  final Set<String> _keys = {};
  bool _hideSeen = false;
  Timer? _saveTimer;

  List<Post> get recent => List.unmodifiable(_recent);
  int get count => _keys.length;
  bool contains(Post p) => _keys.contains(p.contentKey);

  /// Leaves seen posts out of search results and folder feeds.
  bool get hideSeen => _hideSeen;
  set hideSeen(bool v) {
    if (v == _hideSeen) return;
    _hideSeen = v;
    _changed(now: true);
  }

  /// Whether [p] stays in results under the current choice.
  bool shows(Post p) => !_hideSeen || !contains(p);

  void mark(Post p) {
    if (isHardBlockedPost(p)) return;
    final key = p.contentKey;
    final known = _recent.isNotEmpty && _recent.first.contentKey == key;
    if (known) return;
    _keys
      ..remove(key)
      ..add(key);
    while (_keys.length > maxKeys) {
      _keys.remove(_keys.first);
    }
    _recent
      ..removeWhere((r) => r.contentKey == key)
      ..insert(0, p);
    if (_recent.length > maxRecent) {
      _recent.removeRange(maxRecent, _recent.length);
    }
    _changed();
  }

  void forget(Post p) {
    final key = p.contentKey;
    final had = _keys.remove(key);
    _recent.removeWhere((r) => r.contentKey == key);
    if (had) _changed(now: true);
  }

  void clear() {
    _keys.clear();
    _recent.clear();
    _changed(now: true);
  }

  void _changed({bool now = false}) {
    notifyListeners();
    _saveTimer?.cancel();
    if (now) {
      _save();
    } else {
      _saveTimer = Timer(_saveDelay, _save);
    }
  }

  /// Writes pending changes now (e.g. when the app goes to the background).
  void flush() {
    if (_saveTimer?.isActive ?? false) {
      _saveTimer!.cancel();
      _save();
    }
  }

  void _save() => _storage.write(
    _key,
    jsonEncode({
      'hideSeen': _hideSeen,
      'keys': _keys.toList(),
      'recent': [for (final p in _recent) p.toJson()],
    }),
  );

  void _read() {
    final raw = _storage.read(_key);
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      _hideSeen = j['hideSeen'] as bool? ?? false;
      _keys.addAll([for (final k in j['keys'] as List? ?? const []) '$k']);
      _recent.addAll(
        [
          for (final p in j['recent'] as List? ?? const [])
            if (p is Map<String, dynamic>) Post.fromJson(p),
        ]..removeWhere(isHardBlockedPost),
      );
    } catch (e) {
      debugPrint('SagittBrowser: could not read the viewing history: $e');
    }
  }

  @override
  void dispose() {
    flush();
    super.dispose();
  }
}
