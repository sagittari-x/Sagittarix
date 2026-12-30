import 'dart:async';
import 'dart:math' as math;

import 'package:sagittarix_core/sagittarix_core.dart' show SharedProfileCard;

import '../models/models.dart';
import 'demo_seed.dart';
import 'profile_links.dart';
import 'search.dart';
import 'velvet_repository.dart';

/// In-memory portal with fictional people. With [simulate] on, timers play the
/// other side: delivery and read receipts, typing, replies, presence changes.
/// Nothing leaves the device except a profile card the user chooses to share
/// with sagitt.puppy. Only saved search preferences and those choices survive
/// a restart.
class DemoRepository extends VelvetRepository {
  DemoRepository({
    this.simulate = true,
    VelvetSettings settings = const VelvetSettings(),
    DateTime? now,
    SearchFilters? savedFilters,
    this.persistFilters,
    this.linkBridge,
    ProfileLinks links = const ProfileLinks(),
  }) {
    _links = links;
    _settings = settings;
    _savedFilters = savedFilters;
    final start = now ?? DateTime.now();
    _me = seedMe(start);
    for (final p in seedProfiles(start)) {
      _profiles[p.id] = p;
    }
    _meetups.addAll(seedMeetups(start));
    for (final c in seedConversations(start)) {
      _conversations[c.id] = c;
    }
    _notifications.addAll(seedNotifications(start));
    _favorites.addAll(const ['p3', 'p8']);
    _gallery['p3'] = GalleryAccess.granted;
    if (simulate) _startPresence();
  }

  final bool simulate;
  final Future<void> Function(SearchFilters?)? persistFilters;
  final ProfileLinkBridge? linkBridge;
  final _random = math.Random(7);
  final _timers = <Timer>{};
  final _profiles = <String, Profile>{};
  final _favorites = <String>{};
  final _blocked = <String>{};
  final _gallery = <String, GalleryAccess>{};
  final _meetups = <Meetup>[];
  final _conversations = <String, Conversation>{};
  final _replying = <String>{};
  final _notifications = <VelvetNotification>[];

  late Profile _me;
  late VelvetSettings _settings;
  SearchFilters? _savedFilters;
  late ProfileLinks _links;
  SharedProfileCard? _puppyCard;
  bool _signedIn = false;
  String? _activeConversationId;
  int _nextId = 0;
  int _nextPhoto = 5;
  bool _disposed = false;

  String _id(String prefix) => '$prefix${_nextId++}';

  void _after(Duration delay, void Function() action) {
    if (!simulate || _disposed) return;
    late final Timer timer;
    timer = Timer(delay, () {
      _timers.remove(timer);
      if (!_disposed) action();
    });
    _timers.add(timer);
  }

  void _startPresence() {
    final timer = Timer.periodic(const Duration(seconds: 40), (_) {
      final ids = _profiles.keys.toList();
      final id = ids[_random.nextInt(ids.length)];
      final p = _profiles[id]!;
      _profiles[id] = p.copyWith(online: !p.online, lastSeen: DateTime.now());
      notifyListeners();
    });
    _timers.add(timer);
  }

  @override
  void dispose() {
    _disposed = true;
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
    super.dispose();
  }

  // Session -----------------------------------------------------------------

  @override
  bool get signedIn => _signedIn;

  @override
  Future<void> signIn() async {
    _signedIn = true;
    notifyListeners();
  }

  @override
  Future<void> register(Registration registration) async {
    final now = DateTime.now();
    final problem = registration.problem(now);
    if (problem != null) throw ArgumentError(problem);
    _me = _me.copyWith(
      nick: registration.nick.trim(),
      age: ageOn(registration.birthDate, now),
      gender: registration.gender,
      orientation: registration.orientation,
      city: registration.city,
      location: velvetCities[registration.city],
      lookingFor: registration.lookingFor,
      role: registration.role,
      about: '',
      expectations: 'New here. Ask me.',
      interests: const [],
      kinks: const {},
      hardLimits: const {},
    );
    _signedIn = true;
    notifyListeners();
  }

