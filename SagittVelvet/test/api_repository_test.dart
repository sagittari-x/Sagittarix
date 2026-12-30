import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sagitt_velvet/data/api_repository.dart';
import 'package:sagitt_velvet/models/models.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:velvet_server/api.dart';
import 'package:velvet_server/profile_rules.dart' as server;
import 'package:velvet_server/seed.dart';
import 'package:velvet_server/store.dart';

/// The app's repository talking to the real API handler, in memory.
void main() {
  late MemoryStore store;
  late ApiRepository repo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = MemoryStore();
    await seed(store, bcryptRounds: 4);
    final handler = VelvetApi(store, bcryptRounds: 4).handler;
    final client = MockClient((request) async {
      final response = await handler(
        shelf.Request(
          request.method,
          request.url,
          headers: request.headers,
          body: request.body,
        ),
      );
      return http.Response(
        await response.readAsString(),
        response.statusCode,
        headers: response.headers,
      );
    });
    repo = ApiRepository('http://api/', client: client);
  });

  Registration registration({DateTime? birth}) => Registration(
    nick: 'Newbie',
    birthDate: birth ?? DateTime(1995, 5, 5),
    gender: Gender.nonBinary,
    orientation: SexualOrientation.queer,
    city: 'Łódź',
    lookingFor: {ConnectionType.fwb, ConnectionType.flirt},
    role: KinkRole.switchRole,
    acceptedRules: true,
    email: 'new@velvet.test',
    password: 'long enough',
  );

  test('register, browse, edit and report through the API', () async {
    await repo.register(registration());
    expect(repo.signedIn, isTrue);
    expect(repo.me.nick, 'Newbie');
    expect(repo.me.role, KinkRole.switchRole);
    expect(repo.me.location.lat, velvetCities['Łódź']!.lat);
    expect(repo.profiles, hasLength(6));

    await repo.updateProfile(
      repo.me.copyWith(about: 'Hands first.', kinks: {Kink.bondage, Kink.oral}),
    );
    expect(repo.me.about, 'Hands first.');
    expect(repo.me.kinks, {Kink.bondage, Kink.oral});

    final target = repo.profiles.first;
    await repo.report(target.id, ReportReason.nonConsensual, 'Not her photo.');
    expect(store.reports.single.urgent, isTrue);
    expect(repo.sentReports, hasLength(1));

    await repo.signOut();
    expect(repo.signedIn, isFalse);
  });

  test('sign in with a seeded account; a wrong password says why', () async {
    await expectLater(
      repo.signInWith('test1@velvet.test', 'wrong password'),
      throwsA(isA<ArgumentError>()),
    );
    await repo.signInWith('test1@velvet.test', seedPassword);
    expect(repo.me.nick, 'Kuba');
    expect(repo.profiles.map((p) => p.nick), contains('Mira'));
  });

  test('the server refuses what the app would refuse', () async {
    final r = registration();
    final young = Registration(
      nick: r.nick,
      birthDate: DateTime.now().subtract(const Duration(days: 17 * 366)),
      gender: r.gender,
      orientation: r.orientation,
      city: r.city,
      lookingFor: r.lookingFor,
      acceptedRules: true,
      email: r.email,
      password: r.password,
    );
    await expectLater(repo.register(young), throwsA(isA<ArgumentError>()));
    expect(repo.signedIn, isFalse);
  });

  test('server and app agree on every enum value and city', () {
    Set<String> names(List<Enum> values) => {for (final v in values) v.name};
    expect(server.genders, names(Gender.values));
    expect(server.orientations, names(SexualOrientation.values));
    expect(server.connectionTypes, names(ConnectionType.values));
    expect(server.availabilities, names(Availability.values));
    expect(server.kinkRoles, names(KinkRole.values));
    expect(server.kinks, names(Kink.values));
    expect(server.reportReasons, names(ReportReason.values));
    expect(server.urgentReasons, {
      for (final r in ReportReason.values)
        if (r.urgent) r.name,
    });
    expect(server.cities.keys.toSet(), velvetCities.keys.toSet());
    for (final MapEntry(:key, :value) in velvetCities.entries) {
      expect(server.cities[key], (value.lat, value.lng));
    }
  });
}
