// Fictional people for the demo. Every profile is invented and an adult.
import 'dart:math' as math;

import 'package:sagittarix_core/sagittarix_core.dart'
    show SharedCardBadge, SharedProfileCard;

import '../models/models.dart';

typedef _Person = ({
  String nick,
  int age,
  Gender gender,
  SexualOrientation orientation,
  String city,
  String about,
  String expectations,
  List<String> interests,
  Set<ConnectionType> looking,
  Availability availability,
  bool verified,
  bool online,
  bool hasPhotos,
});

_Person _person(
  String nick,
  int age,
  Gender gender,
  SexualOrientation orientation,
  String city,
  String about,
  String expectations,
  List<String> interests,
  Set<ConnectionType> looking,
  Availability availability, {
  bool verified = false,
  bool online = false,
  bool hasPhotos = true,
}) => (
  nick: nick,
  age: age,
  gender: gender,
  orientation: orientation,
  city: city,
  about: about,
  expectations: expectations,
  interests: interests,
  looking: looking,
  availability: availability,
  verified: verified,
  online: online,
  hasPhotos: hasPhotos,
);

const _w = Gender.woman;
const _m = Gender.man;
const _n = Gender.nonBinary;
const _straight = SexualOrientation.straight;
const _gay = SexualOrientation.gay;
const _lesbian = SexualOrientation.lesbian;
const _bi = SexualOrientation.bisexual;
const _pan = SexualOrientation.pansexual;
const _queer = SexualOrientation.queer;
const _night = ConnectionType.oneNight;
const _fwb = ConnectionType.fwb;
const _casual = ConnectionType.casual;
const _flirt = ConnectionType.flirt;
const _discreet = ConnectionType.discreet;