  @override
  Future<void> signOut() async {
    _signedIn = false;
    _activeConversationId = null;
    notifyListeners();
  }

  // Own account -------------------------------------------------------------

  @override
  Profile get me => _me;

  @override
  VelvetSettings get settings => _settings;

  @override
  Future<void> updateProfile(Profile profile) async {
    if (profile.id != _me.id) throw ArgumentError('Not the own profile');
    if (profile.age < minimumAge) throw ArgumentError('Adults only');
    _me = profile.copyWith(location: velvetCities[profile.city]);
    notifyListeners();
    await _publishCardIfShared();
  }

  @override
  Future<void> updateSettings(VelvetSettings settings) async {
    _settings = settings;
    _me = _me.copyWith(online: settings.showOnline);
    notifyListeners();
  }

  @override
  Future<void> addMyPhoto({required bool private}) async {
    final n = _nextPhoto++;
    _me = private
        ? _me.copyWith(
            privatePhotos: [..._me.privatePhotos, demoPrivatePhoto(n)],
          )
        : _me.copyWith(photos: [..._me.photos, demoMoodPhoto(n)]);
    notifyListeners();
    await _publishCardIfShared();
  }

  @override
  Future<void> removeMyPhoto(VelvetPhoto photo, {required bool private}) async {
    _me = private
        ? _me.copyWith(
            privatePhotos: _me.privatePhotos.where((p) => p != photo).toList(),
          )
        : _me.copyWith(photos: _me.photos.where((p) => p != photo).toList());
    notifyListeners();
    await _publishCardIfShared();
  }

  // People ------------------------------------------------------------------

  @override
  List<Profile> get profiles => [
    for (final p in _profiles.values)
      if (!_blocked.contains(p.id)) p,
  ];

  @override
  Profile? profile(String id) {
    if (id == _me.id) return _me;
    return _blocked.contains(id) ? null : _profiles[id];
  }

  @override
  ProfileLinks get profileLinks => _links;

  @override
  SharedProfileCard? get puppyCard => _puppyCard;

  @override
  SharedProfileCard? linkedCard(Profile profile) {
    if (profile.id != _me.id) return profile.linkedCard;
    return _links.showPuppyCard ? _puppyCard : null;
  }

  @override
  Future<void> refreshPuppyCard() async {
    final card = await linkBridge?.readPuppyCard();
    if (_disposed) return;
    _puppyCard = card;
    notifyListeners();
  }

  @override
  Future<void> setShowPuppyCard(bool show) async {
    _links = _links.copyWith(showPuppyCard: show);
    notifyListeners();
    await linkBridge?.saveLinks(_links);
    if (show) await refreshPuppyCard();
  }

  @override
  Future<void> setShareWithPuppy(bool share) async {
    _links = _links.copyWith(shareWithPuppy: share);
    notifyListeners();
    await linkBridge?.saveLinks(_links);
    if (share) {
      await _publishCardIfShared();
    } else {
      await linkBridge?.withdrawCard();
    }
  }

  Future<void> _publishCardIfShared() async {
    if (_links.shareWithPuppy) await linkBridge?.publishCard(_me);
  }

  @override
  SearchFilters? get savedFilters => _savedFilters;

  @override
  Future<void> saveFilters(SearchFilters? filters) async {
    _savedFilters = filters == null || filters.activeCount == 0
        ? null
        : filters.copyWith(query: '');
    notifyListeners();
    await persistFilters?.call(_savedFilters);
  }

  // Favorites ---------------------------------------------------------------

  @override
  bool isFavorite(String profileId) => _favorites.contains(profileId);

  @override
  List<Profile> get favorites => [for (final id in _favorites) ?profile(id)];

  @override
  Future<void> toggleFavorite(String profileId) async {
    if (!_favorites.remove(profileId)) _favorites.add(profileId);
    notifyListeners();
  }

  // Private galleries -------------------------------------------------------

  @override
  GalleryAccess galleryAccess(String profileId) =>
      _gallery[profileId] ?? GalleryAccess.locked;

