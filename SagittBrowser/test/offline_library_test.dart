import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sagitt_browser/data/library_store.dart';
import 'package:sagitt_browser/data/offline_library.dart';
import 'package:sagitt_browser/models/post.dart';
import 'package:shared_preferences/shared_preferences.dart';

Post post(int id, {String ext = 'jpg', String? file, String sample = ''}) =>
    Post(
      sourceId: 'rule34',
      id: id,
      previewUrl: 'https://cdn.test/thumb_$id.jpg',
      sampleUrl: sample,
      fileUrl: file ?? 'https://cdn.test/$id.$ext',
      width: 1,
      height: 1,
      rating: Rating.explicit,
      score: 0,
      tags: const {},
      fileExt: ext,
    );

void main() {
  late Directory dir;
  late LibraryStore store;
  late List<String> requested;
  OfflineLibrary? offline;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    dir = Directory.systemTemp.createTempSync('offline_');
    store = await LibraryStore.load();
    requested = [];
  });

  tearDown(() {
    offline?.dispose();
    offline = null;
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  Future<OfflineLibrary> start({int failFor = -1}) async =>
      offline = (await OfflineLibrary.start(
        store,
        directory: dir,
        client: () => MockClient((req) async {
          requested.add(req.url.toString());
          if (req.url.path.contains('$failFor')) {
            return http.Response('', 500);
          }
          return http.Response('bytes of ${req.url.path}', 200);
        }),
      ))!;

  List<String> files() =>
      [for (final f in dir.listSync()) f.uri.pathSegments.last]..sort();

  test('a folder marked offline is downloaded with its previews', () async {
    final folder = store.createFavoriteFolder('Holes', '');
    store.saveFavorite(post(1), folder.id);
    store.saveFavorite(post(2, ext: 'png'), folder.id);
    store.saveFavorite(post(3), null); // unsorted, not offline
    final lib = await start();
    expect(files(), isEmpty);

    lib.setOffline(folder.id, true);
    await lib.refresh();
    expect(files(), [
      'rule34_1.jpg',
      'rule34_1.preview.jpg',
      'rule34_2.png',
      'rule34_2.preview.jpg',
    ]);
    expect(lib.status.value.complete, isTrue);
    expect(lib.countIn(folder.id), (saved: 2, total: 2));
    expect(
      lib.localFor('https://cdn.test/1.jpg')?.path,
      endsWith('rule34_1.jpg'),
    );
    expect(
      lib.localFor('https://cdn.test/thumb_2.jpg')?.path,
      endsWith('rule34_2.preview.jpg'),
    );
    expect(lib.localFor('https://cdn.test/3.jpg'), isNull);
  });

  test('the sample maps to the kept original', () async {
    final folder = store.createFavoriteFolder('F', '');
    store.saveFavorite(post(4, sample: 'https://cdn.test/s4.jpg'), folder.id);
    final lib = await start();
    lib.setOffline(folder.id, true);
    await lib.refresh();
    expect(
      lib.localFor('https://cdn.test/s4.jpg')?.path,
      endsWith('rule34_4.jpg'),
    );
  });

  test('ugoira keeps the playable sample, not the zip', () async {
    final folder = store.createFavoriteFolder('F', '');
    store.saveFavorite(
      post(5, ext: 'zip', sample: 'https://cdn.test/5.webm'),
      folder.id,
    );
    final lib = await start();
    lib.setOffline(folder.id, true);
    await lib.refresh();
    expect(files(), contains('rule34_5.webm'));
    expect(requested, isNot(contains('https://cdn.test/5.zip')));
    expect(lib.localFor('https://cdn.test/5.webm'), isNotNull);
  });

  test(
    'posts leaving the folder, and switching it off, delete files',
    () async {
      final folder = store.createFavoriteFolder('F', '');
      final a = post(6), b = post(7);
      store.saveFavorite(a, folder.id);
      store.saveFavorite(b, folder.id);
      final lib = await start();
      lib.setOffline(folder.id, true);
      await lib.refresh();
      expect(files(), hasLength(4));

      store.removeFavorite(a);
      await lib.refresh();
      expect(files(), ['rule34_7.jpg', 'rule34_7.preview.jpg']);

      lib.setOffline(folder.id, false);
      await lib.refresh();
      expect(files(), isEmpty);
    },
  );

  test('a failed download is reported and retried on the next pass', () async {
    final folder = store.createFavoriteFolder('F', '');
    store.saveFavorite(post(8), folder.id);
    store.saveFavorite(post(9), folder.id);
    final lib = await start(failFor: 9);
    lib.setOffline(folder.id, true);
    await lib.refresh();
    expect(lib.status.value.failed, greaterThan(0));
    expect(lib.status.value.complete, isFalse);
    expect(lib.countIn(folder.id), (saved: 1, total: 2));
    requested.clear();
    await lib.refresh();
    expect(requested, everyElement(contains('9')));
    expect(requested, isNotEmpty);
  });

  test('the choice survives a restart and files on disk are reused', () async {
    final folder = store.createFavoriteFolder('F', '');
    store.saveFavorite(post(10), folder.id);
    var lib = await start();
    lib.setOffline(null, true); // unsorted too
    lib.setOffline(folder.id, true);
    await lib.refresh();
    lib.dispose();
    offline = null;
    File('${dir.path}/rule34_99.jpg.part').writeAsStringSync('half');

    requested.clear();
    lib = await start();
    expect(lib.isOffline(folder.id), isTrue);
    expect(lib.isOffline(null), isTrue);
    expect(requested, isEmpty);
    expect(files(), isNot(contains('rule34_99.jpg.part')));
  });

  test('clear deletes everything and stops keeping folders', () async {
    final folder = store.createFavoriteFolder('F', '');
    store.saveFavorite(post(11), folder.id);
    final lib = await start();
    lib.setOffline(folder.id, true);
    await lib.refresh();
    expect(await lib.bytesUsed(), greaterThan(0));
    await lib.clear();
    expect(lib.anyOffline, isFalse);
    expect(await lib.bytesUsed(), 0);
    expect(lib.localFor('https://cdn.test/11.jpg'), isNull);
  });
}