final List<_Person> _people = [
  _person(
    'Scarlett',
    29,
    _w,
    _bi,
    'Warszawa',
    'Late dinners, later conversations. I like people who know what they want and say it kindly.',
    'A spark, a good wine and no promises.',
    ['Wine bars', 'Jazz', 'Night walks'],
    {_night, _flirt},
    Availability.tonight,
    verified: true,
    online: true,
  ),
  _person(
    'Adrian',
    34,
    _m,
    _straight,
    'Warszawa',
    'Architect by day. Off the clock I cook too much and travel too light.',
    'Easy chemistry between two busy lives.',
    ['Cooking', 'Architecture', 'Sailing'],
    {_fwb, _casual},
    Availability.thisWeek,
    verified: true,
    online: true,
  ),
  _person(
    'Noir',
    31,
    _n,
    _pan,
    'Warszawa',
    'Photographer who prefers low light and honest people.',
    'Something intriguing, on our own terms.',
    ['Film photography', 'Techno', 'Galleries'],
    {_flirt, _discreet},
    Availability.flexible,
    online: true,
  ),
  _person(
    'Vera',
    38,
    _w,
    _straight,
    'Warszawa',
    'Divorced, happy and not looking for a second act. Just a very good evening now and then.',
    'Grown-up company, zero drama.',
    ['Opera', 'Tennis', 'Whisky'],
    {_fwb, _discreet},
    Availability.weekends,
    verified: true,
  ),
  _person(
    'Leon',
    27,
    _m,
    _gay,
    'Warszawa',
    'Dancer, coffee snob, shameless flirt.',
    'See where a night out takes us.',
    ['Dance', 'Coffee', 'Vintage'],
    {_night, _casual},
    Availability.tonight,
    online: true,
  ),
  _person(
    'Mira',
    26,
    _w,
    _lesbian,
    'Warszawa',
    'Illustrator with ink on her hands and time on Thursdays.',
    'Slow flirting, fast laughter.',
    ['Illustration', 'Bouldering', 'Vinyl'],
    {_flirt, _casual},
    Availability.thisWeek,
  ),
  _person(
    'Dominik',
    42,
    _m,
    _bi,
    'Warszawa',
    'I travel for work and appreciate discretion as much as good company.',
    'Discreet evenings when I am in town.',
    ['Travel', 'Cigars', 'Classic cars'],
    {_discreet, _night},
    Availability.flexible,
    verified: true,
  ),
  _person(
    'Lune',
    33,
    _w,
    _pan,
    'Warszawa',
    'No photo yet. Curiosity is half the fun, ask me anything.',
    'Words first. The rest may follow.',
    ['Poetry', 'Astronomy', 'Tea'],
    {_flirt},
    Availability.flexible,
    hasPhotos: false,
  ),
  _person(
    'Iga',
    30,
    _w,
    _bi,
    'Kraków',
    'Old town by night is my favourite place to get a little lost.',
    'A secret worth keeping.',
    ['Cocktails', 'Theatre', 'Salsa'],
    {_night, _discreet},
    Availability.tonight,
    verified: true,
    online: true,
  ),
  _person(
    'Marcel',
    36,
    _m,
    _straight,
    'Kraków',
    'Chef with unsocial hours and very social evenings off.',
    'Regular meetups, good food included.',
    ['Cooking', 'Motorbikes', 'Blues'],
    {_fwb},
    Availability.weekends,
    online: true,
  ),
  _person(
    'Sasza',
    28,
    _n,
    _queer,
    'Kraków',
    'DJ, tattoo collector, excellent listener.',
    'Dance floor first, questions later.',
    ['DJ sets', 'Tattoos', 'Thrifting'],
    {_night, _flirt},
    Availability.thisWeek,
  ),
  _person(
    'Helena',
    45,
    _w,
    _straight,
    'Kraków',
    'Confident, curious and entirely uninterested in small talk.',
    'An elegant affair of the mind and more.',
    ['Literature', 'Pilates', 'Champagne'],
    {_casual, _discreet},
    Availability.weekends,
    verified: true,
  ),
  _person(
    'Oskar',
    25,
    _m,
    _bi,
    'Wrocław',
    'Musician. Yes, I will play you something. No, it is not about you. Yet.',
    'Spontaneous nights and good stories.',
    ['Guitar', 'Festivals', 'Climbing'],
    {_night, _casual},
    Availability.tonight,
    online: true,
  ),
  _person(
    'Nadia',
    32,
    _w,
    _straight,
    'Wrocław',
    'Lawyer who leaves the arguments at the office.',
    'A no-strings friend with great taste.',
    ['Yoga', 'Wine', 'City breaks'],
    {_fwb, _flirt},
    Availability.thisWeek,
    verified: true,
  ),
  _person(
    'Kaja',
    24,
    _w,
    _lesbian,
    'Wrocław',
    'Student of everything, mostly of people.',
    'Flirting over cheap wine and big ideas.',
    ['Philosophy', 'Roller skates', 'Indie'],
    {_flirt, _casual},
    Availability.flexible,
    hasPhotos: false,
  ),
  _person(
    'Tytus',
    39,
    _m,
    _gay,
    'Gdańsk',
    'Sea air, strong coffee, soft spot for confident men.',
    'Weekends by the sea, nothing to explain.',
    ['Sailing', 'Running', 'Design'],
    {_fwb, _discreet},
    Availability.weekends,
    verified: true,
    online: true,
  ),
  _person(
    'Ewa',
    35,
    _w,
    _bi,
    'Gdańsk',
    'I work with numbers and play with everything else.',
    'Chemistry you can feel from across the bar.',
    ['Swimming', 'Sushi', 'Live music'],
    {_night, _fwb},
    Availability.thisWeek,
  ),
  _person(
    'Rafael',
    30,
    _m,
    _straight,
    'Gdańsk',
    'Half Spanish, fully unapologetic about dancing in the kitchen.',
    'Warm nights, no expectations.',
    ['Bachata', 'Surfing', 'Tapas'],
    {_night, _casual},
    Availability.tonight,
    online: true,
  ),
  _person(
    'Aurora',
    41,
    _w,
    _pan,
    'Poznań',
    'Gallery owner. I collect beautiful things and memorable evenings.',
    'Refined company, private moments.',
    ['Art', 'Perfume', 'Travel'],
    {_discreet, _casual},
    Availability.flexible,
    verified: true,
  ),
  _person(
    'Filo',
    29,
    _n,
    _bi,
    'Poznań',
    'Game designer with a talent for playful conversation.',
    'Playful, curious and unhurried.',
    ['Board games', 'Anime', 'Cycling'],
    {_flirt, _fwb},
    Availability.thisWeek,
    online: true,
  ),
  _person(
    'Kamil',
    47,
    _m,
    _straight,
    'Łódź',
    'Film producer. I have seen every plot twist and still enjoy a good one.',
    'A leading role for one evening.',
    ['Cinema', 'Bourbon', 'Boxing'],
    {_night, _discreet},
    Availability.weekends,
    verified: true,
  ),
  _person(
    'Roza',
    27,
    _w,
    _straight,
    'Łódź',
    'Fashion student, night owl, terrible at texting back unless you are interesting.',
    'Be interesting.',
    ['Fashion', 'Clubs', 'Polaroids'],
    {_flirt, _night},
    Availability.tonight,
    online: true,
  ),
  _person(
    'Bruno',
    33,
    _m,
    _gay,
    'Katowice',
    'Engineer with a soft voice and strong opinions on techno.',
    'A friend for the after-party and after.',
    ['Techno', 'Gym', 'Ramen'],
    {_fwb, _night},
    Availability.thisWeek,
  ),
  _person(
    'Dalia',
    37,
    _w,
    _bi,
    'Katowice',
    'Doctor on call for everyone but herself. Tonight, that changes.',
    'Time off, well spent.',
    ['Hiking', 'Red wine', 'Podcasts'],
    {_casual, _discreet},
    Availability.flexible,
    verified: true,
    online: true,
  ),
];