  @override
  Future<void> requestGallery(String profileId) async {
    if (galleryAccess(profileId) != GalleryAccess.locked) return;
    _gallery[profileId] = GalleryAccess.requested;
    notifyListeners();
    _after(const Duration(seconds: 4), () {
      final owner = profile(profileId);
      if (owner == null) return;
      _gallery[profileId] = GalleryAccess.granted;
      _notify(
        NotificationKind.gallery,
        '${owner.nick} opened a private gallery',
        'You can now see the private photos.',
        profileId,
      );
      notifyListeners();
    });
  }

  // Reporting ---------------------------------------------------------------

  final _reports = <ProfileReport>[];

  @override
  List<ProfileReport> get sentReports => List.unmodifiable(_reports);

  @override
  Future<void> report(
    String profileId,
    ReportReason reason,
    String details,
  ) async {
    // The demo has no moderators; the report is only kept here.
    _reports.insert(
      0,
      ProfileReport(
        profileId: profileId,
        reason: reason,
        details: details.trim(),
        at: DateTime.now(),
      ),
    );
    notifyListeners();
  }

  // Blocking ----------------------------------------------------------------

  @override
  List<Profile> get blockedProfiles => [
    for (final id in _blocked) ?_profiles[id],
  ];

  @override
  Future<void> block(String profileId) async {
    _blocked.add(profileId);
    _favorites.remove(profileId);
    final active = _activeConversationId;
    if (active != null && _conversations[active]?.peerId == profileId) {
      _activeConversationId = null;
    }
    notifyListeners();
  }

  @override
  Future<void> unblock(String profileId) async {
    _blocked.remove(profileId);
    notifyListeners();
  }

  // Meetups -----------------------------------------------------------------

  @override
  List<Meetup> get meetups =>
      _meetups.where((m) => !_blocked.contains(m.authorId)).toList()
        ..sort((a, b) => a.date.compareTo(b.date));

  @override
  Future<void> publishMeetup(MeetupDraft draft) async {
    final meetup = Meetup(
      id: _id('m-'),
      authorId: _me.id,
      kind: draft.kind,
      city: draft.city,
      date: draft.date,
      dayPart: draft.dayPart,
      ageMin: draft.ageMin,
      ageMax: draft.ageMax,
      expectations: draft.expectations,
      description: draft.description,
      createdAt: DateTime.now(),
    );
    _meetups.add(meetup);
    notifyListeners();

    _after(const Duration(seconds: 6), () {
      final candidates = profiles.where((p) => meetup.acceptsAge(p.age));
      final index = _meetups.indexWhere((m) => m.id == meetup.id);
      if (index < 0 || candidates.isEmpty) return;
      final fan = candidates.elementAt(_random.nextInt(candidates.length));
      final current = _meetups[index];
      _meetups[index] = current.copyWith(
        interestedIds: {...current.interestedIds, fan.id},
      );
      if (_settings.meetupNotifications) {
        _notify(
          NotificationKind.meetup,
          '${fan.nick} is interested',
          '${meetup.kind.label} in ${meetup.city}',
          fan.id,
        );
      }
      notifyListeners();
    });
  }

  @override
  Future<void> deleteMeetup(String meetupId) async {
    _meetups.removeWhere((m) => m.id == meetupId && m.authorId == _me.id);
    notifyListeners();
  }

  @override
  Future<bool> toggleInterest(String meetupId) async {
    final index = _meetups.indexWhere((m) => m.id == meetupId);
    if (index < 0) return false;
    final meetup = _meetups[index];
    if (meetup.authorId == _me.id || !meetup.acceptsAge(_me.age)) return false;

    final interested = {...meetup.interestedIds};
    final joining = interested.add(_me.id);
    if (!joining) interested.remove(_me.id);
    _meetups[index] = meetup.copyWith(interestedIds: interested);
    notifyListeners();

    if (joining) {
      _after(const Duration(seconds: 5), () {
        if (profile(meetup.authorId) == null) return;
        final still = _meetups.any(
          (m) => m.id == meetupId && m.interestedIds.contains(_me.id),
        );
        if (!still) return;
        final id = _conversationIdFor(meetup.authorId);
        _receive(id, 'Saw you are interested in my meetup. Tell me more?');
      });
    }
    return true;
  }

