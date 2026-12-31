import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' show ImageFilter;

import 'package:fc_native_video_thumbnail/fc_native_video_thumbnail.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:path_provider/path_provider.dart';

import '../../sagittarix_core.dart';
import '../../toys.dart';
import 'webdav.dart';

// The Library shared by the Sagittarix apps: a local, TikTok-style media
// feed over the user's folders, servers and shared collections. The app tells it
// where its settings live and lends it a few things through [libraryHost].

/// The app's Library settings. Field names match the apps' own data, so an
/// app converts with a plain copy.
class LibrarySettings {
  const LibrarySettings({
    this.libraryFolders = const [],
    this.libraryFavorites = const [],
    this.libraryMuted = false,
    this.libraryKind = 'all',
    this.libraryMinVideos = 0,
    this.libraryAutoSeconds = 0,
    this.funscriptSync = false,
  });

  /// Local folders, WebDAV addresses and shared collection refs.
  final List<String> libraryFolders;
  final List<String> libraryFavorites;
  final bool libraryMuted;

  /// 'all', 'videos', 'images' or 'favorites'.
  final String libraryKind;

  /// Videos mixed into every stretch of the feed (0 = no mixing).
  final int libraryMinVideos;

  /// Seconds an image stays before the feed moves on (0 = never).
  final int libraryAutoSeconds;

  /// Whether a video's funscript drives the toy.
  final bool funscriptSync;

  LibrarySettings copyWith({
    List<String>? libraryFolders,
    List<String>? libraryFavorites,
    bool? libraryMuted,
    String? libraryKind,
    int? libraryMinVideos,
    int? libraryAutoSeconds,
    bool? funscriptSync,
  }) => LibrarySettings(
    libraryFolders: libraryFolders ?? this.libraryFolders,
    libraryFavorites: libraryFavorites ?? this.libraryFavorites,
    libraryMuted: libraryMuted ?? this.libraryMuted,
    libraryKind: libraryKind ?? this.libraryKind,
    libraryMinVideos: libraryMinVideos ?? this.libraryMinVideos,
    libraryAutoSeconds: libraryAutoSeconds ?? this.libraryAutoSeconds,
    funscriptSync: funscriptSync ?? this.funscriptSync,
  );
}

/// What the Library needs from the app around it.
abstract class LibraryHost {
  /// The current settings, read fresh on every use.
  LibrarySettings get settings;

  /// The app's theme, for the full-screen feed.
  ThemeData theme();

  /// A picture from the app's active artwork set, by name.
  String? art(String name);

  /// The toy backend in use and the power cap (0–1, 0 = toys off).
  ToyHub get toys;
  double toyCap();

  /// Whether this is a desktop window, and its chrome for the feed's top bar.
  bool get desktop;
  Widget windowControls();
  Widget dragArea({required Widget child});
}

/// Set by the app at start-up.
late LibraryHost libraryHost;

/// A short notice with an Undo button that saves [before] again.
void _showUndo(
  BuildContext context,
  String message,
  LibrarySettings before,
  void Function(LibrarySettings) save,
) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 6),
        persist: false,
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            save(before);
            messenger
              ..hideCurrentSnackBar()
              ..showSnackBar(const SnackBar(content: Text('Undone.')));
          },
        ),
      ),
    );
}

// ---------------------------------------------------------------------------
// Library: a local, TikTok-style media feed.

const _videoExtensions = {'mp4', 'webm', 'mkv', 'mov', 'm4v', 'avi', 'wmv'};
const _imageExtensions = {'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp'};
const _libraryScanLimit = 60000;

class MediaItem {
  const MediaItem({required this.path, required this.isVideo, this.previewUrl});

  /// A local file, or an http(s) URL for items of a shared collection or a
  /// WebDAV server.
  final String path;
  final bool isVideo;

  /// Small image for grids (remote items only).
  final String? previewUrl;

  bool get isRemote =>
      path.startsWith('https://') || path.startsWith('http://');

  String get name {
    final last = path.split(RegExp(r'[\\/]')).last;
    if (!isRemote) return last;
    try {
      return Uri.decodeComponent(last);
    } catch (_) {
      return last; // not percent-encoded UTF-8
    }
  }

  /// The file at [path] when its [name] is a video or picture, else null.
  static MediaItem? of(String path, String name) {
    final dot = name.lastIndexOf('.');
    if (dot < 0) return null;
    final ext = name.substring(dot + 1).toLowerCase();
    final isVideo = _videoExtensions.contains(ext);
    return isVideo || _imageExtensions.contains(ext)
        ? MediaItem(path: path, isVideo: isVideo)
        : null;
  }
}

/// Anything the feed can pull media from. Folders today; online libraries
/// can implement this later without touching the feed.
abstract class _MediaSource {
  String get label;
  Future<List<MediaItem>> load();
}

class _FolderSource implements _MediaSource {
  const _FolderSource(this.path);

  final String path;

  @override
  String get label => path;

  @override
  Future<List<MediaItem>> load() async {
    final items = <MediaItem>[];
    final dir = Directory(path);
    if (!await dir.exists()) return items;
    await for (final entity
        in dir
            .list(recursive: true, followLinks: false)
            .handleError((Object _) {})) {
      if (entity is! File) continue;
      if (MediaItem.of(entity.path, entity.path) case final item?) {
        items.add(item);
      }
      if (items.length >= _libraryScanLimit) break;
    }
    return items;
  }
}

/// A collection another Sagittarix app shares (e.g. a SagittBrowser
/// favorites folder), stored among the Library sources as its
/// `sagittarix://owner/id` reference. Its items are online files.
class _SharedSource implements _MediaSource {
  const _SharedSource(this.ref);

  final String ref;

  @override
  String get label => _sharedCollections[ref]?.name ?? ref;

  @override
  Future<List<MediaItem>> load() async {
    SharedCollection? collection;
    try {
      collection = await SharedCollections.byRef(ref);
    } catch (_) {
      collection = null; // database unavailable: treat as not shared
    }
    if (collection == null) {
      _sharedCollections.remove(ref);
      return const [];
    }
    _sharedCollections[ref] = collection;
    return [
      for (final item in collection.items)
        if (item.url.isNotEmpty)
          MediaItem(
            path: item.url,
            isVideo: item.isVideo,
            previewUrl: item.previewUrl,
          ),
    ];
  }
}

