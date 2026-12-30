import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_velvet/app/scope.dart';
import 'package:sagitt_velvet/data/demo_repository.dart';
import 'package:sagitt_velvet/data/filter_storage.dart';
import 'package:sagitt_velvet/data/search.dart';
import 'package:sagitt_velvet/main.dart';
import 'package:sagitt_velvet/models/models.dart';
import 'package:sagitt_velvet/screens/app_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _filters = SearchFilters(
  query: 'not saved',
  ageMin: 25,
  ageMax: 40,
  genders: {Gender.woman, Gender.nonBinary},
  orientations: {SexualOrientation.bisexual},
  city: 'Kraków',
  maxDistanceKm: 120,
  onlineOnly: true,
  availability: {Availability.tonight},
  connectionTypes: {ConnectionType.fwb},
  withPhotos: true,
  verifiedOnly: true,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('saved filters survive a restart, without the search text', () async {
    const storage = FilterStorage();
    final first = DemoRepository(simulate: false, persistFilters: storage.save);
    await first.saveFilters(_filters);
    first.dispose();

    final loaded = await storage.load();
    expect(loaded, isNotNull);
    expect(loaded!.sameFiltersAs(_filters), isTrue);
    expect(loaded.query, isEmpty);

    final second = DemoRepository(simulate: false, savedFilters: loaded);
    final shell = ShellController(second);
    expect(shell.filters.sameFiltersAs(_filters), isTrue);
    shell.dispose();
    second.dispose();
  });

  test('forgetting removes them from the device', () async {
    const storage = FilterStorage();
    await storage.save(_filters);
    await storage.save(null);
    expect(await storage.load(), isNull);
  });

  test('damaged or outdated data does not break the start', () async {
    SharedPreferences.setMockInitialValues({
      'velvet.saved_filters': '{"ageMin":"old"',
    });
    expect(await const FilterStorage().load(), isNull);

    final filters = SearchFilters.fromJson({
      'ageMin': 5,
      'ageMax': 200,
      'genders': ['woman', 'removed'],
      'city': 'Atlantis',
    });
    expect(filters.ageMin, minimumAge);
    expect(filters.ageMax, maximumAge);
    expect(filters.genders, {Gender.woman});
    expect(filters.city, isNull);
  });

  test('sign-out returns to the saved filters', () async {
    final repo = DemoRepository(simulate: false);
    final shell = ShellController(repo);
    await repo.saveFilters(const SearchFilters(verifiedOnly: true));
    shell.setFilters(const SearchFilters(onlineOnly: true));
    shell.reset();
    expect(shell.filters.verifiedOnly, isTrue);
    expect(shell.filters.onlineOnly, isFalse);
    shell.dispose();
    repo.dispose();
  });

  testWidgets('filters can be saved from the panel', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = DemoRepository(
      simulate: false,
      settings: const VelvetSettings(animations: false),
    );
    await tester.pumpWidget(SagittVelvetApp(repository: repo));
    await repo.signIn();
    await tester.pump();
    tester
        .element(find.byType(AppShell))
        .readShell
        .setFilters(const SearchFilters(verifiedOnly: true));
    await tester.pump();

    await tester.tap(find.text('Filters · 1'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Save filters'));
    await tester.pump();

    expect(repo.savedFilters?.verifiedOnly, isTrue);
    expect(find.text('Forget'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