  // Messages ----------------------------------------------------------------

  String _conversationIdFor(String peerId) {
    final id = 'c-$peerId';
    _conversations.putIfAbsent(id, () => Conversation(id: id, peerId: peerId));
    return id;
  }

  bool _visible(Conversation c) => !_blocked.contains(c.peerId);

  @override
  List<Conversation> get conversations =>
      _conversations.values
          .where((c) => _visible(c) && c.messages.isNotEmpty)
          .toList()
        ..sort(
          (a, b) => b.lastMessage!.sentAt.compareTo(a.lastMessage!.sentAt),
        );

  @override
  Conversation? conversation(String id) {
    final c = _conversations[id];
    return c != null && _visible(c) ? c : null;
  }

  @override
  int get unreadMessages =>
      conversations.fold(0, (sum, c) => sum + c.unreadCount);

  @override
  String? get activeConversationId => _activeConversationId;

  @override
  Future<void> setActiveConversation(String? conversationId) async {
    if (_activeConversationId == conversationId) return;
    _activeConversationId = conversationId;
    if (conversationId != null) _markConversationRead(conversationId);
    notifyListeners();
  }

  void _markConversationRead(String id) {
    final c = _conversations[id];
    if (c == null) return;
    _conversations[id] = c.copyWith(
      messages: [
        for (final m in c.messages)
          m.fromMe ? m : m.withStatus(MessageStatus.read),
      ],
    );
    for (final (i, n) in _notifications.indexed) {
      if (n.kind == NotificationKind.message && n.profileId == c.peerId) {
        _notifications[i] = n.markedRead();
      }
    }
  }

  @override
  Future<String> ensureConversation(String peerId) async =>
      _conversationIdFor(peerId);

  @override
  Future<void> sendText(String conversationId, String text) async {
    final body = text.trim();
    if (body.isEmpty) return;
    _send(conversationId, text: body);
  }

  @override
  Future<void> sendPhoto(String conversationId, {bool explicit = false}) async {
    _send(
      conversationId,
      photo: explicit
          ? demoPrivatePhoto(_nextPhoto++)
          : demoMoodPhoto(_nextPhoto++),
      explicit: explicit,
    );
  }

  @override
  Future<void> revealPhoto(String conversationId, String messageId) async {
    final c = conversation(conversationId);
    if (c == null) return;
    _conversations[conversationId] = c.copyWith(
      messages: [
        for (final m in c.messages) m.id == messageId ? m.reveal() : m,
      ],
    );
    notifyListeners();
  }

  void _send(
    String conversationId, {
    String? text,
    VelvetPhoto? photo,
    bool explicit = false,
  }) {
    final c = conversation(conversationId);
    if (c == null) return;
    _conversations[conversationId] = c.copyWith(
      messages: [
        ...c.messages,
        ChatMessage(
          id: _id('msg-'),
          fromMe: true,
          sentAt: DateTime.now(),
          status: MessageStatus.sent,
          text: text,
          photo: photo,
          explicit: explicit,
        ),
      ],
    );
    notifyListeners();
    _simulatePeer(conversationId, explicit: explicit);
  }

  void _setOwnStatus(String conversationId, MessageStatus wanted) {
    // Without read receipts nobody's "read" shows, the user's own included.
    final status = !_settings.readReceipts && wanted == MessageStatus.read
        ? MessageStatus.delivered
        : wanted;
    final c = _conversations[conversationId];
    if (c == null) return;
    _conversations[conversationId] = c.copyWith(
      messages: [
        for (final m in c.messages)
          m.fromMe && m.status.index < status.index ? m.withStatus(status) : m,
      ],
    );
    notifyListeners();
  }