const _preferenceSets = [
  ['Discretion', 'Good conversation first'],
  ['No strings', 'Spontaneity'],
  ['Respect for boundaries', 'Slow burn'],
  ['Mutual attraction', 'Honesty up front'],
  ['Great manners', 'A sense of humour'],
];

/// Invented sagitt.puppy cards, to show how a linked profile looks.
SharedProfileCard? _demoPuppyCard(int i, String nick, DateTime now) {
  final (level, title, badges) = switch (i) {
    0 => (12, 'Night owl', ['Seven-day streak', 'Early finisher']),
    3 => (21, 'Disciplined', ['Thirty-day streak', 'Goal keeper', 'Regular']),
    9 => (6, 'Getting started', ['First step']),
    _ => (0, '', const <String>[]),
  };
  if (level == 0) return null;
  return SharedProfileCard(
    owner: 'puppy',
    appName: 'sagitt.puppy',
    name: nick,
    title: title,
    level: level,
    badges: [for (final badge in badges) SharedCardBadge(title: badge)],
    updatedAt: now,
  );
}

String _two(int n) => n.toString().padLeft(2, '0');

VelvetPhoto demoMoodPhoto(int n) =>
    VelvetPhoto.asset('assets/art/mood_${_two(n % 16)}.jpg');

VelvetPhoto demoPrivatePhoto(int n) =>
    VelvetPhoto.asset('assets/art/private_${_two(n % 6)}.jpg');

Profile seedMe(DateTime now) => Profile(
  id: 'me',
  nick: 'Nocturne',
  age: 31,
  gender: Gender.woman,
  orientation: SexualOrientation.bisexual,
  city: 'Warszawa',
  location: velvetCities['Warszawa']!,
  about: 'Night person with a weakness for good stories.',
  expectations: 'Good company, no complications.',
  interests: const ['Cocktails', 'Cinema', 'Night walks'],
  preferences: const ['Discretion', 'Honesty up front'],
  lookingFor: const {ConnectionType.flirt, ConnectionType.fwb},
  availability: Availability.thisWeek,
  photos: [
    const VelvetPhoto.asset('assets/art/portrait_me.jpg'),
    demoMoodPhoto(0),
  ],
  privatePhotos: [demoPrivatePhoto(0)],
  verified: true,
  online: true,
  lastSeen: now,
  role: KinkRole.sub,
  kinks: const {
    Kink.powerExchange,
    Kink.bondage,
    Kink.impact,
    Kink.edging,
    Kink.oral,
    Kink.degradation,
    Kink.toys,
    Kink.aftercare,
  },
  hardLimits: const {Kink.watersports, Kink.sharing},
);

