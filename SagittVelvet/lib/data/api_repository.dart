import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:sagittarix_core/sagittarix_core.dart' show SharedProfileCard;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import 'profile_links.dart';
import 'search.dart';
import 'velvet_repository.dart';

/// The portal backed by the Velvet API (`server/`). Stage 1 covers
/// accounts, profiles, search and reports. Everything else stays on the
/// device for now (favorites, blocks, settings) or is not there yet
/// (photos, galleries, meetups, messages, notifications) and throws
/// [UnsupportedError] when used.
class ApiRepository extends VelvetRepository {
  ApiRepository(
    String base, {
    http.Client? client,
    this._savedFilters,
    this.persistFilters,
  }) : _base = base.endsWith('/') ? base.substring(0, base.length - 1) : base,
       _client = client ?? http.Client();

  /// Restores the saved session, if the server still accepts it.
  static Future<ApiRepository> open(
    String base, {
    SearchFilters? savedFilters,
    Future<void> Function(SearchFilters?)? persistFilters,
  }) async {
    final repo = ApiRepository(
      base,
      savedFilters: savedFilters,
      persistFilters: persistFilters,
    );
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_tokenKey);
    if (token != null) {
      repo._token = token;
      try {
        await repo._loadSignedIn();
      } catch (_) {
        await repo._forget();
      }
    }
    return repo;
  }

  static const _tokenKey = 'velvet_api_token';

  final String _base;
  final http.Client _client;
  final Future<void> Function(SearchFilters?)? persistFilters;

  String? _token;
  Profile _me = _nobody;
  var _profiles = <String, Profile>{};
  VelvetSettings _settings = const VelvetSettings();
  SearchFilters? _savedFilters;
  final _favorites = <String>{};
  final _blocked = <String>{};
  final _reports = <ProfileReport>[];

  // HTTP ------------------------------------------------------------------

  Future<Map<String, Object?>> _call(
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) async {
    final request = http.Request(method, Uri.parse('$_base$path'))
      ..headers['content-type'] = 'application/json';
    if (_token case final token?) {
      request.headers['authorization'] = 'Bearer $token';
    }
    if (body != null) request.body = jsonEncode(body);
    final response = await http.Response.fromStream(
      await _client.send(request),
    );
    final json = response.body.isEmpty
        ? const <String, Object?>{}
        : jsonDecode(response.body) as Map<String, Object?>;
    if (response.statusCode == 401 && _token != null) {
      await _forget();
      notifyListeners();
    }
    if (response.statusCode >= 400) {
      throw ArgumentError(json['error'] ?? 'Server error ${response.statusCode}');
    }
    return json;
  }

  Future<void> _start(Map<String, Object?> session) async {
    _token = session['token'] as String;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, _token!);
    _me = profileFromJson(session['me'] as Map<String, Object?>);
    await _loadProfiles();
    notifyListeners();
  }

  Future<void> _loadSignedIn() async {
    _me = profileFromJson(await _call('GET', '/me'));
    await _loadProfiles();
  }

  Future<void> _loadProfiles() async {
    final list = (await _call('GET', '/profiles'))['profiles'] as List;
    _profiles = {
      for (final p in list.cast<Map<String, Object?>>())
        p['id'] as String: profileFromJson(p),
    };
  }

  Future<void> _forget() async {
    _token = null;
    _me = _nobody;
    _profiles = {};
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
  }

  Never _notYet(String what) =>
      throw UnsupportedError('$what is not on the server yet.');

  // Session ---------------------------------------------------------------

  @override
  bool get signedIn => _token != null;

  @override
  bool get usesAccounts => true;

  @override
  Future<void> signIn() async =>
      throw ArgumentError('Sign in with your e-mail and password.');

  @override
  Future<void> signInWith(String email, String password) async => _start(
    await _call('POST', '/auth/login', {'email': email, 'password': password}),
  );

  @override
  Future<void> register(Registration r) async {
    final problem = r.problem(DateTime.now());
    if (problem != null) throw ArgumentError(problem);
    final b = r.birthDate;
    await _start(
      await _call('POST', '/auth/register', {
        'email': r.email,
        'password': r.password,
        'birthDate':
            '${b.year.toString().padLeft(4, '0')}-'
            '${b.month.toString().padLeft(2, '0')}-'
            '${b.day.toString().padLeft(2, '0')}',
        'nick': r.nick.trim(),
        'gender': r.gender.name,
        'orientation': r.orientation.name,
        'city': r.city,
        'lookingFor': [for (final c in r.lookingFor) c.name],
        'role': r.role?.name,
        'acceptedRules': r.acceptedRules,
      }),
    );
  }

  @override
  Future<void> signOut() async {
    try {
      await _call('POST', '/auth/logout');
    } catch (_) {
      // Signed out locally either way.
    }
    await _forget();
    notifyListeners();
  }

  // Own account -----------------------------------------------------------

  @override
  Profile get me => _me;

  @override
  VelvetSettings get settings => _settings;

  @override
  Future<void> updateProfile(Profile p) async {
    _me = profileFromJson(
      await _call('PUT', '/me', {
        'nick': p.nick,
        'gender': p.gender.name,
        'orientation': p.orientation.name,
        'city': p.city,
        'about': p.about,
        'expectations': p.expectations,
        'interests': p.interests,
        'preferences': p.preferences,
        'lookingFor': [for (final c in p.lookingFor) c.name],
        'availability': p.availability.name,
        'role': p.role?.name,
        'kinks': [for (final k in p.kinks) k.name],
        'hardLimits': [for (final k in p.hardLimits) k.name],
      }),
    );
    notifyListeners();
  }

  @override
  Future<void> updateSettings(VelvetSettings settings) async {
    _settings = settings;
    notifyListeners();
  }

  @override
  Future<void> addMyPhoto({required bool private}) async => _notYet('Photos');

  @override
  Future<void> removeMyPhoto(VelvetPhoto photo, {required bool private}) async =>
      _notYet('Photos');

  // Cards shared with sagitt.puppy: not with the backend yet ---------------

  @override
  ProfileLinks get profileLinks => const ProfileLinks();

  @override
  SharedProfileCard? linkedCard(Profile profile) => null;

  @override
  SharedProfileCard? get puppyCard => null;

  @override
  Future<void> refreshPuppyCard() async {}

  @override
  Future<void> setShowPuppyCard(bool show) async => _notYet('Linked cards');

  @override
  Future<void> setShareWithPuppy(bool share) async => _notYet('Linked cards');

  // People ----------------------------------------------------------------

  @override
  List<Profile> get profiles => [
    for (final p in _profiles.values)
      if (!_blocked.contains(p.id)) p,
  ];

  @override
  Profile? profile(String id) => id == _me.id ? _me : _profiles[id];

  @override
  SearchFilters? get savedFilters => _savedFilters;

  @override
  Future<void> saveFilters(SearchFilters? filters) async {
    _savedFilters = filters;
    notifyListeners();
    await persistFilters?.call(filters);
  }

  // Favorites and blocks: on this device until the server has them --------

  @override
  bool isFavorite(String profileId) => _favorites.contains(profileId);

  @override
  List<Profile> get favorites => [
    for (final id in _favorites)
      if (_profiles[id] case final p? when !_blocked.contains(id)) p,
  ];

  @override
  Future<void> toggleFavorite(String profileId) async {
    if (!_favorites.remove(profileId)) _favorites.add(profileId);
    notifyListeners();
  }

  @override
  List<Profile> get blockedProfiles => [
    for (final id in _blocked) ?_profiles[id],
  ];

  @override
  Future<void> block(String profileId) async {
    _blocked.add(profileId);
    _favorites.remove(profileId);
    notifyListeners();
  }

  @override
  Future<void> unblock(String profileId) async {
    _blocked.remove(profileId);
    notifyListeners();
  }

  // Galleries -------------------------------------------------------------

  @override
  GalleryAccess galleryAccess(String profileId) => GalleryAccess.locked;

  @override
  Future<void> requestGallery(String profileId) async =>
      _notYet('Private galleries');

  // Reporting -------------------------------------------------------------

  @override
  Future<void> report(
    String profileId,
    ReportReason reason,
    String details,
  ) async {
    await _call('POST', '/reports', {
      'profileId': profileId,
      'reason': reason.name,
      'details': details,
    });
    _reports.insert(
      0,
      ProfileReport(
        profileId: profileId,
        reason: reason,
        details: details,
        at: DateTime.now(),
      ),
    );
    notifyListeners();
  }

  @override
  List<ProfileReport> get sentReports => List.unmodifiable(_reports);

  // Meetups, messages, notifications: later stages -------------------------

  @override
  List<Meetup> get meetups => const [];

  @override
  Future<void> publishMeetup(MeetupDraft draft) async => _notYet('Meetups');

  @override
  Future<void> deleteMeetup(String meetupId) async => _notYet('Meetups');

  @override
  Future<bool> toggleInterest(String meetupId) async => _notYet('Meetups');

  @override
  List<Conversation> get conversations => const [];

  @override
  Conversation? conversation(String id) => null;

  @override
  int get unreadMessages => 0;

  @override
  String? get activeConversationId => null;

  @override
  Future<void> setActiveConversation(String? conversationId) async {}

  @override
  Future<String> ensureConversation(String peerId) async => _notYet('Messages');

  @override
  Future<void> sendText(String conversationId, String text) async =>
      _notYet('Messages');

  @override
  Future<void> sendPhoto(String conversationId, {bool explicit = false}) async =>
      _notYet('Messages');

  @override
  Future<void> revealPhoto(String conversationId, String messageId) async =>
      _notYet('Messages');

  @override
  Future<void> deleteConversation(String conversationId) async =>
      _notYet('Messages');

  @override
  List<VelvetNotification> get notifications => const [];

  @override
  int get unreadNotifications => 0;

  @override
  Future<void> markNotificationRead(String id) async {}

  @override
  Future<void> markAllNotificationsRead() async {}

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }
}

