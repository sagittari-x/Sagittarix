// Domain model of Sagitt.Velvet. Plain immutable classes without UI, so a
// real backend can map its rows onto them without touching the UI.
import 'dart:math' as math;

import 'package:sagittarix_core/sagittarix_core.dart' show SharedProfileCard;

const minimumAge = 18;

/// Full years between [birth] and [today].
int ageOn(DateTime birth, DateTime today) {
  var years = today.year - birth.year;
  if (today.month < birth.month ||
      (today.month == birth.month && today.day < birth.day)) {
    years--;
  }
  return years;
}

/// What a new account starts with. The age comes from the birth date, never
/// from a number someone types.
class Registration {
  const Registration({
    required this.nick,
    required this.birthDate,
    required this.gender,
    required this.orientation,
    required this.city,
    required this.lookingFor,
    this.role,
    this.acceptedRules = false,
    this.email = '',
    this.password = '',
  });

  /// Only a real backend uses these; the server checks them.
  final String email;
  final String password;

  final String nick;
  final DateTime birthDate;
  final Gender gender;
  final SexualOrientation orientation;
  final String city;
  final Set<ConnectionType> lookingFor;
  final KinkRole? role;

  /// Consent, no minors, limits are respected, no pictures of anyone
  /// without their yes.
  final bool acceptedRules;

  /// Why the account cannot be made, or null when it can.
  String? problem(DateTime today) {
    if (nick.trim().length < 2) return 'Pick a nickname.';
    if (ageOn(birthDate, today) < minimumAge) {
      return 'Sagitt.Velvet is for adults only.';
    }
    if (!velvetCities.containsKey(city)) return 'Pick your city.';
    if (lookingFor.isEmpty) return 'Say what you are looking for.';
    if (!acceptedRules) return 'Accept the house rules to come in.';
    return null;
  }
}
const maximumAge = 70;

enum Gender {
  woman('Woman'),
  man('Man'),
  nonBinary('Non-binary');

  const Gender(this.label);
  final String label;
}

enum SexualOrientation {
  straight('Straight'),
  gay('Gay'),
  lesbian('Lesbian'),
  bisexual('Bisexual'),
  pansexual('Pansexual'),
  queer('Queer');

  const SexualOrientation(this.label);
  final String label;
}

enum ConnectionType {
  oneNight('One night'),
  fwb('Friends with benefits'),
  casual('Casual dating'),
  flirt('Flirt & chat'),
  discreet('Discreet connection');

  const ConnectionType(this.label);
  final String label;
}

enum Availability {
  tonight('Tonight'),
  thisWeek('This week'),
  weekends('Weekends'),
  flexible('Flexible'),
  notNow('Not right now');

  const Availability(this.label);
  final String label;
}

enum MeetupKind {
  drinks('Drinks'),
  dinner('Dinner'),
  dancing('Night out'),
  eveningIn('Evening in'),
  getaway('Weekend getaway'),
  surprise('Surprise me'),
  hookup('Straight to bed'),
  hotel('Hotel room'),
  playSession('Play session'),
  kinkClub('Kink club night');

  const MeetupKind(this.label);
  final String label;
}

/// What someone takes in play.
enum KinkRole {
  dom('Dom'),
  sub('sub'),
  switchRole('Switch'),
  curious('Curious');

  const KinkRole(this.label);
  final String label;
}

/// What someone is into, or will never do (hard limits). Breath play and
/// anything with minors are not on the list and never will be.
enum Kink {
  powerExchange('Dom/sub'),
  bondage('Bondage & rope'),
  impact('Spanking & impact'),
  chastity('Chastity & denial'),
  edging('Edging & orgasm control'),
  oral('Oral'),
  deepthroat('Deepthroat'),
  anal('Anal'),
  pegging('Pegging'),
  toys('Toys'),
  roughSex('Rough sex'),
  degradation('Degradation & dirty talk'),
  praise('Praise'),
  feminization('Feminization'),
  petPlay('Pet play'),
  latex('Latex & leather'),
  roleplay('Roleplay'),
  cumPlay('Cum play'),
  watersports('Watersports'),
  group('Threesomes & groups'),
  sharing('Sharing & cuckolding'),
  exhibition('Showing off (consenting eyes only)'),
  voyeur('Watching'),
  sensation('Blindfolds & sensation'),
  worship('Body worship'),
  aftercare('Aftercare cuddles');