/// What the demo people are into, handed out in turn.
const _kinkSets = <(KinkRole, Set<Kink>, Set<Kink>)>[
  (
    KinkRole.dom,
    {
      Kink.powerExchange,
      Kink.bondage,
      Kink.impact,
      Kink.edging,
      Kink.degradation,
      Kink.oral,
      Kink.toys,
    },
    {Kink.watersports},
  ),
  (
    KinkRole.switchRole,
    {Kink.roughSex, Kink.oral, Kink.anal, Kink.toys, Kink.group, Kink.voyeur},
    {Kink.petPlay, Kink.feminization},
  ),
  (
    KinkRole.sub,
    {
      Kink.chastity,
      Kink.edging,
      Kink.feminization,
      Kink.pegging,
      Kink.latex,
      Kink.degradation,
    },
    {Kink.impact},
  ),
  (
    KinkRole.curious,
    {Kink.sensation, Kink.oral, Kink.worship, Kink.toys, Kink.aftercare},
    {Kink.anal, Kink.degradation, Kink.watersports},
  ),
  (
    KinkRole.dom,
    {
      Kink.latex,
      Kink.pegging,
      Kink.chastity,
      Kink.powerExchange,
      Kink.sharing,
      Kink.cumPlay,
    },
    {Kink.roughSex},
  ),
  (
    KinkRole.sub,
    {
      Kink.deepthroat,
      Kink.roughSex,
      Kink.degradation,
      Kink.cumPlay,
      Kink.anal,
      Kink.group,
    },
    {Kink.praise},
  ),
  (
    KinkRole.switchRole,
    {Kink.roleplay, Kink.petPlay, Kink.bondage, Kink.praise, Kink.aftercare},
    {Kink.group, Kink.sharing},
  ),
  (
    KinkRole.dom,
    {
      Kink.impact,
      Kink.bondage,
      Kink.exhibition,
      Kink.watersports,
      Kink.roughSex,
    },
    {Kink.feminization},
  ),
];

List<Profile> seedProfiles(DateTime now) => [
  for (final (i, p) in _people.indexed) _profile(i, p, now),
];

Profile _profile(int i, _Person p, DateTime now) {
  final random = math.Random(i * 31 + 7);
  final centre = velvetCities[p.city]!;
  return Profile(
    id: 'p$i',
    nick: p.nick,
    age: p.age,
    gender: p.gender,
    orientation: p.orientation,
    city: p.city,
    // Somewhere around the city, never an exact address.
    location: GeoPoint(
      centre.lat + (random.nextDouble() - .5) * .12,
      centre.lng + (random.nextDouble() - .5) * .18,
    ),
    about: p.about,
    expectations: p.expectations,
    interests: p.interests,
    preferences: _preferenceSets[i % _preferenceSets.length],
    lookingFor: p.looking,
    availability: p.availability,
    photos: p.hasPhotos
        ? [
            VelvetPhoto.asset('assets/art/portrait_${_two(i)}.jpg'),
            for (var n = 1; n <= 2 + i % 3; n++) demoMoodPhoto(i * 3 + n),
          ]
        : const [],
    privatePhotos: i % 4 == 3
        ? const []
        : [for (var n = 0; n < 3; n++) demoPrivatePhoto(i + n)],
    verified: p.verified,
    online: p.online,
    lastSeen: now.subtract(
      p.online ? Duration.zero : Duration(minutes: 25 + i * 37),
    ),
    linkedCard: _demoPuppyCard(i, p.nick, now),
    role: _kinkSets[i % _kinkSets.length].$1,
    kinks: _kinkSets[i % _kinkSets.length].$2,
    hardLimits: _kinkSets[i % _kinkSets.length].$3,
  );
}