/// A folder on a WebDAV server (NAS, computer), with its subfolders.
class _WebDavSource implements _MediaSource {
  const _WebDavSource(this.url);

  final String url;

  @override
  String get label => url;

  @override
  Future<List<MediaItem>> load() async {
    final items = <MediaItem>[];
    final folders = [Uri.parse(url)];
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    _unavailable.remove(url);
    try {
      await loadWebDavLogins();
      // shortcut: one folder at a time and 5000 at most (links can loop), list
      // several at once when a big server takes too long.
      for (var i = 0; i < folders.length && i < 5000; i++) {
        final List<WebDavEntry> entries;
        try {
          entries = await listWebDav(
            client,
            folders[i],
            headers: webDavHeaders('${folders[i]}'),
          );
        } on WebDavException {
          if (i == 0) rethrow;
          continue; // a closed subfolder: keep the rest
        }
        for (final entry in entries) {
          if (entry.isFolder) {
            folders.add(entry.url);
          } else if (MediaItem.of('${entry.url}', entry.name)
              case final item?) {
            items.add(item);
          }
        }
        if (items.length >= _libraryScanLimit) break;
      }
    } catch (_) {
      _unavailable.add(url);
    } finally {
      client.close(force: true);
    }
    return items;
  }
}

/// WebDAV sources whose last scan failed (for the sources list).
final _unavailable = <String>{};

/// The last snapshot of every shared source (names for the sources list).
final _sharedCollections = <String, SharedCollection>{};

_MediaSource _sourceFor(String entry) => isSharedCollectionRef(entry)
    ? _SharedSource(entry)
    : isWebDavSource(entry)
    ? _WebDavSource(entry)
    : _FolderSource(entry);

/// Scan results per folder, kept for the whole app session.
final _libraryCache = <String, List<MediaItem>>{};

/// Scans under way: a server can be slow, so callers share one scan.
final _libraryScans = <String, Future<List<MediaItem>>>{};

Future<List<MediaItem>> loadLibrary(
  List<String> folders, {
  bool rescan = false,
}) async {
  final all = <MediaItem>[];
  for (final folder in folders) {
    if (rescan || !_libraryCache.containsKey(folder)) {
      _libraryCache[folder] = await (_libraryScans[folder] ??=
          _sourceFor(folder).load().whenComplete(() {
            _libraryScans.remove(folder);
          }));
    }
    all.addAll(_libraryCache[folder]!);
  }
  return all;
}

/// Videos of [settings] already scanned (favourites first), for the Dom's
/// catalog. Folders the Library has not opened yet are scanned in the
/// background and show up next time.
List<MediaItem> libraryVideosForDom(LibrarySettings settings, {int max = 80}) {
  final videos = <MediaItem>[];
  for (final folder in settings.libraryFolders) {
    final items = _libraryCache[folder];
    if (items == null) {
      unawaited(loadLibrary([folder]).catchError((_) => <MediaItem>[]));
      continue;
    }
    videos.addAll(items.where((item) => item.isVideo));
  }
  final favorites = settings.libraryFavorites.toSet();
  videos.sort(
    (a, b) =>
        (favorites.contains(b.path) ? 1 : 0) -
        (favorites.contains(a.path) ? 1 : 0),
  );
  return videos.take(max).toList();
}