  const Kink(this.label);
  final String label;
}

/// How well two people fit in bed, 0–100, or null when either has not
/// said what they are into. A kink of one that is a hard limit of the other
/// is a clash and caps the score at 0.
int? kinkMatch(Profile me, Profile them) {
  if (me.kinks.isEmpty || them.kinks.isEmpty) return null;
  if (kinkClashes(me, them).isNotEmpty) return 0;
  final shared = me.kinks.intersection(them.kinks).length;
  final union = me.kinks.union(them.kinks).length;
  var score = (100 * shared / union).round();
  final a = me.role, b = them.role;
  final complements =
      (a == KinkRole.dom && b == KinkRole.sub) ||
      (a == KinkRole.sub && b == KinkRole.dom) ||
      (a == KinkRole.switchRole && b != null) ||
      (b == KinkRole.switchRole && a != null);
  if (complements) score += 20;
  if (a != null && a == b && a != KinkRole.switchRole && a != KinkRole.curious) {
    score -= 15; // two Doms or two subs
  }
  return score.clamp(0, 100);
}

/// Kinks one wants that the other will never do.
Set<Kink> kinkClashes(Profile me, Profile them) => {
  ...me.kinks.intersection(them.hardLimits),
  ...them.kinks.intersection(me.hardLimits),
};

enum DayPart {
  afternoon('Afternoon'),
  evening('Evening'),
  lateNight('Late night'),
  flexible('Any time');

  const DayPart(this.label);
  final String label;
}

enum GalleryAccess { locked, requested, granted }

/// Why someone is reported. Underage and non-consensual go to the top of
/// the moderators' queue.
enum ReportReason {
  underage('Looks under 18'),
  nonConsensual('Pictures or content without consent'),
  harassment('Harassment or threats'),
  fake('Fake profile or scam'),
  spam('Spam or selling'),
  other('Something else');

  const ReportReason(this.label);
  final String label;

  bool get urgent => this == underage || this == nonConsensual;
}

/// A report sent to the moderators.
class ProfileReport {
  const ProfileReport({
    required this.profileId,
    required this.reason,
    required this.details,
    required this.at,
  });

  final String profileId;
  final ReportReason reason;
  final String details;
  final DateTime at;
}

enum MessageStatus { sent, delivered, read }

enum NotificationKind { message, meetup, gallery }

class GeoPoint {
  const GeoPoint(this.lat, this.lng);

  final double lat;
  final double lng;

  /// Great-circle distance in kilometres.
  double distanceTo(GeoPoint other) {
    double rad(double degrees) => degrees * math.pi / 180;
    final dLat = rad(other.lat - lat);
    final dLng = rad(other.lng - lng);
    final a =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(lat)) *
            math.cos(rad(other.lat)) *
            math.pow(math.sin(dLng / 2), 2);
    return 6371 * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }
}

const velvetCities = <String, GeoPoint>{
  'Warszawa': GeoPoint(52.2297, 21.0122),
  'Kraków': GeoPoint(50.0647, 19.9450),
  'Wrocław': GeoPoint(51.1079, 17.0385),
  'Gdańsk': GeoPoint(54.3520, 18.6466),
  'Poznań': GeoPoint(52.4064, 16.9252),
  'Łódź': GeoPoint(51.7592, 19.4560),
  'Katowice': GeoPoint(50.2649, 19.0238),
};

/// A picture: bundled with the app in the demo, hosted with a backend.
class VelvetPhoto {
  const VelvetPhoto.asset(String this.asset) : url = null;
  const VelvetPhoto.network(String this.url) : asset = null;

  final String? asset;
  final String? url;

  @override
  bool operator ==(Object other) =>
      other is VelvetPhoto && other.asset == asset && other.url == url;

  @override
  int get hashCode => Object.hash(asset, url);
}