  void _simulatePeer(String id, {bool explicit = false}) {
    final peerId = _conversations[id]!.peerId;
    final online = _profiles[peerId]?.online ?? false;
    final readDelay = online ? 1500 : 7000;

    _after(const Duration(milliseconds: 500), () {
      _setOwnStatus(id, MessageStatus.delivered);
    });
    // Anything sent while a reply is on its way is covered by that reply.
    if (!_replying.add(id)) {
      _after(Duration(milliseconds: readDelay), () {
        _setOwnStatus(id, MessageStatus.read);
      });
      return;
    }
    _after(Duration(milliseconds: readDelay), () {
      if (conversation(id) == null) return;
      final p = _profiles[peerId];
      if (p != null && !p.online) {
        _profiles[peerId] = p.copyWith(online: true, lastSeen: DateTime.now());
      }
      _setOwnStatus(id, MessageStatus.read);
    });
    final typingAt = readDelay + 700;
    _after(Duration(milliseconds: typingAt), () => _setTyping(id, true));
    _after(Duration(milliseconds: typingAt + 1800 + _random.nextInt(1600)), () {
      _replying.remove(id);
      _setTyping(id, false);
      _receive(id, demoReplies[_random.nextInt(demoReplies.length)]);
      // A naughty picture gets one back, blurred until the user looks.
      if (explicit) {
        _receive(
          id,
          null,
          photo: demoPrivatePhoto(_nextPhoto++),
          explicit: true,
        );
      }
    });
  }

  void _setTyping(String id, bool typing) {
    final c = conversation(id);
    if (c == null) return;
    _conversations[id] = c.copyWith(peerTyping: typing);
    notifyListeners();
  }

  void _receive(
    String id,
    String? text, {
    VelvetPhoto? photo,
    bool explicit = false,
  }) {
    final c = conversation(id);
    if (c == null) return;
    if (explicit && photo != null) {
      final allowed = switch (_settings.explicitFrom) {
        PhotoPermission.everyone => true,
        PhotoPermission.chatted => c.messages.any((m) => m.fromMe),
        PhotoPermission.nobody => false,
      };
      if (!allowed) {
        final nick = _profiles[c.peerId]?.nick ?? 'Someone';
        text = '$nick wanted to send you an explicit photo. Your privacy '
            'settings kept it out.';
        photo = null;
        explicit = false;
      }
    }
    final active = _activeConversationId == id;
    _conversations[id] = c.copyWith(
      messages: [
        ...c.messages,
        ChatMessage(
          id: _id('msg-'),
          fromMe: false,
          sentAt: DateTime.now(),
          status: active ? MessageStatus.read : MessageStatus.delivered,
          text: text,
          photo: photo,
          explicit: explicit,
        ),
      ],
    );
    final peer = _profiles[c.peerId];
    if (!active && peer != null && _settings.messageNotifications) {
      _notify(
        NotificationKind.message,
        peer.nick,
        text ?? (explicit ? 'Sent you a private photo' : 'Sent you a photo'),
        peer.id,
      );
    }
    notifyListeners();
  }

  @override
  Future<void> deleteConversation(String conversationId) async {
    _conversations.remove(conversationId);
    _replying.remove(conversationId);
    if (_activeConversationId == conversationId) _activeConversationId = null;
    notifyListeners();
  }

  // Notifications -----------------------------------------------------------

  void _notify(
    NotificationKind kind,
    String title,
    String body,
    String? profileId,
  ) {
    _notifications.insert(
      0,
      VelvetNotification(
        id: _id('n-'),
        kind: kind,
        title: title,
        body: body,
        at: DateTime.now(),
        profileId: profileId,
      ),
    );
  }

  @override
  List<VelvetNotification> get notifications => [
    for (final n in _notifications)
      if (n.profileId == null || !_blocked.contains(n.profileId)) n,
  ];

  @override
  int get unreadNotifications => notifications.where((n) => !n.read).length;

  @override
  Future<void> markNotificationRead(String id) async {
    final index = _notifications.indexWhere((n) => n.id == id);
    if (index < 0) return;
    _notifications[index] = _notifications[index].markedRead();
    notifyListeners();
  }

  @override
  Future<void> markAllNotificationsRead() async {
    for (final (i, n) in _notifications.indexed) {
      _notifications[i] = n.markedRead();
    }
    notifyListeners();
  }
}
