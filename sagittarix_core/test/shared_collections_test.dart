import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

SharedCollection collection(String id, {String name = 'Wallpapers'}) =>
    SharedCollection(
      owner: 'browser',
      ownerName: 'sagitt.browser',
      id: id,
      name: name,
      description: 'calm ones',
      coverUrl: 'https://img.test/1.jpg',
      updatedAt: DateTime.utc(2026, 11, 17),
      items: const [
        SharedMediaItem(
          id: 'rule34:1',
          url: 'https://img.test/1.jpg',
          previewUrl: 'https://img.test/p/1.jpg',
          isVideo: false,
          width: 800,
          height: 600,
        ),
        SharedMediaItem(
          id: 'rule34:2',
          url: 'https://img.test/2.mp4',
          previewUrl: 'https://img.test/p/2.jpg',
          isVideo: true,
        ),
      ],
    );

void main() {
  late Directory dir;

  setUp(() async {
    // flutter test reports Android by default; the shared database is the
    // desktop path, the Android group below overrides this.
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    dir = await Directory.systemTemp.createTemp('sagittarix_test');
    debugUseSagittarixDatabaseAt('${dir.path}${Platform.pathSeparator}t.db');
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    debugUseSagittarixDatabaseAt('${dir.path}${Platform.pathSeparator}x.db');
    try {
      await dir.delete(recursive: true);
    } catch (_) {
      // Windows may still hold the WAL files for a moment.
    }
  });

  test('published collections are listed with all their items', () async {
    await SharedCollections.publish(collection('a'));
    final all = await SharedCollections.list();
    expect(all, hasLength(1));
    final c = all.single;
    expect(c.ref, 'sagittarix://browser/a');
    expect(c.description, 'calm ones');
    expect(c.items.map((i) => i.isVideo), [false, true]);
    expect(c.items.first.width, 800);
  });

  test('publishing again replaces the snapshot', () async {
    await SharedCollections.publish(collection('a'));
    await SharedCollections.publish(collection('a', name: 'Renamed'));
    final c = await SharedCollections.byRef('sagittarix://browser/a');
    expect(c!.name, 'Renamed');
    expect(await SharedCollections.list(), hasLength(1));
  });

  test('unpublished collections disappear', () async {
    await SharedCollections.publish(collection('a'));
    await SharedCollections.publish(collection('b'));
    await SharedCollections.unpublish('browser', 'a');
    expect((await SharedCollections.list()).map((c) => c.id), ['b']);
    expect(await SharedCollections.byRef('sagittarix://browser/a'), isNull);
  });

  test('list can be limited to one owner', () async {
    await SharedCollections.publish(collection('a'));
    expect(await SharedCollections.list(owner: 'other'), isEmpty);
    expect(await SharedCollections.list(owner: 'browser'), hasLength(1));
  });

  test('refs parse and reject other strings', () {
    expect(parseSharedCollectionRef('sagittarix://browser/x-1'), (
      'browser',
      'x-1',
    ));
    expect(parseSharedCollectionRef(r'C:\Users\me\Videos'), isNull);
    expect(parseSharedCollectionRef('sagittarix://browser/'), isNull);
    expect(isSharedCollectionRef('sagittarix://a/b'), isTrue);
  });

  test('snapshots from a newer format are skipped', () {
    final j = collection('a').toJson()
      ..['version'] = sharedCollectionVersion + 1;
    expect(SharedCollection.fromJson(j), isNull);
  });

  test('components still open next to shared collections', () async {
    await SharedCollections.publish(collection('a'));
    final c = await openSagittarixComponent('browser', name: 'b', version: 1);
    await c.setString('k', 'v');
    expect(c.getString('k'), 'v');
    expect(await SharedCollections.list(), hasLength(1));
  });

  group('on Android', () {
    const channel = MethodChannel('sagittarix_core/shared');
    late List<MethodCall> calls;
    late List<String> others;

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      calls = [];
      others = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return call.method == 'readOthers' ? others : null;
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('publishing exports the snapshot, unpublishing removes it', () async {
      await SharedCollections.publish(collection('a'));
      expect(calls.single.method, 'publish');
      final args = calls.single.arguments as Map;
      expect(args['owner'], 'browser');
      expect(jsonDecode(args['json'] as String)['id'], 'a');

      await SharedCollections.unpublish('browser', 'a');
      expect(calls.last.method, 'unpublish');
      expect((calls.last.arguments as Map)['id'], 'a');
    });

    test('collections of other apps are listed and found by ref', () async {
      others = [
        jsonEncode(collection('remote', name: 'From browser').toJson()),
        'not json',
      ];
      expect((await SharedCollections.list()).single.name, 'From browser');
      expect(await SharedCollections.list(owner: 'other'), isEmpty);
      final found = await SharedCollections.byRef(
        'sagittarix://browser/remote',
      );
      expect(found!.items, hasLength(2));
    });

    test('an own collection wins over a copy with the same ref', () async {
      await SharedCollections.publish(collection('a', name: 'Mine'));
      others = [jsonEncode(collection('a', name: 'Copy').toJson())];
      expect((await SharedCollections.list()).single.name, 'Mine');
    });

    test('an unreachable bridge still lists own collections', () async {
      await SharedCollections.publish(collection('a'));
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (_) async => throw PlatformException(code: 'x'),
          );
      expect(await SharedCollections.list(), hasLength(1));
    });
  });
}
