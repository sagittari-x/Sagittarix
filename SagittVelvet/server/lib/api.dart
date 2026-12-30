import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:bcrypt/bcrypt.dart';
import 'package:crypto/crypto.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'profile_rules.dart';
import 'store.dart';

/// The HTTP API of Sagitt.Velvet. Every route but `/health` and `/auth/*`
/// needs `Authorization: Bearer <token>` from register or login.
class VelvetApi {
  VelvetApi(this.store, {this.bcryptRounds = 12, DateTime Function()? clock})
    : _now = clock ?? (() => DateTime.now().toUtc()) {
    _dummyHash = BCrypt.hashpw('no account', BCrypt.gensalt(logRounds: bcryptRounds));
  }

  final Store store;
  final int bcryptRounds;
  final DateTime Function() _now;
  late final String _dummyHash;
  final _random = Random.secure();

  static const sessionLength = Duration(days: 30);
  static const onlineWindow = Duration(minutes: 5);
  static const _maxBody = 64 * 1024;

  Handler get handler => const Pipeline()
      .addMiddleware(_errors)
      .addHandler(_router.call);

  late final _router = Router()
    ..get('/health', (Request _) => _ok({'ok': true}))
    ..post('/auth/register', _register)
    ..post('/auth/login', _login)
    ..post('/auth/logout', _logout)
    ..get('/me', _authed((me, _) async => _ok(_mine(me))))
    ..put('/me', _authed(_updateMe))
    ..get('/profiles', _authed(_profiles))
    ..get('/profiles/<id>', _profileById)
    ..post('/reports', _authed(_report));

  Future<Response> _register(Request request) async {
    final body = await _json(request);
    final email = checkEmail(body['email']);
    final password = checkPassword(body['password']);
    final birth = checkBirthDate(body['birthDate'], _now());
    if (body['acceptedRules'] != true) {
      throw const Invalid('Accept the house rules to come in.');
    }
    final profile = newProfile(body);
    final account = await store.createAccount(
      email: email,
      passwordHash: BCrypt.hashpw(password, BCrypt.gensalt(logRounds: bcryptRounds)),
      birthDate: birth,
      profile: profile,
    );
    if (account == null) throw const Invalid('That e-mail already has an account.');
    return _ok(await _session(account), status: 201);
  }

  Future<Response> _login(Request request) async {
    final body = await _json(request);
    final email = body['email'] is String ? (body['email'] as String).trim().toLowerCase() : '';
    final password = body['password'] is String ? body['password'] as String : '';
    final account = await store.accountByEmail(email);
    // Hash even without an account, so timing does not reveal who is here.
    final ok = BCrypt.checkpw(password, account?.passwordHash ?? _dummyHash);
    if (account == null || !ok) {
      return _error(401, 'Wrong e-mail or password.');
    }
    return _ok(await _session(account));
  }

  Future<Response> _logout(Request request) async {
    final token = _token(request);
    if (token != null) await store.deleteSession(_hash(token));
    return _ok({'ok': true});
  }

  Future<Response> _updateMe(Account me, Request request) async {
    final body = await _json(request);
    final profile = applyProfile(me.profile, body);
    await store.saveProfile(me.id, profile);
    return _ok(_mine((await store.accountById(me.id))!));
  }

  Future<Response> _profiles(Account me, Request _) async {
    final all = await store.accounts();
    return _ok({
      'profiles': [
        for (final a in all)
          if (a.id != me.id) _public(a),
      ],
    });
  }

  FutureOr<Response> _profileById(Request request, String id) =>
      _authed((me, _) async {
        final account = await store.accountById(id);
        if (account == null) return _error(404, 'No such profile.');
        return _ok(account.id == me.id ? _mine(account) : _public(account));
      })(request);

  Future<Response> _report(Account me, Request request) async {
    final body = await _json(request);
    final profileId = body['profileId'];
    final reason = body['reason'];
    final details = body['details'] ?? '';
    if (profileId is! String || await store.accountById(profileId) == null) {
      throw const Invalid('No such profile.');
    }
    if (reason is! String || !reportReasons.contains(reason)) {
      throw const Invalid('Pick a reason.');
    }
    if (details is! String || details.length > 2000) {
      throw const Invalid('The description is too long.');
    }
    await store.addReport(
      Report(
        reporterId: me.id,
        profileId: profileId,
        reason: reason,
        details: details.trim(),
        urgent: urgentReasons.contains(reason),
        at: _now(),
      ),
    );
    return _ok({'ok': true}, status: 201);
  }

  // Helpers ---------------------------------------------------------------

  Future<Map<String, Object?>> _session(Account account) async {
    final token = base64Url.encode(List.generate(32, (_) => _random.nextInt(256)));
    await store.addSession(_hash(token), account.id, _now().add(sessionLength));
    await store.touch(account.id, _now());
    return {'token': token, 'me': _mine((await store.accountById(account.id))!)};
  }

  Handler _authed(Future<Response> Function(Account me, Request request) inner) =>
      (request) async {
        final token = _token(request);
        final id = token == null ? null : await store.sessionAccount(_hash(token), _now());
        final me = id == null ? null : await store.accountById(id);
        if (me == null) return _error(401, 'Sign in again.');
        await store.touch(me.id, _now());
        return inner(me, request);
      };

  String? _token(Request request) {
    final header = request.headers['authorization'] ?? '';
    return header.startsWith('Bearer ') ? header.substring(7) : null;
  }

  String _hash(String token) => sha256.convert(utf8.encode(token)).toString();

  Map<String, Object?> _public(Account a) {
    final city = cities[a.profile['city']] ?? cities.values.first;
    return {
      ...a.profile,
      'id': a.id,
      'age': ageOn(a.birthDate, _now()),
      'lat': city.$1,
      'lng': city.$2,
      'verified': a.verified,
      'online': _now().difference(a.lastSeen) < onlineWindow,
      'lastSeen': a.lastSeen.toIso8601String(),
      'privatePhotos': const <Object>[],
    };
  }

  Map<String, Object?> _mine(Account a) => {..._public(a), 'email': a.email};

  Future<Map<String, Object?>> _json(Request request) async {
    final bytes = <int>[];
    await for (final chunk in request.read()) {
      bytes.addAll(chunk);
      if (bytes.length > _maxBody) throw const Invalid('Too much data.');
    }
    try {
      final value = jsonDecode(utf8.decode(bytes));
      if (value is Map<String, Object?>) return value;
    } on FormatException {
      // falls through
    }
    throw const Invalid('Send a JSON object.');
  }

  Middleware get _errors => (inner) => (request) async {
    try {
      return await inner(request);
    } on Invalid catch (e) {
      return _error(400, e.message);
    }
  };
}

Response _ok(Object body, {int status = 200}) => Response(
  status,
  body: jsonEncode(body),
  headers: {'content-type': 'application/json'},
);

Response _error(int status, String message) => _ok({'error': message}, status: status);
