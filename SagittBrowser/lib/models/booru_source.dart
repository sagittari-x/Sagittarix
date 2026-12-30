/// The API family a source uses.
enum BooruEngine {
  danbooru('Danbooru'),
  gelbooru('Gelbooru 0.2 (rule34.xxx, gelbooru, safebooru)');

  const BooruEngine(this.label);
  final String label;
}

/// Serwis booru skonfigurowany w aplikacji.
class BooruSource {
  const BooruSource({
    required this.id,
    required this.name,
    required this.engine,
    required this.baseUrl,
    this.apiUrl,
    this.builtIn = false,
    this.credentialsHint,
  });

  final String id;
  final String name;
  final BooruEngine engine;

  /// Site address (for "open in browser" links).
  final String baseUrl;

  /// API address when it differs from the site (e.g. api.rule34.xxx).
  final String? apiUrl;
  final bool builtIn;

  /// Where the user finds their API key.
  final String? credentialsHint;

  /// Stands in for a source that no longer exists, so its saved posts and
  /// followed tags are never attributed to (or searched on) another site.
  factory BooruSource.removed(String id) => BooruSource(
    id: id,
    name: 'Removed source',
    engine: BooruEngine.gelbooru,
    baseUrl: '',
  );

  /// False for [BooruSource.removed].
  bool get available => baseUrl.isNotEmpty;

  String get api => apiUrl?.isNotEmpty == true ? apiUrl! : baseUrl;

  /// The site's addresses without "www.", to recognize the same site.
  Set<String> get hosts => {
    for (final url in [baseUrl, ?apiUrl]) ?normalizedHost(url),
  };

  static String? normalizedHost(String url) {
    final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
    if (host.isEmpty) return null;
    return host.startsWith('www.') ? host.substring(4) : host;
  }

  Uri postPage(int id) => switch (engine) {
    BooruEngine.danbooru => Uri.parse('$baseUrl/posts/$id'),
    BooruEngine.gelbooru => Uri.parse(
      '$baseUrl/index.php?page=post&s=view&id=$id',
    ),
  };

  /// Label of the user ID field for this engine.
  String get userFieldLabel =>
      engine == BooruEngine.danbooru ? 'Login' : 'User ID';

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'engine': engine.name,
    'baseUrl': baseUrl,
    'apiUrl': apiUrl,
  };

  factory BooruSource.fromJson(Map<String, dynamic> j) => BooruSource(
    id: j['id'] as String,
    name: j['name'] as String,
    engine: BooruEngine.values.firstWhere(
      (e) => e.name == j['engine'],
      orElse: () => BooruEngine.gelbooru,
    ),
    baseUrl: j['baseUrl'] as String,
    apiUrl: j['apiUrl'] as String?,
  );

  static const builtIns = <BooruSource>[
    BooruSource(
      id: 'rule34',
      name: 'Rule34.xxx',
      engine: BooruEngine.gelbooru,
      baseUrl: 'https://rule34.xxx',
      apiUrl: 'https://api.rule34.xxx',
      builtIn: true,
      credentialsHint:
          'Required. Sign in on rule34.xxx → My Account → Options → '
          'API Access Credentials (user_id and api_key).',
    ),
    BooruSource(
      id: 'danbooru',
      name: 'Danbooru',
      engine: BooruEngine.danbooru,
      baseUrl: 'https://danbooru.donmai.us',
      builtIn: true,
      credentialsHint:
          'Optional. API key: danbooru.donmai.us → My Account → API Key. '
          'Without an account a search accepts at most 2 tags.',
    ),
    BooruSource(
      id: 'gelbooru',
      name: 'Gelbooru',
      engine: BooruEngine.gelbooru,
      baseUrl: 'https://gelbooru.com',
      builtIn: true,
      credentialsHint: 'Recommended. gelbooru.com → My Account → Options → API Access Credentials.',
    ),
    BooruSource(
      id: 'safebooru',
      name: 'Safebooru',
      engine: BooruEngine.gelbooru,
      baseUrl: 'https://safebooru.org',
      builtIn: true,
    ),
  ];
}

class SourceCredentials {
  const SourceCredentials({this.user = '', this.apiKey = ''});

  final String user;
  final String apiKey;

  bool get isSet => user.isNotEmpty && apiKey.isNotEmpty;

  Map<String, dynamic> toJson() => {'user': user, 'apiKey': apiKey};

  factory SourceCredentials.fromJson(Map<String, dynamic> j) =>
      SourceCredentials(
        user: j['user'] as String? ?? '',
        apiKey: j['apiKey'] as String? ?? '',
      );
}
