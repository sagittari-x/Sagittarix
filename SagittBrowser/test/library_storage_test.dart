import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_browser/data/library_storage.dart';
import 'package:sagitt_browser/data/library_store.dart';
import 'package:sagittarix_core/sagittarix_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('browser_db_');
    debugUseSagittarixDatabaseAt('${dir.path}/sagittarix.db');
  });

  tearDown(() {
    debugUseSagittarixDatabaseAt('${dir.path}/closed.db');
    try {
      dir.deleteSync(recursive: true);
    } catch (_) {}
  });

  test('earlier data moves into the shared database once', () async {
    SharedPreferences.setMockInitialValues({
      'sagitt_browser_state_v1': jsonEncode({
        'blacklist': ['scat'],
        'history': ['femboy chastity_cage'],
      }),
      'sagitt_browser_tag_types_v1': '{}',
      'offline_folders': <String>['f1', ''],
      'unrelated': 'stays',
    });
    final storage = await LibraryStorage.open();
    expect(storage, isA<ComponentLibraryStorage>());
    final store = await LibraryStore.load(storage: storage);
    expect(store.blacklist, {'scat'});
    expect(store.history, ['femboy chastity_cage']);
    expect(jsonDecode(storage.read('offline_folders')!), ['f1', '']);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('sagitt_browser_state_v1'), isNull);
    expect(prefs.getString('unrelated'), 'stays');

    // Changes are written to the database and survive a restart.
    store.toggleBlacklist('gore');
    await Future<void>.delayed(Duration.zero);
    final again = await LibraryStore.load(storage: await LibraryStorage.open());
    expect(again.blacklist, {'scat', 'gore'});
  });

  test('a first start without earlier data begins empty', () async {
    SharedPreferences.setMockInitialValues({});
    final store = await LibraryStore.load(storage: await LibraryStorage.open());
    expect(store.favorites, isEmpty);
    expect(store.blacklist, isEmpty);
  });

  test('preferences fallback reads old string lists as JSON', () async {
    SharedPreferences.setMockInitialValues({
      'offline_folders': <String>['a'],
    });
    final storage = PrefsLibraryStorage(await SharedPreferences.getInstance());
    expect(storage.read('offline_folders'), '["a"]');
  });
}
