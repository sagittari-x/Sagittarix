/// An account as the server keeps it. [profile] holds the fields people
/// edit themselves (see `profile_rules.dart`); the age always comes from
/// [birthDate].
class Account {
  const Account({
    required this.id,
    required this.email,
    required this.passwordHash,
    required this.birthDate,
    required this.profile,
    required this.lastSeen,
    this.verified = false,
  });

  final String id;
  final String email;
  final String passwordHash;
  final DateTime birthDate;
  final Map<String, Object?> profile;
  final DateTime lastSeen;
  final bool verified;
}

class Report {
  const Report({
    required this.reporterId,
    required this.profileId,
    required this.reason,
    required this.details,
    required this.urgent,
    required this.at,
  });

  final String reporterId;
  final String profileId;
  final String reason;
  final String details;
  final bool urgent;
  final DateTime at;
}

/// Where accounts, sessions and reports live: Postgres in Docker
/// ([PgStore]), memory in tests ([MemoryStore]).
abstract class Store {
  /// Creates the tables when they are missing.
  Future<void> init();

  /// Null when the e-mail is already taken.
  Future<Account?> createAccount({
    required String email,
    required String passwordHash,
    required DateTime birthDate,
    required Map<String, Object?> profile,
    bool verified = false,
  });
  Future<Account?> accountByEmail(String email);
  Future<Account?> accountById(String id);
  Future<List<Account>> accounts();
  Future<void> saveProfile(String id, Map<String, Object?> profile);
  Future<void> touch(String id, DateTime at);

  /// Only a hash of the session token is stored.
  Future<void> addSession(String tokenHash, String accountId, DateTime expires);
  Future<String?> sessionAccount(String tokenHash, DateTime now);
  Future<void> deleteSession(String tokenHash);

  Future<void> addReport(Report report);
  Future<void> close();
}

class MemoryStore implements Store {
  final _accounts = <String, Account>{};
  final _sessions = <String, (String, DateTime)>{};
  final reports = <Report>[];
  var _next = 0;

  @override
  Future<void> init() async {}

  @override
  Future<Account?> createAccount({
    required String email,
    required String passwordHash,
    required DateTime birthDate,
    required Map<String, Object?> profile,
    bool verified = false,
  }) async {
    if (_accounts.values.any((a) => a.email == email)) return null;
    final account = Account(
      id: 'u${_next++}',
      email: email,
      passwordHash: passwordHash,
      birthDate: birthDate,
      profile: profile,
      lastSeen: DateTime.now().toUtc(),
      verified: verified,
    );
    return _accounts[account.id] = account;
  }

  @override
  Future<Account?> accountByEmail(String email) async {
    for (final a in _accounts.values) {
      if (a.email == email) return a;
    }
    return null;
  }

  @override
  Future<Account?> accountById(String id) async => _accounts[id];

  @override
  Future<List<Account>> accounts() async => _accounts.values.toList();

  @override
  Future<void> saveProfile(String id, Map<String, Object?> profile) async {
    final a = _accounts[id];
    if (a == null) return;
    _accounts[id] = _copy(a, profile: profile);
  }

  @override
  Future<void> touch(String id, DateTime at) async {
    final a = _accounts[id];
    if (a != null) _accounts[id] = _copy(a, lastSeen: at);
  }

  Account _copy(Account a, {Map<String, Object?>? profile, DateTime? lastSeen}) =>
      Account(
        id: a.id,
        email: a.email,
        passwordHash: a.passwordHash,
        birthDate: a.birthDate,
        profile: profile ?? a.profile,
        lastSeen: lastSeen ?? a.lastSeen,
        verified: a.verified,
      );

  @override
  Future<void> addSession(String tokenHash, String accountId, DateTime expires) async =>
      _sessions[tokenHash] = (accountId, expires);

  @override
  Future<String?> sessionAccount(String tokenHash, DateTime now) async {
    final s = _sessions[tokenHash];
    if (s == null || !s.$2.isAfter(now)) return null;
    return s.$1;
  }

  @override
  Future<void> deleteSession(String tokenHash) async => _sessions.remove(tokenHash);

  @override
  Future<void> addReport(Report report) async => reports.add(report);

  @override
  Future<void> close() async {}
}