class Profile {
  const Profile({
    required this.id,
    required this.nick,
    required this.age,
    required this.gender,
    required this.orientation,
    required this.city,
    required this.location,
    required this.about,
    required this.expectations,
    required this.interests,
    required this.preferences,
    required this.lookingFor,
    required this.availability,
    required this.photos,
    required this.privatePhotos,
    required this.verified,
    required this.online,
    required this.lastSeen,
    this.linkedCard,
    this.role,
    this.kinks = const {},
    this.hardLimits = const {},
  }) : assert(age >= minimumAge);

  final String id;
  final String nick;
  final int age;
  final Gender gender;
  final SexualOrientation orientation;
  final String city;
  final GeoPoint location;
  final String about;

  /// One line shown on the profile card.
  final String expectations;
  final List<String> interests;
  final List<String> preferences;
  final Set<ConnectionType> lookingFor;
  final Availability availability;

  /// The first photo is the main one.
  final List<VelvetPhoto> photos;
  final List<VelvetPhoto> privatePhotos;
  final bool verified;
  final bool online;
  final DateTime lastSeen;

  /// A card from another Sagittarix app this person chose to show.
  final SharedProfileCard? linkedCard;

  /// What they take in play; null when they don't say.
  final KinkRole? role;
  final Set<Kink> kinks;

  /// Never, with nobody. Shown on the profile, respected by matching.
  final Set<Kink> hardLimits;

  VelvetPhoto? get mainPhoto => photos.isEmpty ? null : photos.first;

  Profile copyWith({
    String? nick,
    int? age,
    Gender? gender,
    SexualOrientation? orientation,
    String? city,
    GeoPoint? location,
    String? about,
    String? expectations,
    List<String>? interests,
    List<String>? preferences,
    Set<ConnectionType>? lookingFor,
    Availability? availability,
    List<VelvetPhoto>? photos,
    List<VelvetPhoto>? privatePhotos,
    bool? online,
    DateTime? lastSeen,
    Object? role = _keep,
    Set<Kink>? kinks,
    Set<Kink>? hardLimits,
  }) => Profile(
    id: id,
    nick: nick ?? this.nick,
    age: age ?? this.age,
    gender: gender ?? this.gender,
    orientation: orientation ?? this.orientation,
    city: city ?? this.city,
    location: location ?? this.location,
    about: about ?? this.about,
    expectations: expectations ?? this.expectations,
    interests: interests ?? this.interests,
    preferences: preferences ?? this.preferences,
    lookingFor: lookingFor ?? this.lookingFor,
    availability: availability ?? this.availability,
    photos: photos ?? this.photos,
    privatePhotos: privatePhotos ?? this.privatePhotos,
    verified: verified,
    online: online ?? this.online,
    lastSeen: lastSeen ?? this.lastSeen,
    linkedCard: linkedCard,
    role: identical(role, _keep) ? this.role : role as KinkRole?,
    kinks: kinks ?? this.kinks,
    hardLimits: hardLimits ?? this.hardLimits,
  );
}

const _keep = Object();

class Meetup {
  const Meetup({
    required this.id,
    required this.authorId,
    required this.kind,
    required this.city,
    required this.date,
    required this.dayPart,
    required this.ageMin,
    required this.ageMax,
    required this.expectations,
    required this.description,
    required this.createdAt,
    this.interestedIds = const {},
  });

  final String id;
  final String authorId;
  final MeetupKind kind;
  final String city;
  final DateTime date;
  final DayPart dayPart;
  final int ageMin;
  final int ageMax;
  final String expectations;
  final String description;
  final DateTime createdAt;
  final Set<String> interestedIds;

  bool acceptsAge(int age) => age >= ageMin && age <= ageMax;

