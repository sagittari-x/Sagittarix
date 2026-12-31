import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/booru_client.dart';
import '../models/booru_source.dart';
import '../models/post.dart';
import 'content_block.dart';
import 'credential_sync.dart';
import 'library_storage.dart';
import 'seen_history.dart';

import 'package:sagittarix_core/sagittarix_core.dart';

class Favorite {
  const Favorite(this.post, this.addedAt, {this.folderId});

  final Post post;
  final DateTime addedAt;

  /// The favorites folder it is in, or null when unsorted.
  final String? folderId;

  Favorite inFolder(String? id) => Favorite(post, addedAt, folderId: id);

  Map<String, dynamic> toJson() => {
    'post': post.toJson(),
    'addedAt': addedAt.toIso8601String(),
    'folderId': ?folderId,
  };

  factory Favorite.fromJson(Map<String, dynamic> j) => Favorite(
    Post.fromJson(j['post'] as Map<String, dynamic>),
    DateTime.tryParse(j['addedAt'] as String? ?? '') ?? DateTime.now(),
    folderId: j['folderId'] as String?,
  );
}

/// A user-made folder, in Following (a feed of its tags) or in Favorites
/// (a collection of posts with a chosen cover).
class LibraryFolder {
  const LibraryFolder({
    required this.id,
    required this.name,
    this.description = '',
    required this.createdAt,
    this.coverKey,
    this.coverPost,
    this.shared = false,
  });

  final String id;
  final String name;
  final String description;
  final DateTime createdAt;

  /// Favorites only: key of the post used as the cover (null = newest).
  final String? coverKey;

  /// Following only: the post chosen as the cover (its posts are not stored,
  /// so the cover keeps its own copy).
  final Post? coverPost;

  /// Favorites only: published to the other Sagittarix apps (sagitt.puppy
  /// offers it as a Library source).
  final bool shared;

  LibraryFolder copyWith({
    String? name,
    String? description,
    String? Function()? coverKey,
    Post? Function()? coverPost,
    bool? shared,
  }) => LibraryFolder(
    id: id,
    name: name ?? this.name,
    description: description ?? this.description,
    createdAt: createdAt,
    coverKey: coverKey == null ? this.coverKey : coverKey(),
    coverPost: coverPost == null ? this.coverPost : coverPost(),
    shared: shared ?? this.shared,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'createdAt': createdAt.toIso8601String(),
    'coverKey': ?coverKey,
    'coverPost': ?coverPost?.toJson(),
    if (shared) 'shared': true,
  };

  factory LibraryFolder.fromJson(Map<String, dynamic> j) => LibraryFolder(
    id: j['id'] as String,
    name: j['name'] as String? ?? 'Folder',
    description: j['description'] as String? ?? '',
    createdAt:
        DateTime.tryParse(j['createdAt'] as String? ?? '') ?? DateTime.now(),
    coverKey: j['coverKey'] as String?,
    coverPost: j['coverPost'] is Map<String, dynamic>
        ? Post.fromJson(j['coverPost'] as Map<String, dynamic>)
        : null,
    shared: j['shared'] as bool? ?? false,
  );
}

class FollowedTag {
  const FollowedTag({
    required this.tag,
    required this.sourceId,
    required this.addedAt,
    this.lastSeenId = 0,
    this.folderIds = const {},
  });

  final String tag;
  final String sourceId;
  final DateTime addedAt;

  /// Highest post ID the user has already seen.
  final int lastSeenId;

  /// Following folders the tag is in. Empty = shown directly in Following.
  final Set<String> folderIds;

  String get key => '$sourceId:$tag';

  FollowedTag copyWith({int? lastSeenId, Set<String>? folderIds}) =>
      FollowedTag(
        tag: tag,
        sourceId: sourceId,
        addedAt: addedAt,
        lastSeenId: lastSeenId ?? this.lastSeenId,
        folderIds: folderIds ?? this.folderIds,
      );

  Map<String, dynamic> toJson() => {
    'tag': tag,
    'sourceId': sourceId,
    'addedAt': addedAt.toIso8601String(),
    'lastSeenId': lastSeenId,
    if (folderIds.isNotEmpty) 'folderIds': folderIds.toList(),
  };

  factory FollowedTag.fromJson(Map<String, dynamic> j) => FollowedTag(
    tag: j['tag'] as String,
    sourceId: j['sourceId'] as String,
    addedAt: DateTime.tryParse(j['addedAt'] as String? ?? '') ?? DateTime.now(),
    lastSeenId: (j['lastSeenId'] as num?)?.toInt() ?? 0,
    folderIds: {for (final id in j['folderIds'] as List? ?? const []) '$id'},
  );
}

/// All local app state: favorites, followed tags, their folders, blacklist,
/// history, sources and settings. Saved in the shared Sagittarix database
/// (see [LibraryStorage]).
///
/// Some of it (e.g. favorites, followed tags) will later be shared with other
/// Sagittarix apps – hence the simple, versioned JSON.
/// Where shared favorites folders are published; the real one writes to the
/// Sagittarix database, tests use a fake.
abstract class SharePublisher {
  Future<void> publish(SharedCollection c);
  Future<void> unpublish(String id);

  /// Ids this app has published (to clean up after a crash or old build).
  Future<List<String>> published();
}

class SagittarixSharePublisher implements SharePublisher {
  const SagittarixSharePublisher();

  @override
  Future<void> publish(SharedCollection c) => SharedCollections.publish(c);

  @override
  Future<void> unpublish(String id) =>
      SharedCollections.unpublish(LibraryStore.componentId, id);

  @override
  Future<List<String>> published() async => [
    for (final c in await SharedCollections.list(
      owner: LibraryStore.componentId,
    ))
      c.id,
  ];
}

/// Where this app's sync document is exchanged with sagitt.puppy, which
/// carries it between devices; tests use a fake.
abstract class LibrarySyncChannel {
  Future<SyncDocument?> read();
  Future<void> write(SyncDocument doc);
  Future<SyncDocument?> readBase();
  Future<void> writeBase(SyncDocument doc);
  Future<String?> stamp();
}

class SagittarixLibrarySync implements LibrarySyncChannel {
  const SagittarixLibrarySync();

  static const _owner = LibraryStore.componentId;

  @override
  Future<SyncDocument?> read() => SyncDocuments.read(_owner);

  @override
  Future<void> write(SyncDocument doc) => SyncDocuments.write(doc);

  @override
  Future<SyncDocument?> readBase() => SyncDocuments.readBase(_owner, 'self');

  @override
  Future<void> writeBase(SyncDocument doc) =>
      SyncDocuments.writeBase('self', doc);

  @override
  Future<String?> stamp() => SyncDocuments.stamp(_owner);
}

/// Where API keys are kept, outside the app's ordinary saved data.
abstract class CredentialVault {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> clear();
}

/// The system's protected storage: Keystore on Android, DPAPI on Windows.
class SecureCredentialVault implements CredentialVault {
  const SecureCredentialVault();

