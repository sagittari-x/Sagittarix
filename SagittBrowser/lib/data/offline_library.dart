import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/post.dart';
import 'library_storage.dart';
import 'library_store.dart';
import 'post_export.dart';

/// Where an offline collection stands.
@immutable
class OfflineStatus {
  const OfflineStatus({
    this.wanted = 0,
    this.present = 0,
    this.downloading = false,
    this.failed = 0,
    this.error,
  });

  /// Files the offline folders need (each post: its file and its preview).
  final int wanted;

  /// Of those, the ones already on disk.
  final int present;
  final bool downloading;

  /// Downloads that failed in the last pass; they are retried on the next.
  final int failed;
  final String? error;

  bool get complete => wanted > 0 && present >= wanted;
}

/// Favorites folders kept on this device: every post of a folder marked
/// offline is downloaded (the original, or the playable video, plus its
/// preview) into the app's own storage, and [NetImage] and the video player
/// use those files instead of the network. Posts that leave the folders are
/// deleted from disk on the next pass.
///
/// The choice of folders is per device and never synced: a phone may keep
/// one folder while the desktop keeps them all. Unavailable on the web.
class OfflineLibrary extends ChangeNotifier {
  OfflineLibrary._(this._store, this._storage, this._dir, this._client);

  /// The running library (null on the web and before [start]).
  static OfflineLibrary? instance;

  static const _prefsKey = 'offline_folders';

  /// Stands for the favorites outside any folder.
  static const unsorted = '';

  static const _debounce = Duration(seconds: 2);

  final LibraryStore _store;
  final LibraryStorage _storage;
  final Directory _dir;
  final http.Client Function() _client;

  final Set<String> _folders = {};
  final Set<String> _present = {};
  Map<String, String> _byUrl = const {};
  Timer? _timer;
  PostExport? _running;
  Future<void>? _busy;
  bool _again = false;
  bool _disposed = false;

  final status = ValueNotifier(const OfflineStatus());

  /// Opens the offline library of [store] and starts keeping it complete.
  /// [directory] and [client] are for tests.
  static Future<OfflineLibrary?> start(
    LibraryStore store, {
    Directory? directory,
    http.Client Function()? client,
  }) async {
    if (kIsWeb) return null;
    final dir =
        directory ??
        Directory(
          '${(await getApplicationSupportDirectory()).path}'
          '${Platform.pathSeparator}offline',
        );
    final lib = OfflineLibrary._(
      store,
      store.storage,
      dir,
      client ?? http.Client.new,
    );
    lib._folders.addAll(lib._readFolders());
    await lib._scan();
    store.addListener(lib._schedule);
    instance = lib;
    await lib.refresh();
    return lib;
  }

  // ---------- which folders ----------

  List<String> _readFolders() {
    try {
      final raw = _storage.read(_prefsKey);
      return raw == null
          ? const []
          : [for (final id in jsonDecode(raw) as List) '$id'];
    } catch (e) {
      debugPrint('SagittBrowser: could not read offline folders: $e');
      return const [];
    }
  }

  /// Whether [folderId] (null = unsorted favorites) is kept offline.
  bool isOffline(String? folderId) => _folders.contains(folderId ?? unsorted);

  bool get anyOffline => _folders.isNotEmpty;

  void setOffline(String? folderId, bool on) {
    final id = folderId ?? unsorted;
    final changed = on ? _folders.add(id) : _folders.remove(id);
    if (!changed) return;
    _storage.write(_prefsKey, jsonEncode(_folders.toList()));
    notifyListeners();
    refresh();
  }

  /// Posts of [folderId] that are fully on disk, and how many it has.
  ({int saved, int total}) countIn(String? folderId) {
    final posts = [for (final f in _store.favoritesIn(folderId)) f.post];
    return (
      saved: posts.where((p) => _present.contains(fileName(p))).length,
      total: posts.length,
    );
  }

  // ---------- local files ----------

  /// The downloaded file for [url] (a post's file, sample or preview), or
  /// null when it is not kept offline or not downloaded yet.
  File? localFor(String url) {
    if (url.isEmpty) return null;
    final name = _byUrl[url];
    if (name == null || !_present.contains(name)) return null;
    return File(_path(name));
  }

  /// Bytes taken by the downloaded files.
  Future<int> bytesUsed() async {
    var total = 0;
    try {
      if (!await _dir.exists()) return 0;
      await for (final f in _dir.list()) {
        if (f is File) total += await f.length();
      }
    } catch (e) {
      debugPrint('SagittBrowser: could not measure offline files: $e');
    }
    return total;
  }

  /// Stops keeping anything offline and deletes every downloaded file.
  Future<void> clear() async {
    _folders.clear();
    await _storage.write(_prefsKey, '[]');
    _running?.cancel();
    try {
      if (await _dir.exists()) await _dir.delete(recursive: true);
    } catch (e) {
      debugPrint('SagittBrowser: could not delete offline files: $e');
    }
    _present.clear();
    _byUrl = const {};
    status.value = const OfflineStatus();
    notifyListeners();
  }

  // ---------- naming ----------

