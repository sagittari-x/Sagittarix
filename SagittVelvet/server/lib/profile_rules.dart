// What the server accepts. Enum values are the `.name`s of the enums in
// `SagittVelvet/lib/models/models.dart`; keep both in step (a test in the
// app checks it).

const minimumAge = 18;

const genders = {'woman', 'man', 'nonBinary'};
const orientations = {
  'straight', 'gay', 'lesbian', 'bisexual', 'pansexual', 'queer', //
};
const connectionTypes = {'oneNight', 'fwb', 'casual', 'flirt', 'discreet'};
const availabilities = {'tonight', 'thisWeek', 'weekends', 'flexible', 'notNow'};
const kinkRoles = {'dom', 'sub', 'switchRole', 'curious'};
const kinks = {
  'powerExchange', 'bondage', 'impact', 'chastity', 'edging', 'oral',
  'deepthroat', 'anal', 'pegging', 'toys', 'roughSex', 'degradation',
  'praise', 'feminization', 'petPlay', 'latex', 'roleplay', 'cumPlay',
  'watersports', 'group', 'sharing', 'exhibition', 'voyeur', 'sensation',
  'worship', 'aftercare', //
};
const reportReasons = {
  'underage', 'nonConsensual', 'harassment', 'fake', 'spam', 'other', //
};
const urgentReasons = {'underage', 'nonConsensual'};

/// Only the city is stored, never a precise position: everyone in a city
/// is placed at its centre.
const cities = <String, (double, double)>{
  'Warszawa': (52.2297, 21.0122),
  'Kraków': (50.0647, 19.9450),
  'Wrocław': (51.1079, 17.0385),
  'Gdańsk': (54.3520, 18.6466),
  'Poznań': (52.4064, 16.9252),
  'Łódź': (51.7592, 19.4560),
  'Katowice': (50.2649, 19.0238),
};

int ageOn(DateTime birth, DateTime today) {
  var years = today.year - birth.year;
  if (today.month < birth.month ||
      (today.month == birth.month && today.day < birth.day)) {
    years--;
  }
  return years;
}

class Invalid implements Exception {
  const Invalid(this.message);
  final String message;
}

final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

String checkEmail(Object? value) {
  final email = value is String ? value.trim().toLowerCase() : '';
  if (email.length > 254 || !_email.hasMatch(email)) {
    throw const Invalid('Give a valid e-mail address.');
  }
  return email;
}

String checkPassword(Object? value) {
  if (value is! String || value.length < 8 || value.length > 128) {
    throw const Invalid('The password needs 8 to 128 characters.');
  }
  return value;
}

DateTime checkBirthDate(Object? value, DateTime today) {
  final birth = value is String ? DateTime.tryParse(value) : null;
  if (birth == null || birth.year < today.year - 120) {
    throw const Invalid('Give your date of birth.');
  }
  if (ageOn(birth, today) < minimumAge) {
    throw const Invalid('Sagitt.Velvet is for adults only.');
  }
  return DateTime.utc(birth.year, birth.month, birth.day);
}

/// Fields a person sets themselves. [base] is the current profile; only keys
/// present in [input] change. Throws [Invalid] on the first bad value.
Map<String, Object?> applyProfile(
  Map<String, Object?> base,
  Map<String, Object?> input,
) {
  final out = {...base};
  void text(String key, int max, {int min = 0}) {
    if (!input.containsKey(key)) return;
    final v = input[key];
    if (v is! String || v.trim().length < min || v.length > max) {
      throw Invalid('Bad $key.');
    }
    out[key] = v.trim();
  }

  void one(String key, Set<String> allowed, {bool nullable = false}) {
    if (!input.containsKey(key)) return;
    final v = input[key];
    if (v == null && nullable) {
      out[key] = null;
    } else if (v is String && allowed.contains(v)) {
      out[key] = v;
    } else {
      throw Invalid('Bad $key.');
    }
  }

  void many(String key, {Set<String>? allowed, int max = 30, int maxLen = 40}) {
    if (!input.containsKey(key)) return;
    final v = input[key];
    if (v is! List || v.length > max) throw Invalid('Bad $key.');
    final items = <String>[];
    for (final e in v) {
      if (e is! String || e.isEmpty || e.length > maxLen) {
        throw Invalid('Bad $key.');
      }
      if (allowed != null && !allowed.contains(e)) throw Invalid('Bad $key.');
      if (!items.contains(e)) items.add(e);
    }
    out[key] = items;
  }

  text('nick', 24, min: 2);
  text('about', 2000);
  text('expectations', 120);
  one('gender', genders);
  one('orientation', orientations);
  one('city', cities.keys.toSet());
  one('availability', availabilities);
  one('role', kinkRoles, nullable: true);
  many('interests');
  many('preferences');
  many('lookingFor', allowed: connectionTypes);
  many('kinks', allowed: kinks);
  many('hardLimits', allowed: kinks);
  if ((out['lookingFor'] as List?)?.isEmpty ?? true) {
    throw const Invalid('Say what you are looking for.');
  }
  return out;
}

/// A new profile from the registration form.
Map<String, Object?> newProfile(Map<String, Object?> input) {
  if (input['nick'] == null) throw const Invalid('Pick a nickname.');
  if (input['city'] == null) throw const Invalid('Pick your city.');
  if (input['gender'] == null || input['orientation'] == null) {
    throw const Invalid('Say who you are.');
  }
  return applyProfile(const {
    'about': '',
    'expectations': 'New here. Ask me.',
    'interests': <String>[],
    'preferences': <String>[],
    'availability': 'flexible',
    'role': null,
    'kinks': <String>[],
    'hardLimits': <String>[],
    'photos': <Object>[],
  },
  {
    for (final key in const [
      'nick', 'gender', 'orientation', 'city', 'lookingFor', 'role', //
    ])
      if (input.containsKey(key)) key: input[key],
  });
}