/// Opens the full-screen feed at [path] (a video the Dom ordered), with the
/// rest of the Library after it.
Future<void> openLibraryAt(
  BuildContext context,
  String path, {
  required LibrarySettings settings,
  required ValueChanged<LibrarySettings> onSave,
}) async {
  var items = <MediaItem>[];
  try {
    items = await loadLibrary(settings.libraryFolders);
  } catch (_) {
    // The ordered video still plays on its own.
  }
  var start = items.indexWhere((item) => item.path == path);
  if (start < 0) {
    items = [MediaItem(path: path, isVideo: true), ...items];
    start = 0;
  }
  if (!context.mounted) return;
  await Navigator.of(context).push(
    PageRouteBuilder<void>(
      transitionDuration: sagittarixMs(260),
      pageBuilder: (_, _, _) => Theme(
        data: libraryHost.theme(),
        child: _LibraryFeedPage(items: items, start: start, onSave: onSave),
      ),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );
}

List<MediaItem> _filterLibrary(
  List<MediaItem> items,
  LibrarySettings data, {
  int seed = 0,
}) {
  final favorites = data.libraryFavorites.toSet();
  final filtered = [
    for (final item in items)
      if (switch (data.libraryKind) {
        'videos' => item.isVideo,
        'images' => !item.isVideo,
        'favorites' => favorites.contains(item.path),
        _ => true,
      })
        item,
  ];
  final mixed = data.libraryKind == 'all' || data.libraryKind == 'favorites';
  return mixed && data.libraryMinVideos > 0
      ? _mixVideos(filtered, data.libraryMinVideos, Random(seed))
      : filtered;
}

/// Reorders an already shuffled list so every block of 10 holds at least
/// [minVideos] videos (while any are left); the other slots keep the natural
/// order, so they can be videos too. Same [random] seed → same result.
List<MediaItem> _mixVideos(
  List<MediaItem> items,
  int minVideos,
  Random random,
) {
  final videos = [
    for (final item in items)
      if (item.isVideo) item,
  ];
  final order = [...items];
  final used = <MediaItem>{};
  var nextVideo = 0, nextAny = 0;
  final result = <MediaItem>[];
  while (result.length < items.length) {
    final size = min(10, items.length - result.length);
    final block = <MediaItem>[];
    // Guaranteed videos first…
    while (block.length < min(minVideos, size) && nextVideo < videos.length) {
      final video = videos[nextVideo++];
      if (used.add(video)) block.add(video);
    }
    // …then whatever comes next in the shuffled list.
    while (block.length < size && nextAny < order.length) {
      final item = order[nextAny++];
      if (used.add(item)) block.add(item);
    }
    block.shuffle(random);
    result.addAll(block);
  }
  return result;
}

class LibraryView extends StatefulWidget {
  const LibraryView({
    super.key,
    required this.data,
    required this.onSave,
    required this.onNotify,
  });

  final LibrarySettings data;
  final ValueChanged<LibrarySettings> onSave;
  final ValueChanged<String> onNotify;

  @override
  State<LibraryView> createState() => _LibraryViewState();
}

/// The Library's main call to action: a full-width, glowing button.
class _OpenFeedButton extends StatelessWidget {
  const _OpenFeedButton({
    required this.count,
    required this.kind,
    required this.onPressed,
  });

  final int count;
  final String kind;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final what = switch (kind) {
      'videos' => count == 1 ? 'video' : 'videos',
      'images' => count == 1 ? 'picture' : 'pictures',
      'favorites' => count == 1 ? 'favourite' : 'favourites',
      _ => count == 1 ? 'file' : 'files',
    };
    return Pulse(
      radius: 22,
      child: SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 22),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.play_circle_fill_rounded, size: 42),
              const SizedBox(width: 16),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Open feed',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        letterSpacing: .3,
                      ),
                    ),
                    Text(
                      '$count $what · random order',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LibraryViewState extends State<LibraryView> {
  List<MediaItem>? _items;
  int _mixSeed = Random().nextInt(1 << 30);
  late final _autoSeconds = TextEditingController(
    text: widget.data.libraryAutoSeconds > 0
        ? '${widget.data.libraryAutoSeconds}'
        : '',
  );

  @override
  void dispose() {
    _autoSeconds.dispose();
    super.dispose();
  }

  bool _scanning = false;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  @override
  void didUpdateWidget(covariant LibraryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data.libraryFolders.join('|') !=
        widget.data.libraryFolders.join('|')) {
      _scan();
    }
  }

  Future<void> _scan({bool rescan = false}) async {
    if (!libraryHost.desktop && kIsWeb) return;
    setState(() => _scanning = true);
    final items = await loadLibrary(widget.data.libraryFolders, rescan: rescan);
    if (mounted) {
      setState(() {
        // Always random; reshuffled per scan and per tab, stable otherwise
        // so tiles don't jump around on every rebuild.
        _items = [...items]..shuffle();
        _mixSeed = Random().nextInt(1 << 30);
        _scanning = false;
      });
    }
  }

  /// False, with a notice, when Android will not show us the files.
  Future<bool> _mediaAllowed() async {
    if (await requestMediaAccess()) return true;
    widget.onNotify(
      'No access to photos and videos. Allow all of them in the system '
      'settings, then try again.',
    );
    return false;
  }

  Future<void> _addFolder() async {
    if (!await _mediaAllowed()) return;
    try {
      // ignore: deprecated_member_use
      final path = await FilePicker.getDirectoryPath(
        dialogTitle: 'Choose a folder with videos and pictures',
      );
      if (path == null) return;
      final current = libraryHost.settings;
      if (current.libraryFolders.contains(path)) return;
      widget.onSave(
        current.copyWith(libraryFolders: [...current.libraryFolders, path]),
      );
    } on PlatformException catch (error) {
      widget.onNotify('Could not open the folder picker: $error');
    }
  }

  /// Adds a collection another Sagittarix app shares (e.g. a SagittBrowser
  /// favorites folder) as a Library source.
  Future<void> _addShared() async {
    List<SharedCollection> all;
    try {
      all = await SharedCollections.list();
    } catch (error) {
      widget.onNotify('Could not read shared collections: $error');
      return;
    }
    if (!mounted) return;
    final current = libraryHost.settings.libraryFolders;
    final available = [
      for (final c in all)
        if (!current.contains(c.ref)) c,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final picked = await showDialog<SharedCollection>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add from Sagittarix apps'),
        content: SizedBox(
          width: 440,
          child: available.isEmpty
              ? Text(
                  all.isEmpty
                      ? 'Nothing is shared yet. In sagitt.browser open a '
                            'favorites folder, then ⋮ → Share with sagitt.puppy.'
                      : 'Every shared collection is already a source.',
                  style: const TextStyle(color: SagittarixColors.muted),
                )
              : ListView(
                  shrinkWrap: true,
                  children: [
                    for (final c in available)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: SizedBox.square(
                            dimension: 48,
                            child: c.coverUrl == null
                                ? const Icon(Icons.collections_rounded)
                                : Image.network(
                                    c.coverUrl!,
                                    fit: BoxFit.cover,
                                    cacheWidth: 120,
                                    errorBuilder: (_, _, _) =>
                                        const Icon(Icons.collections_rounded),
                                  ),
                          ),
                        ),
                        title: Text(c.name),
                        subtitle: Text(
                          '${c.items.length} files · from ${c.ownerName}'
                          '${c.description.isEmpty ? '' : ' · ${c.description}'}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () => Navigator.of(context).pop(c),
                      ),
                  ],
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
    if (picked == null) return;
    _sharedCollections[picked.ref] = picked;
    final data = libraryHost.settings;
    if (data.libraryFolders.contains(picked.ref)) return;
    widget.onSave(
      data.copyWith(libraryFolders: [...data.libraryFolders, picked.ref]),
    );
  }

  /// Adds a WebDAV folder, or signs in again to one that is already listed.
  Future<void> _addServer() async {
    final url = await showDialog<String>(
      context: context,
      builder: (_) => const _AddServerDialog(),
    );
    if (url == null || !mounted) return;
    _libraryCache.remove(url);
    final current = libraryHost.settings;
    if (current.libraryFolders.contains(url)) return _scan();
    widget.onSave(
      current.copyWith(libraryFolders: [...current.libraryFolders, url]),
    );
  }

  void _openFeed(List<MediaItem> items, {int start = 0}) {
    if (items.isEmpty) {
      widget.onNotify('Nothing to show with these filters.');
      return;
    }
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: sagittarixMs(260),
        pageBuilder: (_, _, _) => Theme(
          data: libraryHost.theme(),
          child: _LibraryFeedPage(
            items: items,
            start: start,
            onSave: widget.onSave,
          ),
        ),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final items = _items ?? const <MediaItem>[];
    final videos = items.where((item) => item.isVideo).length;
    final visible = _filterLibrary(items, data, seed: _mixSeed);
    final favorites = data.libraryFavorites.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageIntro(
          eyebrow: 'YOUR LOCAL MEDIA',
          title: 'Library',
          description:
              'Scroll your own folders of videos and pictures like a feed. '
              'Nothing is uploaded; files are read straight from this device.',
        ),
        const SizedBox(height: 22),
        _OpenFeedButton(
          count: visible.length,
          kind: data.libraryKind,
          onPressed: _scanning || visible.isEmpty
              ? null
              : () => _openFeed(visible),
        ),
        const SizedBox(height: 22),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: sagittarixGlass(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Sources',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(width: 24),
                      if (_scanning)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else if (data.libraryFolders.isNotEmpty)
                        TextButton(
                          onPressed: () async {
                            if (data.libraryFolders.any(
                              (entry) => _sourceFor(entry) is _FolderSource,
                            )) {
                              await _mediaAllowed();
                            }
                            await _scan(rescan: true);
                          },
                          child: const Text('Rescan'),
                        ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _addShared,
                        icon: const Icon(Icons.hub_rounded, size: 18),
                        label: const Text('Add from apps'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _addServer,
                        icon: const Icon(Icons.dns_rounded, size: 18),
                        label: const Text('Add server'),
                      ),
                      FilledButton(
                        onPressed: _addFolder,
                        child: const Text('Add folder'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (data.libraryFolders.isEmpty)
                const Text(
                  'Add a folder with videos (MP4, WEBM, MKV, MOV…) or pictures '
                  '(JPG, PNG, GIF, WEBP). Subfolders are included.',
                  style: TextStyle(color: SagittarixColors.muted),
                )
              else
                for (final folder in data.libraryFolders)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        Icon(
                          isSharedCollectionRef(folder)
                              ? Icons.hub_rounded
                              : isWebDavSource(folder)
                              ? Icons.dns_rounded
                              : Icons.folder_rounded,
                          color: accentLight(sagittarixAccent),
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: isSharedCollectionRef(folder)
                              ? Text.rich(
                                  TextSpan(
                                    text:
                                        _sharedCollections[folder]?.name ??
                                        'Shared collection',
                                    children: [
                                      TextSpan(
                                        text: _sharedCollections[folder] == null
                                            ? (_libraryCache[folder] == null
                                                  ? ''
                                                  : '  · no longer shared')
                                            : '  · from '
                                                  '${_sharedCollections[folder]!.ownerName}',
                                        style: const TextStyle(
                                          color: SagittarixColors.muted,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                )
                              : Text(
                                  folder,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                        ),
                        Text(
                          _libraryCache[folder] == null
                              ? '…'
                              : _unavailable.contains(folder)
                              ? 'unavailable'
                              : '${_libraryCache[folder]!.length} files',
                          style: const TextStyle(
                            color: SagittarixColors.muted,
                            fontSize: 12,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Remove source',
                          onPressed: () {
                            final current = libraryHost.settings;
                            final login = webDavLogin(folder);
                            unawaited(setWebDavLogin(folder, null));
                            widget.onSave(
                              current.copyWith(
                                libraryFolders: [
                                  for (final f in current.libraryFolders)
                                    if (f != folder) f,
                                ],
                              ),
                            );
                            _showUndo(context, 'Source removed.', current, (
                              before,
                            ) {
                              unawaited(setWebDavLogin(folder, login));
                              widget.onSave(before);
                            });
                          },
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                      ],
                    ),
                  ),
              const SizedBox(height: 4),
              const Text(
                'Add from apps: folders other Sagittarix apps share, e.g. a '
                'sagitt.browser favorites folder (streamed online). Rescan '
                'picks up their changes.',
                style: TextStyle(color: SagittarixColors.muted, fontSize: 12),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            PillTabs<String>(
              value: data.libraryKind,
              options: {
                'all': 'All (${items.length})',
                'videos': 'Videos ($videos)',
                'images': 'Pictures (${items.length - videos})',
                'favorites': 'Favourites ($favorites)',
              },
              onChanged: (value) {
                setState(() {
                  _items?.shuffle();
                  _mixSeed = Random().nextInt(1 << 30);
                });
                widget.onSave(
                  libraryHost.settings.copyWith(libraryKind: value),
                );
              },
            ),
            if (data.libraryKind == 'all' || data.libraryKind == 'favorites')
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.movie_rounded,
                    color: SagittarixColors.muted,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  // Shrinks on narrow phones instead of overflowing.
                  Flexible(
                    child: SizedBox(
                      width: 230,
                      child: GlassDropdown<int>(
                        expanded: true,
                        value: data.libraryMinVideos,
                        items: {
                          0: 'Natural mix',
                          for (var n = 1; n <= 9; n++)
                            n: 'At least $n video${n == 1 ? '' : 's'} in 10',
                        },
                        onChanged: (value) => widget.onSave(
                          libraryHost.settings.copyWith(
                            libraryMinVideos: value,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            Tooltip(
              message:
                  'Pictures change after this many seconds; videos move on '
                  'when they end. Leave empty for manual scrolling.',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.timer_rounded,
                    color: SagittarixColors.muted,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Auto-next',
                    style: TextStyle(color: SagittarixColors.muted),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 92,
                    child: TextField(
                      controller: _autoSeconds,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(4),
                      ],
                      decoration: const InputDecoration(
                        isDense: true,
                        hintText: 'off',
                        suffixText: 's',
                      ),
                      onChanged: (text) => widget.onSave(
                        libraryHost.settings.copyWith(
                          libraryAutoSeconds: (int.tryParse(text) ?? 0).clamp(
                            0,
                            3600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (visible.isEmpty && !_scanning && data.libraryFolders.isNotEmpty)
          GlassSurface(
            child: Row(
              children: [
                Icon(
                  data.libraryKind == 'favorites'
                      ? Icons.favorite_border_rounded
                      : Icons.perm_media_outlined,
                  color: SagittarixColors.muted,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(switch (data.libraryKind) {
                    'favorites' =>
                      'No favourites yet. Tap the heart on a tile, '
                          'right-click it, or press F in the feed.',
                    'videos' => 'No videos found in your folders.',
                    'images' => 'No pictures found in your folders.',
                    _ =>
                      'No videos or pictures found in these folders. '
                          'Try Rescan or add another folder.',
                  }, style: const TextStyle(color: SagittarixColors.muted)),
                ),
              ],
            ),
          ),
        if (visible.isNotEmpty)
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = 10.0;
              final cols = ((constraints.maxWidth + gap) / (170 + gap))
                  .floor()
                  .clamp(2, 10);
              final width = (constraints.maxWidth - gap * (cols - 1)) / cols;
              final preview = visible.take(cols * 3).toList();
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final (i, item) in preview.indexed)
                    SizedBox(
                      width: width,
                      height: width * 16 / 9,
                      child: _LibraryThumb(
                        item: item,
                        favorite: data.libraryFavorites.contains(item.path),
                        onTap: () => _openFeed(visible, start: i),
                        onToggleFavorite: () {
                          final current = libraryHost.settings;
                          final favorites = [...current.libraryFavorites];
                          if (!favorites.remove(item.path)) {
                            favorites.add(item.path);
                          }
                          widget.onSave(
                            current.copyWith(libraryFavorites: favorites),
                          );
                        },
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}

/// Asks for a WebDAV folder and signs in to it. Pops its address once the
/// server has answered, so a typo never becomes an empty source.
class _AddServerDialog extends StatefulWidget {
  const _AddServerDialog();

  @override
  State<_AddServerDialog> createState() => _AddServerDialogState();
}

class _AddServerDialogState extends State<_AddServerDialog> {
  final _address = TextEditingController();
  final _user = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _address.dispose();
    _user.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (_busy) return;
    final base = webDavBase(_address.text);
    if (base == null) {
      setState(() => _error = 'Start the address with http:// or https://.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final user = _user.text.trim();
    final login = user.isEmpty ? null : webDavAuth(user, _password.text);
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      await listWebDav(
        client,
        base,
        headers: login == null ? null : {'Authorization': login},
      );
      if (!mounted) return; // cancelled meanwhile: keep nothing
      await setWebDavLogin('$base', login);
      if (mounted) Navigator.of(context).pop('$base');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error is WebDavException
            ? error.message
            : 'Could not reach the server.\n$error';
      });
    } finally {
      client.close(force: true);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Add a server'),
    content: SizedBox(
      width: 440,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'A WebDAV folder on your NAS or computer. Files are streamed, '
              'not copied. Use https:// outside your home network: with '
              'http:// the password travels unprotected.',
              style: TextStyle(color: SagittarixColors.muted),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _address,
              autofocus: true,
              autocorrect: false,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Address',
                hintText: 'http://192.168.1.20:5005/videos',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _user,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'User name (empty = no login)',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password'),
              onSubmitted: (_) => _connect(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: Color(0xFFFF8FA0))),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _busy ? null : _connect,
        child: Text(_busy ? 'Connecting…' : 'Connect'),
      ),
    ],
  );
}

/// Video thumbnails for Library tiles from the OS thumbnailer (Windows Shell
/// thumbnail cache / Android MediaMetadataRetriever), cached on disk keyed by
/// path, size and mtime. Files the OS can't handle get the static artwork.
class _VideoThumbs {
  static final _memo = <String, Future<File?>>{};
  static final _native = FcNativeVideoThumbnail();
  static Future<void> _queue = Future.value();
  static Directory? _dir;

  static Future<File?> of(String path) => _memo[path] ??= _load(path);

  static Future<File?> _load(String path) async {
    try {
      final stat = await File(path).stat();
      final dir = _dir ??= Directory(
        '${(await getApplicationSupportDirectory()).path}'
        '${Platform.pathSeparator}video_thumbs',
      );
      await dir.create(recursive: true);
      final key = _hash(
        '$path|${stat.size}|${stat.modified.millisecondsSinceEpoch}',
      );
      final thumb = File('${dir.path}${Platform.pathSeparator}$key.jpg');
      final failed = File('${dir.path}${Platform.pathSeparator}$key.none');
      if (await thumb.exists()) return thumb;
      if (await failed.exists()) return null;
      // One request at a time keeps the OS decoder from being flooded.
      final done = Completer<File?>();
      _queue = _queue
          .then((_) async {
            var ok = false;
            try {
              // Windows Shell rejects forward slashes in paths.
              String native(String p) =>
                  Platform.isWindows ? p.replaceAll('/', r'\') : p;
              ok = await _native.saveThumbnailToFile(
                srcFile: native(path),
                destFile: native(thumb.path),
                width: 360,
                height: 640,
                quality: 82,
              );
            } catch (_) {}
            if (ok && await thumb.exists()) {
              done.complete(thumb);
            } else {
              await failed.writeAsString('');
              done.complete(null);
            }
          })
          .catchError((Object _) {
            if (!done.isCompleted) done.complete(null);
          });
      return await done.future;
    } catch (_) {
      return null;
    }
  }

  static String _hash(String text) {
    // FNV-1a 64. Built from halves and left to wrap, because 64-bit
    // literals do not compile for web; native results are unchanged.
    var h = (0xcbf29ce4 << 32) | 0x84222325;
    for (final unit in text.codeUnits) {
      h ^= unit;
      h *= 0x100000001b3;
    }
    return h.toUnsigned(64).toRadixString(16);
  }
}

class _VideoThumbImage extends StatelessWidget {
  const _VideoThumbImage({required this.path});

  final String path;

  /// Static artwork for videos without a system thumbnail.
  static Widget _fallback() {
    final art = libraryHost.art('card_library');
    if (art == null) return const CustomPaint(painter: StripePainter());
    return ColorFiltered(
      colorFilter: const ColorFilter.mode(Color(0x66000000), BlendMode.darken),
      child: Image.asset(art, fit: BoxFit.cover, cacheWidth: 360),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<File?>(
    future: _VideoThumbs.of(path),
    builder: (context, snap) {
      final file = snap.data;
      if (file == null) {
        return snap.connectionState == ConnectionState.done
            ? _fallback()
            : const CustomPaint(painter: StripePainter());
      }
      return Image.file(
        file,
        fit: BoxFit.cover,
        cacheWidth: 360,
        errorBuilder: (_, _, _) => _fallback(),
      );
    },
  );
}

class _LibraryThumb extends StatelessWidget {
  const _LibraryThumb({
    required this.item,
    required this.favorite,
    required this.onTap,
    required this.onToggleFavorite,
  });

  final MediaItem item;
  final bool favorite;
  final VoidCallback onTap;

  /// Heart button, right-click or long-press.
  final VoidCallback onToggleFavorite;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: InkWell(
      onTap: onTap,
      onLongPress: onToggleFavorite,
      onSecondaryTap: onToggleFavorite,
      borderRadius: BorderRadius.circular(16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (item.isRemote && item.isVideo && item.previewUrl == null)
              // Asking for the video itself would download all of it.
              _VideoThumbImage._fallback()
            else if (item.isRemote)
              Image.network(
                item.previewUrl ?? item.path,
                headers: webDavHeaders(item.previewUrl ?? item.path),
                fit: BoxFit.cover,
                cacheWidth: 360,
                errorBuilder: (_, _, _) =>
                    const CustomPaint(painter: StripePainter()),
              )
            else if (item.isVideo)
              _VideoThumbImage(path: item.path)
            else
              Image.file(
                File(item.path),
                fit: BoxFit.cover,
                cacheWidth: 360,
                errorBuilder: (_, _, _) =>
                    const CustomPaint(painter: StripePainter()),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: SagittarixColors.glassBorder),
                borderRadius: BorderRadius.circular(16),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x00000000), Color(0xAA000000)],
                  stops: [.6, 1],
                ),
              ),
            ),
            if (item.isVideo)
              Center(
                child: Icon(
                  Icons.play_circle_fill_rounded,
                  size: 44,
                  color: sagittarixAccent,
                ),
              ),
            Positioned(
              left: 10,
              right: 10,
              bottom: 8,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: SagittarixColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              top: 4,
              right: 4,
              child: IconButton(
                tooltip: favorite
                    ? 'Remove from favourites'
                    : 'Add to favourites',
                visualDensity: VisualDensity.compact,
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0x66000000),
                ),
                onPressed: onToggleFavorite,
                icon: Icon(
                  favorite
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  size: 18,
                  color: favorite
                      ? accentLight(sagittarixAccent)
                      : Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _LibraryFeedPage extends StatefulWidget {
  const _LibraryFeedPage({
    required this.items,
    required this.start,
    required this.onSave,
  });

  final List<MediaItem> items;
  final int start;
  final ValueChanged<LibrarySettings> onSave;

  @override
  State<_LibraryFeedPage> createState() => _LibraryFeedPageState();
}

class _LibraryFeedPageState extends State<_LibraryFeedPage>
    with SingleTickerProviderStateMixin {
  late final PageController _pages = PageController(initialPage: widget.start);
  final int _autoSeconds = libraryHost.settings.libraryAutoSeconds;

  /// ←/→ skips in the active video (listened to by the active tile).
  final _seekBy = ValueNotifier<(int, int)>((0, 0));
  void _skip(int seconds) => _seekBy.value = (_seekBy.value.$1 + 1, seconds);

  /// Picture countdown for auto-advance (drives the progress bar too).
  late final AnimationController _autoTimer =
      AnimationController(
        vsync: this,
        duration: Duration(seconds: max(1, _autoSeconds)),
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) _go(1);
      });

  @override
  void initState() {
    super.initState();
    ToySafety.signal.addListener(_onSafeStop);
    _armAuto(restart: true);
  }

  void _onSafeStop() {
    if (_paused) return;
    setState(() => _paused = true);
    _armAuto();
  }

  /// (Re)starts or pauses the picture countdown for the current item.
  void _armAuto({bool restart = false}) {
    if (_autoSeconds <= 0 || widget.items[_index].isVideo) {
      _autoTimer.stop();
      _autoTimer.value = 0;
      return;
    }
    if (restart) _autoTimer.value = 0;
    _paused ? _autoTimer.stop() : _autoTimer.forward();
  }

  void _togglePause() {
    setState(() => _paused = !_paused);
    _armAuto();
  }

  late int _index = widget.start;
  late bool _isMuted = libraryHost.settings.libraryMuted;
  late final Set<String> _favorites = libraryHost.settings.libraryFavorites
      .toSet();
  final _focus = FocusNode();
  DateTime _lastWheel = DateTime.fromMillisecondsSinceEpoch(0);
  int _heartBurst = 0;
  bool _paused = false;

  @override
  void dispose() {
    ToySafety.signal.removeListener(_onSafeStop);
    _autoTimer.dispose();
    _seekBy.dispose();
    _pages.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _go(int delta) {
    final next = (_index + delta).clamp(0, widget.items.length - 1);
    if (next == _index) return;
    // With animations off the duration is zero, which animateToPage rejects.
    final duration = sagittarixMs(320);
    duration == Duration.zero
        ? _pages.jumpToPage(next)
        : _pages.animateToPage(
            next,
            duration: duration,
            curve: Curves.easeOutCubic,
          );
  }

  void _toggleFavorite({bool burst = false}) {
    final path = widget.items[_index].path;
    setState(() {
      if (_favorites.contains(path) && !burst) {
        _favorites.remove(path);
      } else {
        _favorites.add(path);
        _heartBurst++;
      }
    });
    widget.onSave(
      libraryHost.settings.copyWith(libraryFavorites: _favorites.toList()),
    );
  }

  void _toggleMute() {
    setState(() => _isMuted = !_isMuted);
    widget.onSave(libraryHost.settings.copyWith(libraryMuted: _isMuted));
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.items[_index];
    final favorite = _favorites.contains(item.path);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowDown): () => _go(1),
        const SingleActivator(LogicalKeyboardKey.pageDown): () => _go(1),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () => _go(-1),
        const SingleActivator(LogicalKeyboardKey.pageUp): () => _go(-1),
        const SingleActivator(LogicalKeyboardKey.space): _togglePause,
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _skip(10),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _skip(-10),
        const SingleActivator(LogicalKeyboardKey.keyM): _toggleMute,
        const SingleActivator(LogicalKeyboardKey.keyF): _toggleFavorite,
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).maybePop(),
      },
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Listener(
            onPointerSignal: (event) {
              if (event is! PointerScrollEvent) return;
              final now = DateTime.now();
              if (now.difference(_lastWheel).inMilliseconds < 350) return;
              _lastWheel = now;
              _go(event.scrollDelta.dy > 0 ? 1 : -1);
            },
            child: Stack(
              children: [
                PageView.builder(
                  controller: _pages,
                  scrollDirection: Axis.vertical,
                  physics: libraryHost.desktop
                      ? const NeverScrollableScrollPhysics()
                      : const PageScrollPhysics(),
                  itemCount: widget.items.length,
                  onPageChanged: (value) {
                    setState(() {
                      _index = value;
                      _paused = false;
                    });
                    _armAuto(restart: true);
                  },
                  itemBuilder: (context, i) => GestureDetector(
                    onTap: _togglePause,
                    onDoubleTap: () => _toggleFavorite(burst: true),
                    onVerticalDragEnd: libraryHost.desktop
                        ? (details) {
                            final v = details.primaryVelocity ?? 0;
                            if (v.abs() > 200) _go(v < 0 ? 1 : -1);
                          }
                        : null,
                    child: FeedTile(
                      item: widget.items[i],
                      active: i == _index,
                      paused: i == _index && _paused,
                      muted: _isMuted,
                      autoAdvance: _autoSeconds > 0,
                      seekBy: _seekBy,
                      onFinished: () {
                        if (i == _index) _go(1);
                      },
                    ),
                  ),
                ),
                if (_autoSeconds > 0 && !item.isVideo)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: IgnorePointer(
                      child: AnimatedBuilder(
                        animation: _autoTimer,
                        builder: (context, _) => LinearProgressIndicator(
                          value: _autoTimer.value,
                          minHeight: 3,
                          backgroundColor: const Color(0x22FFFFFF),
                          color: sagittarixAccent,
                        ),
                      ),
                    ),
                  ),
                if (_paused && (item.isVideo || _autoSeconds > 0))
                  const IgnorePointer(
                    child: Center(
                      child: Icon(
                        Icons.play_arrow_rounded,
                        size: 96,
                        color: Color(0xCCFFFFFF),
                      ),
                    ),
                  ),
                IgnorePointer(
                  child: Center(
                    child: TweenAnimationBuilder<double>(
                      key: ValueKey(_heartBurst),
                      tween: Tween(begin: _heartBurst == 0 ? 1 : 0, end: 1),
                      duration: sagittarixMs(700),
                      builder: (context, v, _) => Opacity(
                        opacity: (1 - v).clamp(0, 1),
                        child: Transform.scale(
                          scale: .6 + v * .8,
                          child: Icon(
                            Icons.favorite_rounded,
                            size: 120,
                            color: sagittarixAccent,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 30),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xAA000000), Color(0x00000000)],
                      ),
                    ),
                    child: SafeArea(
                      bottom: false,
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'Back (Esc)',
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(Icons.arrow_back_rounded),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: libraryHost.dragArea(
                              child: Text(
                                '${_index + 1} / ${widget.items.length}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          if (libraryHost.desktop) libraryHost.windowControls(),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 18,
                  bottom: 120,
                  child: Column(
                    children: [
                      _FeedAction(
                        icon: favorite
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        label: favorite ? 'Saved' : 'Save',
                        highlighted: favorite,
                        onTap: _toggleFavorite,
                      ),
                      if (item.isVideo)
                        _FeedAction(
                          icon: _isMuted
                              ? Icons.volume_off_rounded
                              : Icons.volume_up_rounded,
                          label: _isMuted ? 'Muted' : 'Sound',
                          onTap: _toggleMute,
                        ),
                      _FeedAction(
                        icon: Icons.keyboard_arrow_up_rounded,
                        label: 'Prev',
                        onTap: () => _go(-1),
                      ),
                      _FeedAction(
                        icon: Icons.keyboard_arrow_down_rounded,
                        label: 'Next',
                        onTap: () => _go(1),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 20,
                  right: 100,
                  bottom: 44,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          shadows: [Shadow(blurRadius: 8)],
                        ),
                      ),
                      const Text(
                        'Wheel / ↑ ↓ to scroll · ← → skip 10 s · Space pause · '
                        'M mute · F or double-click to save',
                        style: TextStyle(
                          color: Color(0xCCFFFFFF),
                          fontSize: 12,
                          shadows: [Shadow(blurRadius: 8)],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FeedAction extends StatelessWidget {
  const _FeedAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.highlighted = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      children: [
        Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: highlighted
                    ? sagittarixAccent.withValues(alpha: .3)
                    : const Color(0x66000000),
                border: Border.all(
                  color: highlighted
                      ? sagittarixAccent
                      : const Color(0x33FFFFFF),
                ),
                boxShadow: highlighted ? sagittarixGlow(.5, 18) : null,
              ),
              child: Icon(
                icon,
                color: highlighted
                    ? accentLight(sagittarixAccent)
                    : Colors.white,
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            shadows: [Shadow(blurRadius: 6)],
          ),
        ),
      ],
    ),
  );
}

class FeedTile extends StatefulWidget {
  const FeedTile({
    super.key,
    required this.item,
    required this.active,
    required this.paused,
    required this.muted,
    this.autoAdvance = false,
    this.onFinished,
    this.seekBy,
  });

  final MediaItem item;
  final bool active;
  final bool paused;
  final bool muted;

  /// Play once and call [onFinished] at the end instead of looping.
  final bool autoAdvance;
  final VoidCallback? onFinished;

  /// (request id, seconds) from the feed's ←/→ keys.
  final ValueListenable<(int, int)>? seekBy;

  @override
  State<FeedTile> createState() => _FeedTileState();
}

/// Thin progress bar along the bottom of a feed video; tap or drag to seek.
class _VideoSeekBar extends StatefulWidget {
  const _VideoSeekBar({required this.player});

  final Player player;

  @override
  State<_VideoSeekBar> createState() => _VideoSeekBarState();
}

class _VideoSeekBarState extends State<_VideoSeekBar> {
  double? _drag;

  String _time(Duration d) {
    final m = d.inMinutes, s = d.inSeconds.remainder(60);
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<Duration>(
    stream: widget.player.stream.position,
    builder: (context, _) {
      final duration = widget.player.state.duration;
      final position = widget.player.state.position;
      final total = duration.inMilliseconds;
      final value =
          _drag ?? (total <= 0 ? 0.0 : position.inMilliseconds / total);
      return LayoutBuilder(
        builder: (context, constraints) {
          double fraction(Offset local) =>
              (local.dx / constraints.maxWidth).clamp(0.0, 1.0);
          void seek(double f) => widget.player.seek(duration * f);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => seek(fraction(d.localPosition)),
            onHorizontalDragStart: (d) =>
                setState(() => _drag = fraction(d.localPosition)),
            onHorizontalDragUpdate: (d) =>
                setState(() => _drag = fraction(d.localPosition)),
            onHorizontalDragEnd: (_) {
              final f = _drag;
              setState(() => _drag = null);
              if (f != null) seek(f);
            },
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Color(0x99000000), Color(0x00000000)],
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      total <= 0
                          ? ''
                          : '${_time(duration * value)} / ${_time(duration)}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xCCFFFFFF),
                        shadows: [Shadow(blurRadius: 6)],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: value.clamp(0.0, 1.0),
                      minHeight: _drag == null ? 4 : 7,
                      backgroundColor: const Color(0x33FFFFFF),
                      color: sagittarixAccent,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

class _FeedTileState extends State<FeedTile> {
  Player? _player;
  VideoController? _video;
  String? _error;
  FunscriptDriver? _driver;
  StreamSubscription<bool>? _completed;

  /// Starts or stops toy sync to match the tile's state.
  void _syncToy() {
    final driver = _driver;
    if (driver == null) return;
    final on =
        widget.active &&
        !widget.paused &&
        !ToySafety.active &&
        libraryHost.settings.funscriptSync;
    on ? driver.start() : driver.stop();
  }

  @override
  void initState() {
    super.initState();
    if (widget.item.isVideo) _openVideo();
    widget.seekBy?.addListener(_onSeekBy);
    ToySafety.signal.addListener(_onSafeStop);
  }

  void _onSafeStop() {
    _driver?.stop();
    _player?.pause();
  }

  void _onSeekBy() {
    final player = _player;
    final request = widget.seekBy?.value;
    if (player == null || request == null || !widget.active) return;
    final duration = player.state.duration;
    if (duration <= Duration.zero) return;
    var target = player.state.position + Duration(seconds: request.$2);
    if (target < Duration.zero) target = Duration.zero;
    if (target > duration) {
      target = duration - const Duration(milliseconds: 200);
    }
    player.seek(target);
  }

  Future<void> _openVideo() async {
    try {
      final player = Player();
      _player = player;
      _video = VideoController(player);
      await player.setPlaylistMode(
        widget.autoAdvance ? PlaylistMode.none : PlaylistMode.single,
      );
      if (widget.autoAdvance) {
        _completed = player.stream.completed.listen((done) {
          if (done && widget.active && !widget.paused) {
            widget.onFinished?.call();
          }
        });
      }
      await player.setVolume(widget.muted ? 0 : 100);
      await player.open(
        Media(
          widget.item.isRemote
              ? widget.item.path
              : Uri.file(widget.item.path).toString(),
          httpHeaders: webDavHeaders(widget.item.path),
        ),
        play: widget.active && !widget.paused && !ToySafety.active,
      );
      // Scripts sit next to local videos only.
      final script = widget.item.isRemote
          ? null
          : await Funscript.forVideo(widget.item.path);
      if (script != null && mounted) {
        _driver = FunscriptDriver(
          script: script,
          position: () => player.state.position,
          playing: () => player.state.playing,
          hub: () => libraryHost.toys,
          cap: libraryHost.toyCap,
        );
        _syncToy();
      }
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  @override
  void didUpdateWidget(covariant FeedTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    final player = _player;
    if (player == null) return;
    final shouldPlay = widget.active && !widget.paused;
    if (shouldPlay != (oldWidget.active && !oldWidget.paused)) {
      shouldPlay ? player.play() : player.pause();
    }
    if (widget.muted != oldWidget.muted) {
      player.setVolume(widget.muted ? 0 : 100);
    }
    _syncToy();
  }

  @override
  void dispose() {
    ToySafety.signal.removeListener(_onSafeStop);
    widget.seekBy?.removeListener(_onSeekBy);
    _completed?.cancel();
    _driver?.stop();
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.item.isVideo) {
      final item = widget.item;
      final ImageProvider picture = item.isRemote
          ? NetworkImage(item.path, headers: webDavHeaders(item.path))
          : FileImage(File(item.path));
      return Stack(
        fit: StackFit.expand,
        children: [
          ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 40, sigmaY: 40),
            child: Image(
              image: ResizeImage(
                item.isRemote && item.previewUrl != null
                    ? NetworkImage(item.previewUrl!)
                    : picture,
                width: 200,
                policy: ResizeImagePolicy.fit,
              ),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
          const ColoredBox(color: Color(0x66000000)),
          Image(
            image: picture,
            fit: BoxFit.contain,
            loadingBuilder: (context, child, progress) => progress == null
                ? child
                : const Center(child: CircularProgressIndicator()),
            errorBuilder: (_, _, _) =>
                const Center(child: Text('This picture could not be opened.')),
          ),
        ],
      );
    }
    if (_error != null) {
      return Center(
        child: Text(
          'This video could not be played.\n$_error',
          textAlign: TextAlign.center,
          style: const TextStyle(color: SagittarixColors.muted),
        ),
      );
    }
    final video = _video;
    if (video == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final player = Video(
      controller: video,
      controls: NoVideoControls,
      fit: BoxFit.contain,
      fill: Colors.black,
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        player,
        if (widget.active && _player != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _VideoSeekBar(player: _player!),
          ),
        if (_driver != null)
          Positioned(
            top: 14,
            left: 14,
            child: AnimatedBuilder(
              animation: libraryHost.toys,
              builder: (context, _) => AccentTag(
                label: !libraryHost.settings.funscriptSync
                    ? 'Script found · sync off'
                    : libraryHost.toys.connected
                    ? 'Toy synced to video'
                    : 'Script found · connect a toy',
              ),
            ),
          ),
      ],
    );
  }
}