  /// The file kept for [p]: the playable video for videos (ugoira zips
  /// can't be played), else the original, else the sample.
  static String fileUrl(Post p) =>
      p.playableVideoUrl ?? (p.fileUrl.isNotEmpty ? p.fileUrl : p.sampleUrl);

  static String fileName(Post p) => _name(p, fileUrl(p), '');

  static String previewName(Post p) => _name(p, p.previewUrl, '.preview');

  static String _name(Post p, String url, String suffix) {
    final ext =
        RegExp(r'\.([a-zA-Z0-9]{2,5})$')
            .firstMatch(Uri.tryParse(url)?.path ?? '')
            ?.group(1)
            ?.toLowerCase() ??
        'bin';
    final source = p.sourceId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return '${source}_${p.id}$suffix.$ext';
  }

  String _path(String name) => '${_dir.path}${Platform.pathSeparator}$name';

  // ---------- keeping it complete ----------

  List<Post> get _wantedPosts => [
    for (final f in _store.favorites)
      if (_folders.contains(f.folderId ?? unsorted)) f.post,
  ];

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(_debounce, refresh);
  }

  /// Downloads what the offline folders miss and deletes what they no
  /// longer hold. A call during a pass runs another pass after it.
  Future<void> refresh() {
    if (_disposed) return Future.value();
    final busy = _busy;
    if (busy != null) {
      _again = true;
      return busy;
    }
    return _busy = () async {
      try {
        do {
          _again = false;
          await _pass();
        } while (_again && !_disposed);
      } finally {
        _busy = null;
      }
    }();
  }

  Future<void> _pass() async {
    final posts = _wantedPosts;
    final byUrl = <String, String>{};
    final wanted = <String>{};
    for (final p in posts) {
      final name = fileName(p);
      wanted.add(name);
      for (final url in [fileUrl(p), p.fileUrl, if (!p.isVideo) p.sampleUrl]) {
        if (url.isNotEmpty) byUrl.putIfAbsent(url, () => name);
      }
      if (p.previewUrl.isNotEmpty) {
        final preview = previewName(p);
        wanted.add(preview);
        byUrl[p.previewUrl] = preview;
      }
    }
    _byUrl = byUrl;

    // What no folder holds any more.
    for (final name in _present.difference(wanted).toList()) {
      try {
        await File(_path(name)).delete();
      } catch (e) {
        debugPrint('SagittBrowser: could not delete offline $name: $e');
      }
      _present.remove(name);
    }

    final missingPreviews = [
      for (final p in posts)
        if (p.previewUrl.isNotEmpty && !_present.contains(previewName(p))) p,
    ];
    final missingFiles = [
      for (final p in posts)
        if (fileUrl(p).isNotEmpty && !_present.contains(fileName(p))) p,
    ];
    var failed = 0;
    String? error;
    void publish({required bool downloading}) {
      status.value = OfflineStatus(
        wanted: wanted.length,
        present: _present.length,
        downloading: downloading,
        failed: failed,
        error: error,
      );
    }

    publish(downloading: missingPreviews.isNotEmpty || missingFiles.isNotEmpty);
    notifyListeners();
    if (missingPreviews.isEmpty && missingFiles.isEmpty) return;
    try {
      await _dir.create(recursive: true);
    } catch (e) {
      error = '$e';
      publish(downloading: false);
      return;
    }

    // Previews first: the grid works offline long before the originals
    // are in.
    for (final (list, urlOf, nameOf) in [
      (missingPreviews, (Post p) => p.previewUrl, previewName),
      (missingFiles, fileUrl, fileName),
    ]) {
      if (list.isEmpty || _disposed) continue;
      final export = PostExport(
        posts: list,
        target: DirectoryExportTarget(_dir),
        client: _client(),
        urlOf: urlOf,
        nameOf: nameOf,
      );
      _running = export;
      final names = [for (final p in list) nameOf(p)];
      void onProgress() {
        final p = export.progress.value;
        failed = p.failed;
        error ??= p.firstError;
      }

      export.progress.addListener(onProgress);
      await export.run();
      export.progress.removeListener(onProgress);
      _running = null;
      // Count what really landed on disk.
      for (final name in names) {
        if (await _exists(name)) _present.add(name);
      }
      publish(downloading: true);
      notifyListeners();
    }
    publish(downloading: false);
    notifyListeners();
  }

  Future<bool> _exists(String name) async {
    try {
      final f = File(_path(name));
      return await f.exists() && await f.length() > 0;
    } catch (_) {
      return false;
    }
  }

  /// Reads which files are on disk; leftovers of broken downloads go.
  Future<void> _scan() async {
    try {
      if (!await _dir.exists()) return;
      await for (final f in _dir.list()) {
        if (f is! File) continue;
        final name = f.uri.pathSegments.last;
        if (name.endsWith('.part') || await f.length() == 0) {
          await f.delete();
        } else {
          _present.add(name);
        }
      }
    } catch (e) {
      debugPrint('SagittBrowser: could not read offline files: $e');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _running?.cancel();
    _store.removeListener(_schedule);
    if (identical(instance, this)) instance = null;
    status.dispose();
    super.dispose();
  }
}