  static const _key = 'sagitt_browser_credentials_v1';

  // Errors must reach the store: a silent reset would look like the user
  // removing the keys, and that would spread to their other devices.
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: false),
  );

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String value) => _storage.write(key: _key, value: value);

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

class LibraryStore extends ChangeNotifier {
  LibraryStore._(
    this._storage,
    this._publisher,
    this._syncChannel,
    this._vault,
  );

  /// Component id in the Sagittarix ecosystem.
  static const componentId = 'browser';
  static const componentName = 'sagitt.browser';

  final SharePublisher? _publisher;
  final LibrarySyncChannel? _syncChannel;
  final CredentialVault? _vault;

  /// While false, API keys stay in the ordinary saved data so none is lost.
  bool _vaultReady = false;
  String? _vaultJson;
  Future<void> _vaultQueue = Future.value();

  /// Encrypts API keys for the device sync; its secrets live in the vault.
  CredentialSyncState _credentialSyncState = CredentialSyncState();

  /// Null while there is no safe place for the sync's secrets: API key
  /// records are then passed along untouched.
  CredentialSync? get _credentialSync =>
      _vaultReady ? CredentialSync(_credentialSyncState) : null;

  /// What was last published per folder id (snapshot without its time), so
  /// unchanged folders are not written again.
  final Map<String, String> _published = {};

  static const _key = 'sagitt_browser_state_v1';
  static const _typesKey = 'sagitt_browser_tag_types_v1';

  /// Tag categories per source (sourceId → tag → category), kept on disk so
  /// every tag is looked up only once.
  final Map<String, Map<String, TagCategory>> _tagTypes = {};
  final Map<String, Future<Post>> _categorizing = {};
  final LibraryStorage _storage;

  /// Where the library is kept (other parts of the app keep theirs here too).
  LibraryStorage get storage => _storage;

  /// Posts opened in the viewer on this device.
  late final SeenHistory seen = SeenHistory(_storage);

  final Map<String, Favorite> _favorites = {};
  final Map<String, FollowedTag> _followed = {};
  final Map<String, LibraryFolder> _followFolders = {};
  final Map<String, LibraryFolder> _favoriteFolders = {};
  final Set<String> _blacklist = {};

  /// Saved searches: tags plus the ratings to show, one tap away.
  final List<SearchPreset> _presets = [];
  final List<String> _history = [];
  final List<BooruSource> _customSources = [];
  final Map<String, SourceCredentials> _credentials = {};
  Set<Rating> _ratings = {...Rating.values};
  int _accent = SagittarixColors.defaultAccent.toARGB32();
  String _activeSourceId = BooruSource.builtIns.first.id;
  String _primarySourceId = defaultPrimarySourceId;
  double _tileWidth = 220;
  bool _animations = true;
  bool _videoAutoplay = false;
  bool _videoMuted = false;
  bool _videoLoop = true;
  double _videoSpeed = 1;
  bool _newPostAlerts = false;
  int _alertMinutes = 30;
  int _pageSize = 20;

  static const pageSizes = [10, 20, 50, 100];
  static const defaultPrimarySourceId = 'rule34';

  /// Latest results for followed tags (in memory only).
  final Map<String, List<Post>> followedPreview = {};

  /// [publisher] null: sharing is off (tests that don't need it).
  /// [sync] null: the library stays out of the device sync (tests).
  /// [vault] null: API keys are saved with the other data (web, tests).
  /// [storage] null: SharedPreferences (tests); the app passes
  /// [LibraryStorage.open].
  static Future<LibraryStore> load({
    SharePublisher? publisher,
    LibrarySyncChannel? sync,
    CredentialVault? vault,
    LibraryStorage? storage,
  }) async {
    final store = LibraryStore._(
      storage ?? PrefsLibraryStorage(await SharedPreferences.getInstance()),
      publisher,
      sync,
      vault,
    );
    store._read();
    store._readTagTypes();
    await store._openVault();
    return store;
  }

  /// Loads the keys from the vault and moves any still saved in plain data
  /// into it; the plain copy goes only after the vault has accepted them.
  Future<void> _openVault() async {
    final vault = _vault;
    if (vault == null) return;
    final plain = Map.of(_credentials);
    var stored = const <String, SourceCredentials>{};
    try {
      final raw = await vault.read().timeout(const Duration(seconds: 10));
      if (raw != null) {
        final j = jsonDecode(raw) as Map;
        final versioned = j['v'] == _vaultVersion;
        stored = _parseCredentials(versioned ? j['credentials'] as Map : j);
        if (versioned && j['sync'] is Map) {
          _credentialSyncState = CredentialSyncState.fromJson(j['sync'] as Map);
        }
      }
    } catch (e) {
      // Starts without keys; the device sync brings them back, as a read
      // failure is never taken for the user having removed them.
      debugPrint('SagittBrowser: could not read the saved API keys: $e');
    }
    _credentials
      ..clear()
      ..addAll(stored)
      ..addAll(plain);
    final text = _vaultText();
    _vaultReady = true;
    _vaultJson = text;
    if (plain.isEmpty) return;
    await _writeVault(text);
    if (_vaultReady) _save();
  }

  /// Completes when the API keys have reached the vault (tests).
  @visibleForTesting
  Future<void> get credentialsSettled => _vaultQueue;

  static Map<String, SourceCredentials> _parseCredentials(Map raw) => {
    for (final e in raw.entries)
      '${e.key}': SourceCredentials.fromJson(
        Map<String, dynamic>.from(e.value as Map),
      ),
  };

  static const _vaultVersion = 2;

  String _credentialsJson() => jsonEncode({
    for (final e in _credentials.entries) e.key: e.value.toJson(),
  });

  String _vaultText() => jsonEncode({
    'v': _vaultVersion,
    'credentials': {
      for (final e in _credentials.entries) e.key: e.value.toJson(),
    },
    'sync': _credentialSyncState.toJson(),
  });

  /// A vault that can't be written is reset once (its key may be gone, e.g.
  /// after restoring a backup); failing that, keys go back to plain data.
  Future<void> _writeVault(String text) async {
    final vault = _vault!;
    try {
      await vault.write(text);
      return;
    } catch (e) {
      debugPrint('SagittBrowser: could not store the API keys: $e');
    }
    try {
      await vault.clear();
      await vault.write(text);
    } catch (e) {
      debugPrint('SagittBrowser: protected storage is unavailable: $e');
      _vaultReady = false;
      _vaultJson = null;
      _save();
    }
  }

  /// Publishes the shared folders and withdraws anything this app shared
  /// before that is no longer shared (deleted while another build ran…).
  Future<void> startSharing() async {
    final publisher = _publisher;
    if (publisher == null) return;
    try {
      final live = {
        for (final f in _favoriteFolders.values)
          if (f.shared) f.id,
      };
      for (final id in await publisher.published()) {
        if (!live.contains(id)) await publisher.unpublish(id);
      }
    } catch (e) {
      debugPrint('SagittBrowser: could not read shared folders: $e');
    }
    _requestSync();
    await _syncQueue;
  }