/// A profile as the API sends it. The server stores only the city, so the
/// position is the city centre.
Profile profileFromJson(Map<String, Object?> j) {
  List<String> strings(String key) => [
    for (final e in (j[key] as List? ?? const [])) e as String,
  ];
  Set<T> names<T extends Enum>(String key, List<T> values) => {
    for (final e in strings(key)) values.byName(e),
  };
  List<VelvetPhoto> photos(String key) => [
    for (final p in (j[key] as List? ?? const []).cast<Map<String, Object?>>())
      if (p['asset'] case final String asset)
        VelvetPhoto.asset(asset)
      else if (p['url'] case final String url)
        VelvetPhoto.network(url),
  ];
  return Profile(
    id: j['id'] as String,
    nick: j['nick'] as String,
    age: j['age'] as int,
    gender: Gender.values.byName(j['gender'] as String),
    orientation: SexualOrientation.values.byName(j['orientation'] as String),
    city: j['city'] as String,
    location: GeoPoint(
      (j['lat'] as num).toDouble(),
      (j['lng'] as num).toDouble(),
    ),
    about: j['about'] as String? ?? '',
    expectations: j['expectations'] as String? ?? '',
    interests: strings('interests'),
    preferences: strings('preferences'),
    lookingFor: names('lookingFor', ConnectionType.values),
    availability: Availability.values.byName(
      j['availability'] as String? ?? 'flexible',
    ),
    photos: photos('photos'),
    privatePhotos: photos('privatePhotos'),
    verified: j['verified'] as bool? ?? false,
    online: j['online'] as bool? ?? false,
    lastSeen: DateTime.parse(j['lastSeen'] as String).toLocal(),
    role: switch (j['role']) {
      final String r => KinkRole.values.byName(r),
      _ => null,
    },
    kinks: names('kinks', Kink.values),
    hardLimits: names('hardLimits', Kink.values),
  );
}

/// Stands in for the own profile while nobody is signed in.
final _nobody = Profile(
  id: '',
  nick: '',
  age: minimumAge,
  gender: Gender.woman,
  orientation: SexualOrientation.straight,
  city: velvetCities.keys.first,
  location: velvetCities.values.first,
  about: '',
  expectations: '',
  interests: const [],
  preferences: const [],
  lookingFor: const {},
  availability: Availability.flexible,
  photos: const [],
  privatePhotos: const [],
  verified: false,
  online: false,
  lastSeen: DateTime(2026),
);