List<Meetup> seedMeetups(DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  Meetup meetup(
    int n,
    String author,
    MeetupKind kind,
    String city,
    int inDays,
    DayPart part,
    int ageMin,
    int ageMax,
    String expectations,
    String description, [
    Set<String> interested = const {},
  ]) => Meetup(
    id: 'm$n',
    authorId: author,
    kind: kind,
    city: city,
    date: today.add(Duration(days: inDays)),
    dayPart: part,
    ageMin: ageMin,
    ageMax: ageMax,
    expectations: expectations,
    description: description,
    createdAt: now.subtract(Duration(hours: n * 3 + 1)),
    interestedIds: interested,
  );

  return [
    meetup(
      1,
      'p0',
      MeetupKind.drinks,
      'Warszawa',
      0,
      DayPart.evening,
      27,
      42,
      'Confidence and good manners',
      'A corner table, two glasses of something red. If we click, the night is ours.',
      {'p1', 'p6'},
    ),
    meetup(
      2,
      'p1',
      MeetupKind.dinner,
      'Warszawa',
      2,
      DayPart.evening,
      25,
      40,
      'Appetite for food and conversation',
      'I cook, you bring the wine. Dessert is open to negotiation.',
      {'p3'},
    ),
    meetup(
      3,
      'p8',
      MeetupKind.dancing,
      'Kraków',
      1,
      DayPart.lateNight,
      23,
      38,
      'Comfortable shoes, open mind',
      'Salsa until they turn the lights on. After that, we will see.',
      {'p10'},
    ),
    meetup(
      4,
      'p15',
      MeetupKind.getaway,
      'Gdańsk',
      4,
      DayPart.flexible,
      30,
      50,
      'Discretion, sea air, no plans',
      'A quiet apartment by the water for the weekend.',
    ),
    meetup(
      5,
      'p19',
      MeetupKind.eveningIn,
      'Poznań',
      3,
      DayPart.evening,
      24,
      39,
      'Playfulness',
      'Board games, takeaway and whatever comes next.',
      {'p18'},
    ),
    meetup(
      6,
      'p4',
      MeetupKind.surprise,
      'Warszawa',
      1,
      DayPart.lateNight,
      22,
      36,
      'Say yes first, ask later',
      'I pick the place, you pick the ending.',
    ),
  ];
}

List<Conversation> seedConversations(DateTime now) {
  ChatMessage text(
    int id,
    bool fromMe,
    int minutesAgo,
    String body, {
    bool read = true,
  }) => ChatMessage(
    id: 's$id',
    fromMe: fromMe,
    sentAt: now.subtract(Duration(minutes: minutesAgo)),
    status: read ? MessageStatus.read : MessageStatus.delivered,
    text: body,
  );

  return [
    Conversation(
      id: 'c-p0',
      peerId: 'p0',
      messages: [
        text(1, true, 64, 'That corner table sounds dangerous.'),
        text(2, false, 58, 'Only if you are good company.'),
        text(3, true, 51, 'I have excellent references.'),
        text(4, false, 6, 'Then prove it. Are you free tonight?', read: false),
      ],
    ),
    Conversation(
      id: 'c-p2',
      peerId: 'p2',
      messages: [
        text(5, false, 300, 'Your taste in cinema is suspiciously good.'),
        text(6, true, 280, 'Suspicious is my favourite genre.'),
      ],
    ),
    Conversation(
      id: 'c-p8',
      peerId: 'p8',
      messages: [
        text(
          7,
          false,
          1500,
          'If you are ever in Kraków, I know a bar with no sign on the door.',
        ),
      ],
    ),
  ];
}

List<VelvetNotification> seedNotifications(DateTime now) => [
  VelvetNotification(
    id: 'n1',
    kind: NotificationKind.message,
    title: 'Scarlett',
    body: 'Then prove it. Are you free tonight?',
    at: now.subtract(const Duration(minutes: 6)),
    profileId: 'p0',
  ),
  VelvetNotification(
    id: 'n2',
    kind: NotificationKind.gallery,
    title: 'Vera opened her private gallery',
    body: 'You can now see her private photos.',
    at: now.subtract(const Duration(hours: 3)),
    profileId: 'p3',
    read: true,
  ),
];

const demoReplies = [
  'Mmm, go on. You have my attention.',
  'I like how you think.',
  'Careful, I might take you up on that.',
  'Tell me where and when.',
  'You are more interesting than your profile lets on.',
  'That made me smile. What are you doing later?',
  'I was hoping you would say that.',
  'Bold. I approve.',
];
