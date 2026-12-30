/// Collections one Sagittarix app shares with the others, e.g. a
/// SagittBrowser favorites folder that sagitt.puppy offers as a Library
/// source.
///
/// The owner publishes a full snapshot whenever the collection changes and
/// removes it when sharing stops; readers only read. Snapshots are plain
/// JSON (see [SharedCollection.toJson]), versioned by [sharedCollectionVersion].
library;

/// Version of the snapshot format; readers skip newer snapshots they don't
/// understand and migrate older ones.
const sharedCollectionVersion = 1;

/// One picture or video of a shared collection.
class SharedMediaItem {
  const SharedMediaItem({
    required this.id,
    required this.url,
    required this.previewUrl,
    required this.isVideo,
    this.width = 0,
    this.height = 0,
  });

  /// Stable within the collection (e.g. `rule34:12345`).
  final String id;

  /// The full file (http(s) URL or local path).
  final String url;

  /// A small image for grids; may equal [url] for pictures.
  final String previewUrl;
  final bool isVideo;
  final int width;
  final int height;

  Map<String, dynamic> toJson() => {
    'id': id,
    'url': url,
    'previewUrl': previewUrl,
    'isVideo': isVideo,
    'width': width,
    'height': height,
  };

  factory SharedMediaItem.fromJson(Map<String, dynamic> j) => SharedMediaItem(
    id: '${j['id']}',
    url: j['url'] as String? ?? '',
    previewUrl: j['previewUrl'] as String? ?? j['url'] as String? ?? '',
    isVideo: j['isVideo'] as bool? ?? false,
    width: (j['width'] as num?)?.toInt() ?? 0,
    height: (j['height'] as num?)?.toInt() ?? 0,
  );
}

class SharedCollection {
  const SharedCollection({
    required this.owner,
    required this.ownerName,
    required this.id,
    required this.name,
    this.description = '',
    this.coverUrl,
    required this.items,
    required this.updatedAt,
  });

  /// Component id of the app that shares it (e.g. `browser`).
  final String owner;

  /// Display name of that app (e.g. `sagitt.browser`).
  final String ownerName;

  /// Id of the collection inside its owner.
  final String id;
  final String name;
  final String description;
  final String? coverUrl;
  final List<SharedMediaItem> items;
  final DateTime updatedAt;

  /// How other apps refer to it, e.g. in a list of sources:
  /// `sagittarix://browser/<id>`.
  String get ref => sharedCollectionRef(owner, id);

  Map<String, dynamic> toJson() => {
    'version': sharedCollectionVersion,
    'owner': owner,
    'ownerName': ownerName,
    'id': id,
    'name': name,
    'description': description,
    'coverUrl': ?coverUrl,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'items': [for (final i in items) i.toJson()],
  };

  /// Null for snapshots written by a newer, incompatible version.
  static SharedCollection? fromJson(Map<String, dynamic> j) {
    final version = (j['version'] as num?)?.toInt() ?? 1;
    if (version > sharedCollectionVersion) return null;
    return SharedCollection(
      owner: j['owner'] as String,
      ownerName: j['ownerName'] as String? ?? j['owner'] as String,
      id: j['id'] as String,
      name: j['name'] as String? ?? 'Shared collection',
      description: j['description'] as String? ?? '',
      coverUrl: j['coverUrl'] as String?,
      updatedAt:
          DateTime.tryParse(j['updatedAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      items: [
        for (final i in j['items'] as List? ?? const [])
          if (i is Map<String, dynamic>) SharedMediaItem.fromJson(i),
      ],
    );
  }
}

const _scheme = 'sagittarix://';

String sharedCollectionRef(String owner, String id) => '$_scheme$owner/$id';

/// True for `sagittarix://owner/id` references.
bool isSharedCollectionRef(String value) => value.startsWith(_scheme);

/// `(owner, id)` of a `sagittarix://owner/id` reference, or null.
(String, String)? parseSharedCollectionRef(String value) {
  if (!isSharedCollectionRef(value)) return null;
  final rest = value.substring(_scheme.length);
  final slash = rest.indexOf('/');
  if (slash <= 0 || slash == rest.length - 1) return null;
  return (rest.substring(0, slash), rest.substring(slash + 1));
}
