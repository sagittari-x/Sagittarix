import 'package:bcrypt/bcrypt.dart';

import 'store.dart';

/// Test password of every seeded account (local development only).
const seedPassword = 'velvet-test-pass';

/// Fictional test accounts `test0@velvet.test` … `test5@velvet.test`, added
/// only when the store is empty. Never run this against real users.
Future<void> seed(Store store, {int bcryptRounds = 12}) async {
  if ((await store.accounts()).isNotEmpty) return;
  final hash = BCrypt.hashpw(seedPassword, BCrypt.gensalt(logRounds: bcryptRounds));
  for (final (i, p) in _people.indexed) {
    await store.createAccount(
      email: 'test$i@velvet.test',
      passwordHash: hash,
      birthDate: DateTime.utc(p.$2, 3 + i, 10 + i),
      verified: i.isEven,
      profile: {
        'nick': p.$1,
        'gender': p.$3,
        'orientation': p.$4,
        'city': p.$5,
        'about': p.$6,
        'expectations': p.$7,
        'interests': const ['Wine', 'Night walks'],
        'preferences': const ['Discretion'],
        'lookingFor': p.$8,
        'availability': i.isEven ? 'tonight' : 'weekends',
        'role': p.$9,
        'kinks': p.$10,
        'hardLimits': const ['watersports'],
        'photos': [
          {'asset': 'assets/art/portrait_${i.toString().padLeft(2, '0')}.jpg'},
          {'asset': 'assets/art/mood_${(i * 2).toString().padLeft(2, '0')}.jpg'},
        ],
      },
    );
  }
}

const _people = [
  ('Mira', 1994, 'woman', 'bisexual', 'Warszawa',
      'Hungry for a man who takes his time and then doesn\'t.',
      'Drinks first, then your place.', ['oneNight', 'fwb'], 'sub',
      ['powerExchange', 'bondage', 'oral', 'aftercare']),
  ('Kuba', 1990, 'man', 'straight', 'Warszawa',
      'I like it slow, filthy and on your terms.',
      'One night that you replay for a week.', ['oneNight', 'casual'], 'dom',
      ['powerExchange', 'impact', 'edging', 'roughSex']),
  ('Lena', 1997, 'woman', 'pansexual', 'Kraków',
      'Rope, candles and someone who listens to "stop".',
      'Regular play partner.', ['fwb'], 'switchRole',
      ['bondage', 'sensation', 'toys']),
  ('Adam', 1988, 'man', 'gay', 'Wrocław',
      'Discreet, clean, very attentive.',
      'Hotel room, no names.', ['discreet', 'oneNight'], 'sub',
      ['oral', 'anal', 'worship']),
  ('Nika', 1992, 'nonBinary', 'queer', 'Gdańsk',
      'Tease me in chat, finish me in person.',
      'Flirt that turns into more.', ['flirt', 'casual'], 'curious',
      ['praise', 'toys', 'exhibition']),
  ('Ola', 1985, 'woman', 'straight', 'Poznań',
      'Married, bored, very much in the mood.',
      'Afternoons only.', ['discreet', 'fwb'], 'dom',
      ['powerExchange', 'chastity', 'degradation']),
];
