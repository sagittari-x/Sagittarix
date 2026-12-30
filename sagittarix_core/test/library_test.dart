import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagittarix_core/library.dart';
import 'package:sagittarix_core/toys.dart';

class _Host implements LibraryHost {
  LibrarySettings current = const LibrarySettings();

  @override
  LibrarySettings get settings => current;
  @override
  ThemeData theme() => ThemeData.dark();
  @override
  String? art(String name) => null;
  @override
  ToyHub get toys => IntifaceHub(
    ToyHost(
      clientName: 'test',
      settings: () => const ToySettings(
        devicesEnabled: false,
        deviceBackend: 'intiface',
        deviceMaxPower: 100,
        lovenseAddress: '',
        lovenseAutoConnect: false,
        toyPrefs: {},
      ),
    ),
  );
  @override
  double toyCap() => 0;
  @override
  bool get desktop => false;
  @override
  Widget windowControls() => const SizedBox.shrink();
  @override
  Widget dragArea({required Widget child}) => child;
}

void main() {
  test('settings copy only what changes', () {
    const settings = LibrarySettings(libraryFolders: ['a'], libraryKind: 'all');
    final next = settings.copyWith(libraryMuted: true);
    expect(next.libraryFolders, ['a']);
    expect(next.libraryMuted, isTrue);
    expect(next.libraryKind, 'all');
  });

  test('a folder scan finds videos and pictures only', () async {
    final dir = await Directory.systemTemp.createTemp('library');
    addTearDown(() => dir.delete(recursive: true));
    for (final name in ['a.mp4', 'b.JPG', 'notes.txt', 'nested/c.webm']) {
      await File('${dir.path}/$name').create(recursive: true);
    }
    final items = await loadLibrary([dir.path], rescan: true);
    final names = {
      for (final item in items) File(item.path).uri.pathSegments.last,
    };
    expect(names, {'a.mp4', 'b.JPG', 'c.webm'});
    expect(
      items
          .where((item) => item.isVideo)
          .map((item) => File(item.path).uri.pathSegments.last)
          .toSet(),
      {'a.mp4', 'c.webm'},
    );
  });

  testWidgets('an empty Library offers to add a folder', (tester) async {
    libraryHost = _Host();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: LibraryView(
              data: const LibrarySettings(),
              onSave: (_) {},
              onNotify: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Library'), findsWidgets);
    expect(find.text('Add folder'), findsOneWidget);
  });

  testWidgets('a server that refuses is not added', (tester) async {
    // HttpClient is a fake here that answers every request with HTTP 400.
    // No pumpAndSettle: the Library's own animation never settles.
    libraryHost = _Host();
    LibrarySettings? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: LibraryView(
              data: const LibrarySettings(),
              onSave: (settings) => saved = settings,
              onNotify: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Add server'));
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.text('Connect'));
    await tester.pump();
    expect(find.textContaining('http://'), findsWidgets);

    await tester.enterText(
      find.widgetWithText(TextField, 'Address'),
      'http://nas.local/films',
    );
    await tester.tap(find.text('Connect'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('HTTP 400'), findsOneWidget);
    expect(saved, isNull);
  });
}
