import 'package:postgres/postgres.dart';

import 'store.dart';

/// Accounts, sessions and reports in Postgres. The tables are created on
/// start; there are no migrations yet.
class PgStore implements Store {
  PgStore(String url) : _db = Pool.withUrl(url);

  final Pool _db;

  @override
  Future<void> init() async {
    await _db.execute('''
      CREATE TABLE IF NOT EXISTS accounts (
        id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
        email text NOT NULL UNIQUE,
        password_hash text NOT NULL,
        birth_date date NOT NULL,
        profile jsonb NOT NULL,
        verified boolean NOT NULL DEFAULT false,
        last_seen timestamptz NOT NULL DEFAULT now(),
        created_at timestamptz NOT NULL DEFAULT now()
      )''');
    await _db.execute('''
      CREATE TABLE IF NOT EXISTS sessions (
        token_hash text PRIMARY KEY,
        account_id uuid NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
        expires_at timestamptz NOT NULL
      )''');
    await _db.execute('''
      CREATE TABLE IF NOT EXISTS reports (
        id bigserial PRIMARY KEY,
        reporter_id uuid NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
        profile_id uuid NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
        reason text NOT NULL,
        details text NOT NULL,
        urgent boolean NOT NULL,
        created_at timestamptz NOT NULL
      )''');
    await _db.execute(
      'CREATE INDEX IF NOT EXISTS reports_urgent ON reports (urgent, created_at)',
    );
  }

  static const _columns =
      'id::text, email, password_hash, birth_date, profile, verified, last_seen';

  Account _account(ResultRow row) {
    final c = row.toColumnMap();
    return Account(
      id: c['id'] as String,
      email: c['email'] as String,
      passwordHash: c['password_hash'] as String,
      birthDate: c['birth_date'] as DateTime,
      profile: Map<String, Object?>.from(c['profile'] as Map),
      verified: c['verified'] as bool,
      lastSeen: (c['last_seen'] as DateTime).toUtc(),
    );
  }

  Future<Account?> _one(String sql, Map<String, Object?> params) async {
    final rows = await _db.execute(Sql.named(sql), parameters: params);
    return rows.isEmpty ? null : _account(rows.first);
  }

  @override
  Future<Account?> createAccount({
    required String email,
    required String passwordHash,
    required DateTime birthDate,
    required Map<String, Object?> profile,
    bool verified = false,
  }) => _one(
    'INSERT INTO accounts (email, password_hash, birth_date, profile, verified) '
    'VALUES (@email, @hash, @birth:date, @profile:jsonb, @verified) '
    'ON CONFLICT (email) DO NOTHING RETURNING $_columns',
    {
      'email': email,
      'hash': passwordHash,
      'birth': birthDate,
      'profile': profile,
      'verified': verified,
    },
  );

  @override
  Future<Account?> accountByEmail(String email) =>
      _one('SELECT $_columns FROM accounts WHERE email = @email', {'email': email});

  @override
  Future<Account?> accountById(String id) => _one(
    // A malformed id is simply not found instead of a uuid cast error.
    'SELECT $_columns FROM accounts WHERE id::text = @id',
    {'id': id},
  );

  @override
  Future<List<Account>> accounts() async {
    final rows = await _db.execute(
      'SELECT $_columns FROM accounts ORDER BY last_seen DESC LIMIT 500',
    );
    return rows.map(_account).toList();
  }

  @override
  Future<void> saveProfile(String id, Map<String, Object?> profile) =>
      _db.execute(
        Sql.named('UPDATE accounts SET profile = @profile:jsonb WHERE id::text = @id'),
        parameters: {'id': id, 'profile': profile},
      );

  @override
  Future<void> touch(String id, DateTime at) => _db.execute(
    Sql.named('UPDATE accounts SET last_seen = @at:timestamptz WHERE id::text = @id'),
    parameters: {'id': id, 'at': at},
  );

  @override
  Future<void> addSession(String tokenHash, String accountId, DateTime expires) =>
      _db.execute(
        Sql.named(
          'INSERT INTO sessions (token_hash, account_id, expires_at) '
          'VALUES (@hash, @id::uuid, @expires:timestamptz)',
        ),
        parameters: {'hash': tokenHash, 'id': accountId, 'expires': expires},
      );

  @override
  Future<String?> sessionAccount(String tokenHash, DateTime now) async {
    final rows = await _db.execute(
      Sql.named(
        'SELECT account_id::text FROM sessions '
        'WHERE token_hash = @hash AND expires_at > @now:timestamptz',
      ),
      parameters: {'hash': tokenHash, 'now': now},
    );
    return rows.isEmpty ? null : rows.first.first as String;
  }

  @override
  Future<void> deleteSession(String tokenHash) => _db.execute(
    Sql.named('DELETE FROM sessions WHERE token_hash = @hash'),
    parameters: {'hash': tokenHash},
  );

  @override
  Future<void> addReport(Report report) => _db.execute(
    Sql.named(
      'INSERT INTO reports (reporter_id, profile_id, reason, details, urgent, created_at) '
      'VALUES (@by::uuid, @about::uuid, @reason, @details, @urgent, @at:timestamptz)',
    ),
    parameters: {
      'by': report.reporterId,
      'about': report.profileId,
      'reason': report.reason,
      'details': report.details,
      'urgent': report.urgent,
      'at': report.at,
    },
  );

  @override
  Future<void> close() => _db.close();
}
