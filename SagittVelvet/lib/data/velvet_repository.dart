import 'package:flutter/foundation.dart';

import 'package:sagittarix_core/sagittarix_core.dart' show SharedProfileCard;

import '../models/models.dart';
import 'profile_links.dart';
import 'search.dart';

/// Everything the UI needs from the portal.
///
/// Reads are synchronous views of the current state, writes are asynchronous
/// and announce their result through [notifyListeners]. The UI only ever sees
/// this class, so the demo can be swapped for a real backend implementation
/// without changing a screen.
abstract class VelvetRepository extends ChangeNotifier {
  // Session
  bool get signedIn;
  Future<void> signIn();

  /// Makes a new account and signs in. Throws [ArgumentError] with the
  /// reason when [registration] is not acceptable (see
  /// [Registration.problem]); a backend must check the age again.
  Future<void> register(Registration registration);
  Future<void> signOut();

  /// True when sign-in needs an e-mail and a password (a real backend);
  /// the demo signs in with one tap through [signIn].
  bool get usesAccounts => false;

  /// Signs in with an account. Throws [ArgumentError] with the reason when
  /// the server refuses.
  Future<void> signInWith(String email, String password) => signIn();

  // Own account
  Profile get me;
  VelvetSettings get settings;
  Future<void> updateProfile(Profile profile);
  Future<void> updateSettings(VelvetSettings settings);
  Future<void> addMyPhoto({required bool private});
  Future<void> removeMyPhoto(VelvetPhoto photo, {required bool private});

  // Cards shared with sagitt.puppy
  ProfileLinks get profileLinks;

  /// The linked card to show on [profile], if any.
  SharedProfileCard? linkedCard(Profile profile);

  /// What sagitt.puppy currently offers, whether shown or not.
  SharedProfileCard? get puppyCard;
  Future<void> refreshPuppyCard();
  Future<void> setShowPuppyCard(bool show);
  Future<void> setShareWithPuppy(bool share);

  // People
  /// Everyone visible to the user: blocked people are left out.
  List<Profile> get profiles;
  Profile? profile(String id);

  double distanceKm(Profile other) => me.location.distanceTo(other.location);

  List<Profile> search(SearchFilters filters) =>
      searchProfiles(profiles, filters, me.location, me: me);

  /// Filters the user wants applied every time; null when none are saved.
  SearchFilters? get savedFilters;
  Future<void> saveFilters(SearchFilters? filters);

  // Favorites
  bool isFavorite(String profileId);
  List<Profile> get favorites;
  Future<void> toggleFavorite(String profileId);

  // Private galleries
  GalleryAccess galleryAccess(String profileId);
  Future<void> requestGallery(String profileId);

  // Reporting
  /// Sends a report to the moderators. A backend must act on urgent ones
  /// ([ReportReason.urgent]) before anything else.
  Future<void> report(String profileId, ReportReason reason, String details);

  /// Reports this user has sent, newest first.
  List<ProfileReport> get sentReports;

  // Blocking
  List<Profile> get blockedProfiles;
  Future<void> block(String profileId);
  Future<void> unblock(String profileId);

  // Meetups
  List<Meetup> get meetups;
  Future<void> publishMeetup(MeetupDraft draft);
  Future<void> deleteMeetup(String meetupId);

  /// Returns false when the meetup does not accept the user.
  Future<bool> toggleInterest(String meetupId);

  // Messages
  /// Conversations with messages, most recent first.
  List<Conversation> get conversations;
  Conversation? conversation(String id);
  int get unreadMessages;

  /// The thread on screen; its incoming messages count as read.
  String? get activeConversationId;
  Future<void> setActiveConversation(String? conversationId);
  Future<String> ensureConversation(String peerId);
  Future<void> sendText(String conversationId, String text);
  /// [explicit]: an intimate photo, blurred for the receiver until they
  /// choose to look.
  Future<void> sendPhoto(String conversationId, {bool explicit = false});

  /// The user chose to look at an explicit photo they received.
  Future<void> revealPhoto(String conversationId, String messageId);
  Future<void> deleteConversation(String conversationId);

  // Notifications
  List<VelvetNotification> get notifications;
  int get unreadNotifications;
  Future<void> markNotificationRead(String id);
  Future<void> markAllNotificationsRead();
}
