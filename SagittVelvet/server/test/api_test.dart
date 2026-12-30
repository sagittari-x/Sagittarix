import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:test/test.dart';
import 'package:velvet_server/api.dart';
import 'package:velvet_server/seed.dart';
import 'package:velvet_server/store.dart';

void main() {
  late MemoryStore store;
  late Handler api;
  final today = DateTime.utc(2026, 11, 25);

  setUp(() async {
    store = MemoryStore();
    await seed(store, bcryptRounds: 4);
    api = VelvetApi(store, bcryptRounds: 4, clock: () => today).handler;
  });

  Future<(int, Map<String, Object?>)> call(
    String method,
    String path, {
    Object? body,
    String? token,
  }) async {
    final response = await api(
      Request(
        method,
        Uri.parse('http://localhost$path'),
        body: body == null ? null : jsonEncode(body),
        headers: {'authorization': ?token == null ? null : 'Bearer $token'},
      ),
    );
    return (
      response.statusCode,
      jsonDecode(await response.readAsString()) as Map<String, Object?>,
    );
  }

  Map<String, Object?> registration({String birth = '1995-05-05'}) => {
    'email': 'New@Example.com ',
    'password': 'long enough',
    'birthDate': birth,
    'nick': 'Newbie',
    'gender': 'man',
    'orientation': 'straight',
    'city': 'Kraków',
    'lookingFor': ['fwb'],
    'acceptedRules': true,
  };

  test('register, see others, edit yourself, log out', () async {
    final (status, body) = await call('POST', '/auth/register', body: registration());
    expect(status, 201);
    final token = body['token'] as String;
    final me = body['me'] as Map;
    expect(me['email'], 'new@example.com');
    expect(me['age'], 31);

    final (_, list) = await call('GET', '/profiles', token: token);
    final profiles = list['profiles'] as List;
    expect(profiles, hasLength(6));
    expect(profiles.every((p) => (p as Map)['email'] == null), isTrue);

    final (s2, updated) = await call(
      'PUT', '/me', token: token,
      body: {'about': 'Ready.', 'kinks': ['oral'], 'age': 99},
    );
    expect(s2, 200);
    expect(updated['about'], 'Ready.');
    expect(updated['age'], 31, reason: 'age comes from the birth date only');

    expect((await call('POST', '/auth/logout', token: token)).$1, 200);
    expect((await call('GET', '/me', token: token)).$1, 401);
  });

  test('under 18 never gets an account, even one day short', () async {
    final (status, body) = await call(
      'POST', '/auth/register', body: registration(birth: '2008-11-26'),
    );
    expect(status, 400);
    expect(body['error'], contains('adults only'));
    expect((await store.accounts()), hasLength(6));

    expect(
      (await call('POST', '/auth/register', body: registration(birth: '2008-11-25'))).$1,
      201,
    );
  });

  test('login checks the password and the e-mail is unique', () async {
    expect((await call('POST', '/auth/register', body: registration())).$1, 201);
    expect((await call('POST', '/auth/register', body: registration())).$1, 400);

    final wrong = await call(
      'POST', '/auth/login', body: {'email': 'test0@velvet.test', 'password': 'nope'},
    );
    expect(wrong.$1, 401);
    final right = await call(
      'POST', '/auth/login', body: {'email': 'TEST0@velvet.test', 'password': seedPassword},
    );
    expect(right.$1, 200);
    expect((right.$2['me'] as Map)['nick'], 'Mira');
  });

  test('bad values are refused and nothing needs auth but health and login', () async {
    final (_, body) = await call('POST', '/auth/register', body: registration());
    final token = body['token'] as String;
    expect((await call('PUT', '/me', token: token, body: {'kinks': ['nope']})).$1, 400);
    expect((await call('PUT', '/me', token: token, body: {'lookingFor': []})).$1, 400);
    expect((await call('PUT', '/me', token: token, body: {'city': 'Berlin'})).$1, 400);
    expect((await call('GET', '/profiles')).$1, 401);
    expect((await call('GET', '/health')).$1, 200);
  });

  test('reports reach the store, urgent ones flagged', () async {
    final (_, body) = await call('POST', '/auth/register', body: registration());
    final token = body['token'] as String;
    final target = ((await store.accounts()).first).id;
    final (status, _) = await call(
      'POST', '/reports', token: token,
      body: {'profileId': target, 'reason': 'underage', 'details': 'Looks 15.'},
    );
    expect(status, 201);
    expect(store.reports.single.urgent, isTrue);
    expect((await call('POST', '/reports', token: token, body: {'profileId': 'x', 'reason': 'spam'})).$1, 400);
  });
}