  Meetup copyWith({Set<String>? interestedIds}) => Meetup(
    id: id,
    authorId: authorId,
    kind: kind,
    city: city,
    date: date,
    dayPart: dayPart,
    ageMin: ageMin,
    ageMax: ageMax,
    expectations: expectations,
    description: description,
    createdAt: createdAt,
    interestedIds: interestedIds ?? this.interestedIds,
  );
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.fromMe,
    required this.sentAt,
    required this.status,
    this.text,
    this.photo,
    this.explicit = false,
    this.revealed = false,
  }) : assert(text != null || photo != null);

  final String id;
  final bool fromMe;
  final DateTime sentAt;
  final MessageStatus status;
  final String? text;
  final VelvetPhoto? photo;

  /// An intimate photo: the receiver sees it blurred until they choose to
  /// look.
  final bool explicit;

  /// The receiver chose to look at this explicit photo.
  final bool revealed;

  ChatMessage withStatus(MessageStatus value) => ChatMessage(
    id: id,
    fromMe: fromMe,
    sentAt: sentAt,
    status: value,
    text: text,
    photo: photo,
    explicit: explicit,
    revealed: revealed,
  );

  ChatMessage reveal() => ChatMessage(
    id: id,
    fromMe: fromMe,
    sentAt: sentAt,
    status: status,
    text: text,
    photo: photo,
    explicit: explicit,
    revealed: true,
  );
}

class Conversation {
  const Conversation({
    required this.id,
    required this.peerId,
    this.messages = const [],
    this.peerTyping = false,
  });

  final String id;
  final String peerId;

  /// Oldest first.
  final List<ChatMessage> messages;
  final bool peerTyping;

  ChatMessage? get lastMessage => messages.isEmpty ? null : messages.last;

  int get unreadCount =>
      messages.where((m) => !m.fromMe && m.status != MessageStatus.read).length;

  Conversation copyWith({List<ChatMessage>? messages, bool? peerTyping}) =>
      Conversation(
        id: id,
        peerId: peerId,
        messages: messages ?? this.messages,
        peerTyping: peerTyping ?? this.peerTyping,
      );
}

class VelvetNotification {
  const VelvetNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.at,
    this.profileId,
    this.read = false,
  });

  final String id;
  final NotificationKind kind;
  final String title;
  final String body;
  final DateTime at;
  final String? profileId;
  final bool read;

  VelvetNotification markedRead() => VelvetNotification(
    id: id,
    kind: kind,
    title: title,
    body: body,
    at: at,
    profileId: profileId,
    read: true,
  );
}

/// Who may send the user explicit photos.
enum PhotoPermission {
  everyone('Everyone'),
  chatted('Only people I have written to'),
  nobody('Nobody');

  const PhotoPermission(this.label);
  final String label;
}

class VelvetSettings {
  const VelvetSettings({
    this.animations = true,
    this.messageNotifications = true,
    this.meetupNotifications = true,
    this.showOnline = true,
    this.readReceipts = true,
    this.explicitFrom = PhotoPermission.everyone,
  });

  final bool animations;
  final bool messageNotifications;
  final bool meetupNotifications;

  /// Others see when the user is online.
  final bool showOnline;

  /// Read receipts both ways: off, nobody sees the user read, and the user
  /// does not see others read.
  final bool readReceipts;
  final PhotoPermission explicitFrom;

  VelvetSettings copyWith({
    bool? animations,
    bool? messageNotifications,
    bool? meetupNotifications,
    bool? showOnline,
    bool? readReceipts,
    PhotoPermission? explicitFrom,
  }) => VelvetSettings(
    animations: animations ?? this.animations,
    messageNotifications: messageNotifications ?? this.messageNotifications,
    meetupNotifications: meetupNotifications ?? this.meetupNotifications,
    showOnline: showOnline ?? this.showOnline,
    readReceipts: readReceipts ?? this.readReceipts,
    explicitFrom: explicitFrom ?? this.explicitFrom,
  );
}

/// What a person fills in when posting a meetup.
class MeetupDraft {
  const MeetupDraft({
    required this.kind,
    required this.city,
    required this.date,
    required this.dayPart,
    required this.ageMin,
    required this.ageMax,
    required this.expectations,
    required this.description,
  });

  final MeetupKind kind;
  final String city;
  final DateTime date;
  final DayPart dayPart;
  final int ageMin;
  final int ageMax;
  final String expectations;
  final String description;
}