  /// Completes when every pending publish has finished (tests).
  @visibleForTesting
  Future<void> get sharingSettled => _syncQueue;

  // ---------- load / save ----------

  void _read() {
    final raw = _storage.read(_key);
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      for (final f in (j['favorites'] as List? ?? const [])) {
        final fav = Favorite.fromJson(f as Map<String, dynamic>);
        _favorites[fav.post.key] = fav;
      }
      for (final f in (j['followed'] as List? ?? const [])) {
        final tag = FollowedTag.fromJson(f as Map<String, dynamic>);
        _followed[tag.key] = tag;
      }
      for (final f in (j['followFolders'] as List? ?? const [])) {
        final folder = LibraryFolder.fromJson(f as Map<String, dynamic>);
        _followFolders[folder.id] = folder;
      }
      for (final f in (j['favoriteFolders'] as List? ?? const [])) {
        final folder = LibraryFolder.fromJson(f as Map<String, dynamic>);
        _favoriteFolders[folder.id] = folder;
      }
      _blacklist.addAll([
        for (final t in j['blacklist'] as List? ?? const []) '$t',
      ]);
      _history.addAll([
        for (final t in j['history'] as List? ?? const []) '$t',
      ]);
      _presets.addAll([
        for (final p in j['presets'] as List? ?? const [])
          SearchPreset.fromJson(Map<String, dynamic>.from(p as Map)),
      ]);
      _customSources.addAll([
        for (final s in j['customSources'] as List? ?? const [])
          BooruSource.fromJson(s as Map<String, dynamic>),
      ]);
      _credentials.addAll(
        _parseCredentials((j['credentials'] as Map?) ?? const {}),
      );
      final ratings = j['ratings'] as List?;
      if (ratings != null) {
        _ratings = {for (final r in ratings) ?Rating.byName('$r')};
      }
      _accent = (j['accent'] as num?)?.toInt() ?? _accent;
      _activeSourceId = j['activeSourceId'] as String? ?? _activeSourceId;
      _primarySourceId = j['primarySourceId'] as String? ?? _primarySourceId;
      _tileWidth = (j['tileWidth'] as num?)?.toDouble() ?? _tileWidth;
      _animations = j['animations'] as bool? ?? true;
      _videoAutoplay = j['videoAutoplay'] as bool? ?? false;
      _videoMuted = j['videoMuted'] as bool? ?? false;
      _videoLoop = j['videoLoop'] as bool? ?? true;
      _videoSpeed = (j['videoSpeed'] as num?)?.toDouble() ?? 1;
      _newPostAlerts = j['newPostAlerts'] as bool? ?? false;
      _alertMinutes = (j['alertMinutes'] as num?)?.toInt() ?? 30;
      final size = (j['pageSize'] as num?)?.toInt();
      if (pageSizes.contains(size)) _pageSize = size!;
      _changedAt = DateTime.tryParse('${j['changedAt']}') ?? _changedAt;
      _purgeHardBlocked();
    } catch (e) {
      debugPrint('SagittBrowser: could not read saved state: $e');
    }
  }

  void _save() {
    if (_vaultReady) {
      final text = _vaultText();
      if (text != _vaultJson) {
        _vaultJson = text;
        _vaultQueue = _vaultQueue.then((_) => _writeVault(text));
      }
    }
    final j = {
      'version': 1,
      'favorites': [for (final f in _favorites.values) f.toJson()],
      'followed': [for (final f in _followed.values) f.toJson()],
      'followFolders': [for (final f in _followFolders.values) f.toJson()],
      'favoriteFolders': [for (final f in _favoriteFolders.values) f.toJson()],
      'blacklist': _blacklist.toList(),
      'history': _history,
      'presets': [for (final p in _presets) p.toJson()],
      'customSources': [for (final s in _customSources) s.toJson()],
      if (!_vaultReady)
        'credentials': {
          for (final e in _credentials.entries) e.key: e.value.toJson(),
        },
      'ratings': [for (final r in _ratings) r.name],
      'accent': _accent,
      'activeSourceId': _activeSourceId,
      'primarySourceId': _primarySourceId,
      'tileWidth': _tileWidth,
      'animations': _animations,
      'videoAutoplay': _videoAutoplay,
      'videoMuted': _videoMuted,
      'videoLoop': _videoLoop,
      'videoSpeed': _videoSpeed,
      'newPostAlerts': _newPostAlerts,
      'alertMinutes': _alertMinutes,
      'pageSize': _pageSize,
      'changedAt': _changedAt.toUtc().toIso8601String(),
    };
    _storage.write(_key, jsonEncode(j));
  }

  void _changed() {
    if (!_applyingSync) {
      _changedAt = DateTime.now();
      _revision++;
    }
    _save();
    notifyListeners();
    _requestSync();
    _scheduleDeviceSync();
  }

  // ---------- sync between devices (carried by sagitt.puppy) ----------

  /// Time of the last change made here, to settle conflicts.
  DateTime _changedAt = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  bool _applyingSync = false;
  Timer? _syncDebounce;
  Timer? _syncPoll;
  Future<void> _deviceSyncQueue = Future.value();
  SyncDocument? _seenDocument;
  String? _seenCredentials;
  String? _seenStamp;

  /// Counts the user's changes, to notice one during an exchange.
  int _revision = 0;

  /// The library as it travels between devices. API keys are added to it
  /// only in sealed form, during an exchange (see credential_sync.dart).
  /// Settings and search history stay on each device.
  SyncDocument syncDocument() {
    final collections = <String, Map<String, Object?>>{
      'favorites': {
        for (final e in _favorites.entries) e.key: e.value.toJson(),
      },
      'followed': {for (final e in _followed.entries) e.key: e.value.toJson()},
      'followFolders': {
        for (final e in _followFolders.entries) e.key: e.value.toJson(),
      },
      'favoriteFolders': {
        for (final e in _favoriteFolders.entries) e.key: e.value.toJson(),
      },
      'blacklist': {for (final tag in _blacklist) tag: true},
      'sources': {for (final s in _customSources) s.id: s.toJson()},
    };
    return SyncDocument(
      owner: componentId,
      // Through JSON, so it compares equal to a document read back.
      collections: {
        for (final e in (jsonDecode(
          jsonEncode(collections),
        ) as Map<String, dynamic>).entries)
          e.key: Map<String, Object?>.from(e.value as Map),
      },
      modifiedAt: _changedAt,
    );
  }

  /// [credentials]: the API keys after the exchange; null leaves them as is.
  void _applySyncDocument(SyncDocument doc, CredentialMap? credentials) {
    Iterable<T> records<T>(
      String name,
      T Function(Map<String, dynamic>) parse,
    ) sync* {
      for (final value in (doc.collections[name] ?? const {}).values) {
        try {
          yield parse(Map<String, dynamic>.from(value as Map));
        } catch (e) {
          debugPrint('SagittBrowser: skipped a synced record: $e');
        }
      }
    }

    final favorites = records('favorites', Favorite.fromJson).toList();
    final followed = records('followed', FollowedTag.fromJson).toList();
    final followFolders = records(
      'followFolders',
      LibraryFolder.fromJson,
    ).toList();
    final favoriteFolders = records(
      'favoriteFolders',
      LibraryFolder.fromJson,
    ).toList();
    final sources = records('sources', BooruSource.fromJson).toList();
    _favorites
      ..clear()
      ..addAll({for (final f in favorites) f.post.key: f});
    _followed
      ..clear()
      ..addAll({for (final f in followed) f.key: f});
    _followFolders
      ..clear()
      ..addAll({for (final f in followFolders) f.id: f});
    _favoriteFolders
      ..clear()
      ..addAll({for (final f in favoriteFolders) f.id: f});
    _blacklist
      ..clear()
      ..addAll((doc.collections['blacklist'] ?? const {}).keys);
    _purgeHardBlocked();
    _customSources
      ..clear()
      ..addAll(sources);
    if (credentials != null) {
      _credentials
        ..clear()
        ..addAll(credentials);
    }
    if (!sources.any((s) => s.id == _activeSourceId) &&
        !BooruSource.builtIns.any((s) => s.id == _activeSourceId)) {
      _activeSourceId = BooruSource.builtIns.first.id;
    }
    _applyingSync = true;
    try {
      _changed();
    } finally {
      _applyingSync = false;
    }
  }

  void _scheduleDeviceSync() {
    if (_syncChannel == null || _applyingSync) return;
    _syncDebounce?.cancel();
    _syncDebounce = Timer(const Duration(milliseconds: 800), syncDevices);
  }

  /// Joins the device sync: merges what arrived and offers local changes.
  /// [poll] is for desktops, where sagitt.puppy can update the shared
  /// database while this app is open.
  Future<void> startDeviceSync({bool poll = false}) async {
    await syncDevices();
    if (!poll || _syncChannel == null) return;
    _syncPoll?.cancel();
    _syncPoll = Timer.periodic(const Duration(seconds: 5), (_) async {
      try {
        if (await _syncChannel.stamp() != _seenStamp) await syncDevices();
      } catch (e) {
        debugPrint('SagittBrowser: sync check failed: $e');
      }
    });
  }

  /// Runs one exchange; calls queue up so they never overlap.
  Future<void> syncDevices() {
    _syncDebounce?.cancel();
    return _deviceSyncQueue = _deviceSyncQueue.then((_) async {
      try {
        await _exchangeSyncDocument();
      } catch (e) {
        debugPrint('SagittBrowser: device sync failed: $e');
      }
    });
  }

  Future<void> _exchangeSyncDocument() async {
    final channel = _syncChannel;
    if (channel == null) return;
    final stamp = await channel.stamp();
    if (stamp == _seenStamp &&
        _credentialsJson() == _seenCredentials &&
        syncDocument().sameContent(_seenDocument)) {
      return;
    }
    final stored = await channel.read();
    final base = await channel.readBase();
    // Encrypting takes time: if the user changes something meanwhile, the
    // exchange starts over, so that nothing they do can be lost.
    for (var attempt = 0; attempt < 5; attempt++) {
      final revision = _revision;
      final local = syncDocument();
      final credentialSync = _credentialSync;
      CredentialMap? working;
      final SyncCollections credentialRecords;
      if (credentialSync == null) {
        credentialRecords = {
          for (final name in credentialCollections)
            name: ?base?.collections[name],
        };
      } else {
        working = await credentialSync.absorb(_credentials, base, stored);
        credentialRecords = await credentialSync.collections(
          working,
          base,
          stored,
        );
      }
      final mine = _withCollections(local, credentialRecords);
      var result = mine;
      if (stored != null && !stored.sameContent(base)) {
        result = mergeSyncDocuments(
          base: _baseForMerge(base, stored),
          local: mine,
          remote: stored,
          now: DateTime.now(),
        );
      }
      CredentialMap? credentials;
      var applied = const <String>{};
      if (credentialSync != null) {
        // Plain keys were taken in above and are not written back.
        result = _withoutCollections(result, {legacyCredentialsCollection});
        (credentials, applied) = await credentialSync.open(result, working!);
      }
      if (revision != _revision) continue;

      final library = _withoutCollections(result, credentialCollections);
      final keysChanged =
          credentials != null && !_sameCredentials(credentials, _credentials);
      credentialSync?.commit(applied);
      if (!library.sameContent(local) || keysChanged) {
        _applySyncDocument(library, credentials);
      } else {
        _save();
      }
      final seenCredentials = _credentialsJson();
      // What the records depend on must be safe before they are published.
      await _vaultQueue;
      if (credentialSync != null && !_vaultReady) return;
      var agreed = stored;
      if (stored == null || !result.sameContent(stored)) {
        agreed = result.at(DateTime.now());
        await channel.write(agreed);
      }
      await channel.writeBase(agreed!);
      _seenDocument = _withoutCollections(agreed, credentialCollections);
      _seenCredentials = seenCredentials;
      _seenStamp = await channel.stamp();
      return;
    }
  }

  static SyncDocument _withCollections(
    SyncDocument doc,
    SyncCollections extra,
  ) => SyncDocument(
    owner: doc.owner,
    collections: {...doc.collections, ...extra},
    modifiedAt: doc.modifiedAt,
  );

  static SyncDocument _withoutCollections(
    SyncDocument doc,
    Set<String> names,
  ) => SyncDocument(
    owner: doc.owner,
    collections: {
      for (final e in doc.collections.entries)
        if (!names.contains(e.key)) e.key: e.value,
    },
    modifiedAt: doc.modifiedAt,
  );

  /// A version of the app from before encrypted keys drops their records when
  /// it writes. That must not read as the user having deleted them.
  static SyncDocument? _baseForMerge(SyncDocument? base, SyncDocument stored) {
    if (base == null ||
        stored.collections.containsKey(sealedCredentialsCollection)) {
      return base;
    }
    return _withoutCollections(base, {
      sealedCredentialsCollection,
      credentialDevicesCollection,
      credentialWrapsCollection,
    });
  }

  static bool _sameCredentials(CredentialMap a, CredentialMap b) => sameJson(
    {for (final e in a.entries) e.key: e.value.toJson()},
    {
      for (final e in b.entries)
        if (e.value.user.isNotEmpty || e.value.apiKey.isNotEmpty)
          e.key: e.value.toJson(),
    },
  );

  /// Syncs run one after another, each reading the state at its start, so
  /// an older sync can never re-publish a folder a newer one withdrew.
  Future<void> _syncQueue = Future.value();

  void _requestSync() {
    if (_publisher == null) return;
    _syncQueue = _syncQueue.then((_) => _syncShared());
  }

  // ---------- sharing with other Sagittarix apps ----------

  /// The snapshot other apps see of a shared favorites folder.
  SharedCollection sharedSnapshot(LibraryFolder folder) {
    final cover = favoriteCover(folder);
    return SharedCollection(
      owner: componentId,
      ownerName: componentName,
      id: folder.id,
      name: folder.name,
      description: folder.description,
      coverUrl: cover == null ? null : _fullImage(cover),
      updatedAt: DateTime.now(),
      items: [
        for (final f in favoritesIn(folder.id))
          // Ugoira zips are neither pictures nor playable videos.
          if (f.post.fileExt.toLowerCase() != 'zip' &&
              f.post.fileUrl.isNotEmpty &&
              !isHardBlockedPost(f.post) &&
              // What is hidden here stays hidden in the other apps too.
              !f.post.allTags.any(_blacklist.contains))
            SharedMediaItem(
              id: f.post.key,
              url: f.post.fileUrl,
              previewUrl: f.post.previewUrl,
              isVideo: f.post.isVideo,
              width: f.post.width,
              height: f.post.height,
            ),
      ],
    );
  }

  static String _fullImage(Post p) => !p.isVideo && p.fileUrl.isNotEmpty
      ? p.fileUrl
      : (p.sampleUrl.isNotEmpty ? p.sampleUrl : p.previewUrl);

  Future<void> _syncShared() async {
    final publisher = _publisher;
    if (publisher == null) return;
    final shared = {
      for (final f in _favoriteFolders.values)
        if (f.shared) f.id: f,
    };
    for (final id in [..._published.keys]) {
      if (shared.containsKey(id)) continue;
      _published.remove(id);
      try {
        await publisher.unpublish(id);
      } catch (e) {
        debugPrint('SagittBrowser: could not stop sharing $id: $e');
      }
    }
    for (final folder in shared.values) {
      final snapshot = sharedSnapshot(folder);
      final key = jsonEncode(snapshot.toJson()..remove('updatedAt'));
      if (_published[folder.id] == key) continue;
      _published[folder.id] = key;
      try {
        await publisher.publish(snapshot);
      } catch (e) {
        _published.remove(folder.id); // try again on the next change
        debugPrint('SagittBrowser: could not share ${folder.name}: $e');
      }
    }
  }

  // ---------- sources ----------

  List<BooruSource> get sources => [...BooruSource.builtIns, ..._customSources];

  BooruSource? findSource(String id) =>
      sources.where((s) => s.id == id).firstOrNull;

  /// The source of a post or followed tag; [BooruSource.removed] when it no
  /// longer exists.
  BooruSource sourceById(String id) =>
      findSource(id) ?? BooruSource.removed(id);

  BooruSource get activeSource =>
      findSource(_activeSourceId) ?? BooruSource.builtIns.first;

  set activeSource(BooruSource s) {
    _activeSourceId = s.id;
    _changed();
  }

  /// The site whose copy is shown when several sites have the same file.
  /// Falls back to the default while the chosen source is gone.
  BooruSource get primarySource =>
      findSource(_primarySourceId) ?? sourceById(defaultPrimarySourceId);

  set primarySource(BooruSource s) {
    _primarySourceId = s.id;
    _changed();
  }

  /// A configured source at the same address as [url] or [apiUrl].
  BooruSource? sourceAtAddress(String url, [String? apiUrl]) {
    final hosts = {
      for (final u in [url, ?apiUrl]) ?BooruSource.normalizedHost(u),
    };
    return sources.where((s) => s.hosts.any(hosts.contains)).firstOrNull;
  }

  SourceCredentials credentialsFor(String sourceId) =>
      _credentials[sourceId] ?? const SourceCredentials();

  void setCredentials(String sourceId, SourceCredentials c) {
    _credentials[sourceId] = c;
    _changed();
  }

  BooruClient clientFor(BooruSource s) => BooruClient.of(
    s,
    credentialsFor(s.id),
    exclude: [...hardBlockedQueryTags, ...(_blacklist.toList()..sort())],
  );

  void addCustomSource(BooruSource s) {
    _customSources.add(s);
    _changed();
  }

  void removeCustomSource(String id) {
    _customSources.removeWhere((s) => s.id == id);
    if (_activeSourceId == id) _activeSourceId = BooruSource.builtIns.first.id;
    _changed();
  }

  // ---------- tag categories ----------

  void _readTagTypes() {
    final raw = _storage.read(_typesKey);
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      for (final src in j.entries) {
        _tagTypes[src.key] = {
          for (final t in (src.value as Map).entries)
            '${t.key}': TagCategory.values[(t.value as num).toInt()],
        };
      }
    } catch (e) {
      debugPrint('SagittBrowser: could not read tag types: $e');
    }
  }

  void _saveTagTypes() => _storage.write(
    _typesKey,
    jsonEncode({
      for (final src in _tagTypes.entries)
        src.key: {for (final t in src.value.entries) t.key: t.value.index},
    }),
  );

  /// [p] with its tags sorted into artist / copyright / character / general /
  /// meta. Danbooru posts already have categories; Gelbooru-style sources are
  /// looked up once per tag and cached.
  Future<Post> categorize(Post p) {
    final src = sourceById(p.sourceId);
    if (src.engine == BooruEngine.danbooru) return Future.value(p);
    return _categorizing[p.key] ??= _categorize(p, src).catchError((Object e) {
      _categorizing.remove(p.key);
      return p;
    });
  }

  Future<Post> _categorize(Post p, BooruSource src) async {
    final cache = _tagTypes.putIfAbsent(src.id, () => {});
    final missing = [
      for (final t in p.allTags)
        if (!cache.containsKey(t)) t,
    ];
    if (missing.isNotEmpty) {
      final found = await clientFor(src).tagTypes(missing);
      if (found.isNotEmpty) {
        cache.addAll(found);
        _saveTagTypes();
      }
      // Some tags failed – let the next view retry them.
      if (found.length < missing.length) _categorizing.remove(p.key);
    }
    final grouped = {for (final c in TagCategory.values) c: <String>[]};
    for (final t in p.allTags) {
      grouped[cache[t] ?? TagCategory.general]!.add(t);
    }
    return p.withTags(grouped);
  }

  // ---------- favorites ----------

  List<Favorite> get favorites =>
      _favorites.values.toList()
        ..sort((a, b) => b.addedAt.compareTo(a.addedAt));

  bool isFavorite(Post p) => _favorites.containsKey(p.key);

  Favorite? favoriteOf(Post p) => _favorites[p.key];

  /// Returns the new state (true = added, to [folderId] when given).
  bool toggleFavorite(Post p, {String? folderId}) {
    if (isHardBlockedPost(p)) return false;
    final added = _favorites.remove(p.key) == null;
    if (added) {
      _favorites[p.key] = Favorite(p, DateTime.now(), folderId: folderId);
    }
    _changed();
    return added;
  }

  /// Adds [p] to favorites in [folderId], or moves it there.
  void saveFavorite(Post p, String? folderId) {
    if (isHardBlockedPost(p)) return;
    final f = _favorites[p.key];
    _favorites[p.key] = f == null
        ? Favorite(p, DateTime.now(), folderId: folderId)
        : f.inFolder(folderId);
    _changed();
  }

  void removeFavorite(Post p) {
    if (_favorites.remove(p.key) != null) _changed();
  }

  // ---------- duplicates (the same file saved from several sites) ----------

  /// Another favorite holding the same file as [p] (by MD5), if any.
  Favorite? sameFileFavorite(Post p) {
    final hash = p.contentHash;
    if (hash == null) return null;
    for (final f in _favorites.values) {
      if (f.post.key != p.key && f.post.contentHash == hash) return f;
    }
    return null;
  }

  /// Favorites that hold the same file, in groups of two or more; the
  /// biggest group first, each group best copy first (see [_better]).
  List<List<Favorite>> get duplicateFavorites {
    final byHash = <String, List<Favorite>>{};
    for (final f in _favorites.values) {
      final hash = f.post.contentHash;
      if (hash != null) (byHash[hash] ??= []).add(f);
    }
    return [
      for (final g in byHash.values)
        if (g.length > 1) g..sort(_better),
    ]..sort((a, b) => b.length.compareTo(a.length));
  }

  /// Bigger file first, then the one in a folder, then the older save.
  static int _better(Favorite a, Favorite b) {
    final size = (b.post.width * b.post.height).compareTo(
      a.post.width * a.post.height,
    );
    if (size != 0) return size;
    if ((a.folderId == null) != (b.folderId == null)) {
      return a.folderId == null ? 1 : -1;
    }
    return a.addedAt.compareTo(b.addedAt);
  }

  /// Keeps [keep] of [group] and removes the other copies. The kept post
  /// moves to a folder one of the copies was in when it had none.
  void keepOneOf(List<Favorite> group, Favorite keep) {
    _keepOne(group, keep);
    _changed();
  }

  /// [keepOneOf] with the best copy for every group; returns how many
  /// copies were removed.
  int mergeAllDuplicates() {
    var removed = 0;
    for (final g in duplicateFavorites) {
      removed += _keepOne(g, g.first);
    }
    if (removed > 0) _changed();
    return removed;
  }

  int _keepOne(List<Favorite> group, Favorite keep) {
    var removed = 0;
    final folder =
        keep.folderId ??
        group.map((f) => f.folderId).whereType<String>().firstOrNull;
    for (final f in group) {
      if (f.post.key == keep.post.key) continue;
      if (_favorites.remove(f.post.key) != null) removed++;
    }
    final current = _favorites[keep.post.key];
    if (current != null && current.folderId != folder) {
      _favorites[keep.post.key] = current.inFolder(folder);
    }
    return removed;
  }

  /// [saveFavorite] for many posts, saved once.
  void saveFavorites(Iterable<Post> posts, String? folderId) {
    var any = false;
    for (final p in posts) {
      if (isHardBlockedPost(p)) continue;
      final f = _favorites[p.key];
      _favorites[p.key] = f == null
          ? Favorite(p, DateTime.now(), folderId: folderId)
          : f.inFolder(folderId);
      any = true;
    }
    if (any) _changed();
  }

  /// [removeFavorite] for many posts, saved once.
  void removeFavorites(Iterable<Post> posts) {
    var any = false;
    for (final p in posts) {
      any = _favorites.remove(p.key) != null || any;
    }
    if (any) _changed();
  }

  // ---------- favorites folders ----------

  List<LibraryFolder> get favoriteFolders =>
      _favoriteFolders.values.toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  LibraryFolder? favoriteFolder(String id) => _favoriteFolders[id];

  /// Favorites in [folderId] (null = unsorted), newest first.
  List<Favorite> favoritesIn(String? folderId) => [
    for (final f in favorites)
      if (f.folderId == folderId) f,
  ];

  /// The chosen cover, else the newest post of the folder.
  Post? favoriteCover(LibraryFolder folder) {
    final chosen = folder.coverKey == null ? null : _favorites[folder.coverKey];
    if (chosen != null && chosen.folderId == folder.id) return chosen.post;
    return favoritesIn(folder.id).firstOrNull?.post;
  }

  LibraryFolder createFavoriteFolder(String name, String description) {
    final folder = _newFolder(name, description);
    _favoriteFolders[folder.id] = folder;
    _changed();
    return folder;
  }

  void updateFavoriteFolder(LibraryFolder folder) {
    _favoriteFolders[folder.id] = folder;
    _changed();
  }

  /// Deletes the folder. Its posts stay in favorites, unsorted, unless
  /// [removePosts] is set.
  void deleteFavoriteFolder(String id, {bool removePosts = false}) {
    _favoriteFolders.remove(id);
    for (final e in _favorites.entries.toList()) {
      if (e.value.folderId != id) continue;
      if (removePosts) {
        _favorites.remove(e.key);
      } else {
        _favorites[e.key] = e.value.inFolder(null);
      }
    }
    _changed();
  }

  /// Unique even for folders made in the same clock tick (Windows timers
  /// are coarse), and across both kinds of folders.
  String _newFolderId() {
    final base = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    var id = base;
    for (
      var n = 1;
      _followFolders.containsKey(id) || _favoriteFolders.containsKey(id);
      n++
    ) {
      id = '$base-$n';
    }
    return id;
  }

  LibraryFolder _newFolder(String name, String description) => LibraryFolder(
    id: _newFolderId(),
    name: name.trim().isEmpty ? 'New folder' : name.trim(),
    description: description.trim(),
    createdAt: DateTime.now(),
  );

  // ---------- followed tags ----------

  List<FollowedTag> get followed =>
      _followed.values.toList()..sort((a, b) => a.tag.compareTo(b.tag));

  /// Tags are lower case on every site.
  static String _tagKey(String tag, String sourceId) =>
      '$sourceId:${tag.toLowerCase()}';

  bool isFollowing(String tag, String sourceId) =>
      _followed.containsKey(_tagKey(tag, sourceId));

  FollowedTag? followOf(String tag, String sourceId) =>
      _followed[_tagKey(tag, sourceId)];

  bool toggleFollow(String tag, String sourceId) {
    if (isHardBlockedTag(tag)) return false;
    tag = tag.toLowerCase();
    final key = _tagKey(tag, sourceId);
    final added = _followed.remove(key) == null;
    if (added) {
      _followed[key] = FollowedTag(
        tag: tag,
        sourceId: sourceId,
        addedAt: DateTime.now(),
      );
    } else {
      followedPreview.remove(key);
    }
    _changed();
    return added;
  }

  /// Follows [tag] (when not followed yet) and puts it into [folderId];
  /// null keeps it directly in Following.
  void follow(String tag, String sourceId, {String? folderId}) {
    if (isHardBlockedTag(tag)) return;
    tag = tag.toLowerCase();
    final key = _tagKey(tag, sourceId);
    final f =
        _followed[key] ??
        FollowedTag(tag: tag, sourceId: sourceId, addedAt: DateTime.now());
    _followed[key] = folderId == null
        ? f
        : f.copyWith(folderIds: {...f.folderIds, folderId});
    _changed();
  }

  /// Removes [f] from [folderId] only (it stays followed).
  void removeFromFollowFolder(FollowedTag f, String folderId) {
    final current = _followed[f.key];
    if (current == null) return;
    _followed[f.key] = current.copyWith(
      folderIds: {...current.folderIds}..remove(folderId),
    );
    _changed();
  }

  /// Cached category of [tag] on [sourceId], when it is already known.
  TagCategory? tagCategory(String tag, String sourceId) =>
      _tagTypes[sourceId]?[tag];

  /// Every folder cover in use (for the on-disk cover cache).
  List<Post> get coverPosts => [
    for (final f in _followFolders.values) ?f.coverPost,
    for (final f in _favoriteFolders.values) ?favoriteCover(f),
  ];

  // ---------- following folders ----------

  List<LibraryFolder> get followFolders =>
      _followFolders.values.toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  LibraryFolder? followFolder(String id) => _followFolders[id];

  /// Followed tags shown directly in Following (in no folder).
  List<FollowedTag> get unfiledFollowed => [
    for (final f in followed)
      if (f.folderIds.isEmpty) f,
  ];

  List<FollowedTag> followedIn(String folderId) => [
    for (final f in followed)
      if (f.folderIds.contains(folderId)) f,
  ];

  /// New posts across the folder's tags (a post with two of them, or a file
  /// present on two sites, counts once).
  int folderNewCount(String folderId) {
    final ids = <String>{};
    for (final f in followedIn(folderId)) {
      if (f.lastSeenId == 0) continue;
      for (final p in followedPreview[f.key] ?? const <Post>[]) {
        if (p.id > f.lastSeenId && isVisible(p)) ids.add(p.contentKey);
      }
    }
    return ids.length;
  }

  /// The newest visible posts of the folder's tags, each file once, in the
  /// copy of the main source when it has one.
  List<Post> folderPreview(String folderId, {int count = 4}) {
    final primary = primarySource.id;
    final posts = [
      for (final f in followedIn(folderId))
        ...(followedPreview[f.key] ?? const <Post>[]).where(isVisible),
    ]..sort(Post.newestFirst);
    final byContent = <String, Post>{};
    for (final p in posts) {
      final known = byContent[p.contentKey];
      if (known == null ||
          (p.sourceId == primary && known.sourceId != primary)) {
        byContent[p.contentKey] = p;
      }
    }
    return byContent.values.take(count).toList();
  }

  LibraryFolder createFollowFolder(String name, String description) {
    final folder = _newFolder(name, description);
    _followFolders[folder.id] = folder;
    _changed();
    return folder;
  }

  void updateFollowFolder(LibraryFolder folder) {
    _followFolders[folder.id] = folder;
    _changed();
  }

  /// Deletes the folder; tags only in this folder go back to Following.
  void deleteFollowFolder(String id) {
    _followFolders.remove(id);
    for (final e in _followed.entries.toList()) {
      if (e.value.folderIds.contains(id)) {
        _followed[e.key] = e.value.copyWith(
          folderIds: {...e.value.folderIds}..remove(id),
        );
      }
    }
    _changed();
  }

  void markSeen(FollowedTag f, int maxId) {
    if (maxId <= f.lastSeenId) return;
    _followed[f.key] = f.copyWith(lastSeenId: maxId);
    _changed();
  }

  int newCount(FollowedTag f) {
    final posts = followedPreview[f.key];
    if (posts == null || f.lastSeenId == 0) return 0;
    return posts.where((p) => p.id > f.lastSeenId && isVisible(p)).length;
  }

  /// Fetches the latest posts for every followed tag. Each site is asked for
  /// one tag at a time, so a long list never overflows its request queue.
  Future<void> refreshFollowed() async {
    final bySite = <String, List<FollowedTag>>{};
    for (final f in followed) {
      final source = sourceById(f.sourceId);
      if (!source.available) {
        followedPreview.remove(f.key);
        continue;
      }
      (bySite[Uri.parse(source.api).host] ??= []).add(f);
    }
    await Future.wait([for (final tags in bySite.values) _refreshTags(tags)]);
    _changed();
  }

  /// A tag that fails keeps its last known posts.
  Future<void> _refreshTags(List<FollowedTag> tags) async {
    for (final f in tags) {
      // Other background work can push a request out of the queue.
      for (var attempt = 0; attempt < 3; attempt++) {
        try {
          // Background: a long list of followed tags must not hold up the
          // user's own searches.
          final posts = await clientFor(sourceById(f.sourceId))
              .search(f.tag, limit: 30, background: true);
          // Read again: the tag may have changed during the request.
          final current = _followed[f.key];
          if (current == null) break;
          followedPreview[f.key] = posts;
          // First check – treat everything already there as seen.
          if (current.lastSeenId == 0 && posts.isNotEmpty) {
            _followed[f.key] = current.copyWith(
              lastSeenId: posts
                  .map((p) => p.id)
                  .reduce((a, b) => a > b ? a : b),
            );
          }
          break;
        } on BooruException catch (e) {
          // The site asked us to slow down: leave its other tags for later.
          if (e.rateLimited) return;
          if (!e.cancelled) break;
        }
      }
    }
  }

  // ---------- blacklist ----------

  Set<String> get blacklist => Set.unmodifiable(_blacklist);

  bool isBlacklisted(String tag) => _blacklist.contains(tag.toLowerCase());

  void toggleBlacklist(String tag) {
    tag = tag.toLowerCase();
    if (!_blacklist.remove(tag)) _blacklist.add(tag);
    _changed();
  }

  // ---------- filters ----------

  Set<Rating> get ratings => Set.unmodifiable(_ratings);

  void toggleRating(Rating r) {
    if (!_ratings.remove(r)) _ratings.add(r);
    if (_ratings.isEmpty) _ratings.add(Rating.general);
    _changed();
  }

  bool isVisible(Post p) =>
      _ratings.contains(p.rating) &&
      !p.allTags.any(_blacklist.contains) &&
      !isHardBlockedPost(p);

  /// Drops favorites and followed tags that cross the hard line, wherever
  /// they came from (an older version, an import or another device).
  void _purgeHardBlocked() {
    _favorites.removeWhere((_, f) => isHardBlockedPost(f.post));
    _followed.removeWhere((_, f) => isHardBlockedTag(f.tag));
    for (final folders in [_followFolders, _favoriteFolders]) {
      folders.updateAll((_, f) {
        final cover = f.coverPost;
        return cover != null && isHardBlockedPost(cover)
            ? f.copyWith(coverPost: () => null)
            : f;
      });
    }
  }

  // ---------- library backup ----------

  /// Favorites, followed tags, folders, the blacklist and saved searches as
  /// JSON. Never API keys or other credentials.
  String exportLibrary() => const JsonEncoder.withIndent('  ').convert({
    'format': 'sagittbrowser-library',
    'version': 1,
    'exported_at': DateTime.now().toUtc().toIso8601String(),
    'favorites': [for (final f in _favorites.values) f.toJson()],
    'followed': [for (final f in _followed.values) f.toJson()],
    'followFolders': [for (final f in _followFolders.values) f.toJson()],
    'favoriteFolders': [for (final f in _favoriteFolders.values) f.toJson()],
    'blacklist': _blacklist.toList(),
    'presets': [for (final p in _presets) p.toJson()],
  });

  /// Adds what [json] (from [exportLibrary]) has and this library lacks;
  /// nothing here is removed or overwritten. Returns how many favorites and
  /// followed tags came in. Throws [FormatException] for anything else.
  int importLibrary(String json) {
    final j = jsonDecode(json);
    if (j is! Map || j['format'] != 'sagittbrowser-library') {
      throw const FormatException('Not a SagittBrowser library file.');
    }
    var added = 0;
    for (final f in j['favorites'] as List? ?? const []) {
      final fav = Favorite.fromJson(Map<String, dynamic>.from(f as Map));
      if (_favorites.containsKey(fav.post.key)) continue;
      _favorites[fav.post.key] = fav;
      added++;
    }
    for (final f in j['followed'] as List? ?? const []) {
      final tag = FollowedTag.fromJson(Map<String, dynamic>.from(f as Map));
      if (_followed.containsKey(tag.key)) continue;
      _followed[tag.key] = tag;
      added++;
    }
    for (final f in j['followFolders'] as List? ?? const []) {
      final folder = LibraryFolder.fromJson(
        Map<String, dynamic>.from(f as Map),
      );
      _followFolders.putIfAbsent(folder.id, () => folder);
    }
    for (final f in j['favoriteFolders'] as List? ?? const []) {
      final folder = LibraryFolder.fromJson(
        Map<String, dynamic>.from(f as Map),
      );
      _favoriteFolders.putIfAbsent(folder.id, () => folder);
    }
    _blacklist.addAll([
      for (final t in j['blacklist'] as List? ?? const []) '$t',
    ]);
    for (final p in j['presets'] as List? ?? const []) {
      final preset = SearchPreset.fromJson(Map<String, dynamic>.from(p as Map));
      if (_presets.any((x) => x.name == preset.name) ||
          searchesHardBlocked(preset.query)) {
        continue;
      }
      _presets.add(preset);
    }
    final before = _favorites.length + _followed.length;
    _purgeHardBlocked();
    added -= before - (_favorites.length + _followed.length);
    _changed();
    return added;
  }

  // ---------- saved searches ----------

  List<SearchPreset> get presets => List.unmodifiable(_presets);

  /// Saves [query] with the ratings shown now under [name] (replacing a
  /// preset of that name). A search that crosses the hard line is refused.
  bool savePreset(String name, String query) {
    final n = name.trim();
    if (n.isEmpty || searchesHardBlocked(query)) return false;
    _presets
      ..removeWhere((p) => p.name == n)
      ..insert(0, SearchPreset(n, query.trim(), {..._ratings}));
    _changed();
    return true;
  }

  void removePreset(String name) {
    _presets.removeWhere((p) => p.name == name);
    _changed();
  }

  /// Switches to the preset's ratings; returns the query to run.
  String applyPreset(SearchPreset preset) {
    if (preset.ratings.isNotEmpty) _ratings = {...preset.ratings};
    _changed();
    return preset.query;
  }

  // ---------- history ----------

  List<String> get history => List.unmodifiable(_history);

  void addHistory(String query) {
    final q = query.trim();
    if (q.isEmpty) return;
    _history
      ..remove(q)
      ..insert(0, q);
    if (_history.length > 30) _history.removeLast();
    _changed();
  }

  void clearHistory() {
    _history.clear();
    _changed();
  }

  // ---------- appearance ----------

  Color get accent => Color(_accent);

  set accent(Color c) {
    _accent = c.toARGB32();
    _changed();
  }

  int get pageSize => _pageSize;

  set pageSize(int v) {
    _pageSize = v;
    _changed();
  }

  bool get animations => _animations;

  /// Videos start by themselves when they come on screen.
  bool get videoAutoplay => _videoAutoplay;
  set videoAutoplay(bool v) {
    _videoAutoplay = v;
    _changed();
  }

  /// Videos start without sound.
  bool get videoMuted => _videoMuted;
  set videoMuted(bool v) {
    _videoMuted = v;
    _changed();
  }

  /// Videos start over when they end.
  bool get videoLoop => _videoLoop;
  set videoLoop(bool v) {
    _videoLoop = v;
    _changed();
  }

  /// Followed tags are checked in the background and new posts announced.
  /// Android did not let the app notify, so [newPostAlerts] went off again.
  bool alertsRefused = false;

  bool get newPostAlerts => _newPostAlerts;
  set newPostAlerts(bool v) {
    if (v) alertsRefused = false;
    _newPostAlerts = v;
    _changed();
  }

  static const alertIntervals = [15, 30, 60, 120, 180, 360, 720];

  /// The shortest gap between two new-post notifications (and between
  /// background checks).
  int get alertMinutes => _alertMinutes;
  set alertMinutes(int v) {
    _alertMinutes = v;
    _changed();
  }

  static const videoSpeeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

  /// Playback speed new videos start at.
  double get videoSpeed => _videoSpeed;
  set videoSpeed(double v) {
    _videoSpeed = v;
    _changed();
  }

  set animations(bool v) {
    _animations = v;
    _changed();
  }

  double get tileWidth => _tileWidth;

  set tileWidth(double v) {
    _tileWidth = v;
    _changed();
  }
}

/// Provides [LibraryStore] to the whole widget tree.
class LibraryScope extends InheritedNotifier<LibraryStore> {
  const LibraryScope({
    super.key,
    required LibraryStore store,
    required super.child,
  }) : super(notifier: store);

  static LibraryStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LibraryScope>()!.notifier!;

  /// Without subscribing to changes – for use in callbacks.
  static LibraryStore read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<LibraryScope>()!.notifier!;
}

/// A saved search: tags and the ratings to show with them.
class SearchPreset {
  const SearchPreset(this.name, this.query, this.ratings);

  final String name;
  final String query;
  final Set<Rating> ratings;

  factory SearchPreset.fromJson(Map<String, dynamic> json) =>
      SearchPreset('${json['name'] ?? ''}', '${json['query'] ?? ''}', {
        for (final r in json['ratings'] as List? ?? const [])
          ?Rating.byName('$r'),
      });

  Map<String, Object?> toJson() => {
    'name': name,
    'query': query,
    'ratings': [for (final r in ratings) r.name],
  };
}
