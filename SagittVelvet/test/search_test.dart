import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_velvet/data/demo_repository.dart';
import 'package:sagitt_velvet/data/search.dart';
import 'package:sagitt_velvet/models/models.dart';

void main() {
  late DemoRepository repo;

  setUp(() => repo = DemoRepository(simulate: false));
  tearDown(() => repo.dispose());

  test('every demo profile is an adult', () {
    expect(repo.profiles, isNotEmpty);
    expect(repo.profiles.every((p) => p.age >= minimumAge), isTrue);
  });

  test('no filters returns everyone, online people first', () {
    final results = repo.search(const SearchFilters());
    expect(results, hasLength(repo.profiles.length));
    final firstOffline = results.indexWhere((p) => !p.online);
    expect(results.skip(firstOffline).any((p) => p.online), isFalse);
  });

  test('each filter narrows the results to what it asks for', () {
    bool all(SearchFilters f, bool Function(Profile) check) {
      final results = repo.search(f);
      expect(results, isNotEmpty);
      expect(results.length, lessThan(repo.profiles.length));
      return results.every(check);
    }

    expect(
      all(const SearchFilters(ageMin: 30, ageMax: 35), (p) {
        return p.age >= 30 && p.age <= 35;
      }),
      isTrue,
    );
    expect(
      all(const SearchFilters(genders: {Gender.man}), (p) {
        return p.gender == Gender.man;
      }),
      isTrue,
    );
    expect(
      all(const SearchFilters(orientations: {SexualOrientation.gay}), (p) {
        return p.orientation == SexualOrientation.gay;
      }),
      isTrue,
    );
    expect(
      all(const SearchFilters(city: 'Kraków'), (p) => p.city == 'Kraków'),
      isTrue,
    );
    expect(
      all(const SearchFilters(maxDistanceKm: 25), (p) {
        return repo.distanceKm(p) <= 25;
      }),
      isTrue,
    );
    expect(all(const SearchFilters(onlineOnly: true), (p) => p.online), isTrue);
    expect(
      all(const SearchFilters(availability: {Availability.tonight}), (p) {
        return p.availability == Availability.tonight;
      }),
      isTrue,
    );
    expect(
      all(const SearchFilters(connectionTypes: {ConnectionType.fwb}), (p) {
        return p.lookingFor.contains(ConnectionType.fwb);
      }),
      isTrue,
    );
    expect(
      all(const SearchFilters(withPhotos: true), (p) => p.photos.isNotEmpty),
      isTrue,
    );
    expect(
      all(const SearchFilters(verifiedOnly: true), (p) => p.verified),
      isTrue,
    );
  });

  test('free text finds nick, city and interests, ignoring case', () {
    expect(
      repo.search(const SearchFilters(query: 'scar')).first.nick,
      'Scarlett',
    );
    expect(
      repo.search(const SearchFilters(query: 'GDAŃSK')).every((p) {
        return p.city == 'Gdańsk' || p.expectations.contains('Gdańsk');
      }),
      isTrue,
    );
    expect(repo.search(const SearchFilters(query: 'sailing')), isNotEmpty);
    expect(repo.search(const SearchFilters(query: 'zzzz')), isEmpty);
  });

  test('copyWith can clear city and distance and counts active filters', () {
    const filters = SearchFilters(city: 'Łódź', maxDistanceKm: 10);
    expect(filters.activeCount, 2);
    final cleared = filters.copyWith(city: null, maxDistanceKm: null);
    expect(cleared.city, isNull);
    expect(cleared.maxDistanceKm, isNull);
    expect(cleared.activeCount, 0);
    expect(filters.copyWith(onlineOnly: true).city, 'Łódź');
  });
}
