import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_browser/data/library_store.dart';
import 'package:sagitt_browser/screens/post_viewer.dart';
import 'package:sagitt_browser/screens/shell_navigation.dart';

import 'folder_screens_test.dart' show drainRequests, frames, pumpShell;
import 'folders_test.dart' show post;

const _phone = Size(411, 914);
const _landscape = Size(914, 411);

Future<(LibraryStore, ShellNavigation)> _open(
  WidgetTester tester,
  Size size, {
  double font = 1,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = font;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final shell = await pumpShell(tester);
  tester.view.physicalSize = size;
  await frames(tester);
  return shell;
}

Finder get _search => find.byWidgetPredicate(
  (w) =>
      w is TextField && (w.decoration?.hintText?.startsWith('Tags,') ?? false),
);

/// System back, as Android sends it.
Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await frames(tester);
}

void main() {
  for (final (size, font) in [
    (const Size(320, 640), 1.0),
    (const Size(360, 640), 1.3),
    (_phone, 2.0),
    (_landscape, 1.0),
    (const Size(800, 1280), 1.0),
  ]) {
    testWidgets('every tab and folder fits $size at font $font', (
      tester,
    ) async {
      final (store, nav) = await _open(tester, size, font: font);
      final feed = store.createFollowFolder('A rather long folder name', '');
      final kept = store.createFavoriteFolder('Another long name', 'calm');
      store.saveFavorites([post(1), post(2)], kept.id);
      for (final section in AppSection.values) {
        nav.select(section);
        await frames(tester);
        expect(tester.takeException(), isNull, reason: section.name);
      }
      nav.openFollowFolder(feed.id);
      await frames(tester);
      expect(tester.takeException(), isNull, reason: 'follow folder');
      nav.openFavoriteFolder(kept.id);
      await frames(tester);
      expect(tester.takeException(), isNull, reason: 'favorites folder');
      await drainRequests(tester);
    });
  }

  testWidgets('the search field has room on a phone', (tester) async {
    for (final size in [_phone, const Size(320, 640)]) {
      await _open(tester, size);
      expect(tester.getSize(_search).width, greaterThan(size.width - 90));
      await tester.tap(find.byTooltip('Save this search'));
      await frames(tester);
      expect(find.text('Cancel'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await frames(tester);
      expect(tester.takeException(), isNull);
      await drainRequests(tester);
    }
  });

  testWidgets('a saved search is there to run and to remove', (tester) async {
    final (store, _) = await _open(tester, _phone);
    await tester.enterText(_search, 'scenery');
    await tester.tap(find.byTooltip('Save this search'));
    await frames(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Calm');
    await tester.tap(find.text('Save'));
    await frames(tester);
    expect(tester.takeException(), isNull);
    expect(store.presets, hasLength(1));

    await tester.enterText(_search, '');
    await tester.tap(find.text('Calm'));
    await frames(tester);
    expect(tester.widget<TextField>(_search).controller!.text, 'scenery');

    await tester.tap(
      find.descendant(
        of: find.widgetWithText(InputChip, 'Calm'),
        matching: find.byIcon(Icons.clear),
      ),
    );
    await frames(tester);
    expect(store.presets, isEmpty);
    await drainRequests(tester);
  });

  testWidgets('turning the phone keeps the search', (tester) async {
    await _open(tester, const Size(700, 1000));
    await tester.enterText(_search, 'scenery');
    tester.view.physicalSize = const Size(1000, 700);
    await frames(tester);
    expect(tester.widget<TextField>(_search).controller!.text, 'scenery');
    await drainRequests(tester);
  });

  testWidgets('back ends picking posts before it leaves the screen', (
    tester,
  ) async {
    final (store, nav) = await _open(tester, _phone);
    final folder = store.createFavoriteFolder('Holes', '');
    store.saveFavorites([post(4), post(5)], folder.id);
    nav.select(AppSection.favorites);
    nav.openFavoriteFolder(folder.id);
    await frames(tester);
    await tester.tap(
      find.byTooltip('Select posts (or Ctrl+click a thumbnail)').last,
    );
    await frames(tester);
    expect(find.text('Tap posts to select'), findsOneWidget);
    await _back(tester);
    expect(find.text('Tap posts to select'), findsNothing);
    expect(nav.canPop, isTrue);
    await _back(tester);
    expect(nav.canPop, isFalse);
    await drainRequests(tester);
  });

  testWidgets('an empty tag or a bad address is not dropped silently', (
    tester,
  ) async {
    final (store, nav) = await _open(tester, _phone);
    nav.select(AppSection.following);
    await frames(tester);
    await tester.tap(find.text('Add'));
    await frames(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Follow'));
    await frames(tester);
    expect(find.text('Type a tag.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Landscape');
    await tester.tap(find.widgetWithText(FilledButton, 'Follow'));
    await frames(tester);
    expect(store.followed.single.tag, 'landscape');

    nav.select(AppSection.settings);
    await frames(tester);
    final add = find.text('Add source');
    await tester.scrollUntilVisible(
      add,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(add);
    await frames(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await frames(tester);
    expect(find.text('Give it a name.'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Test');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await frames(tester);
    expect(find.text('Type the whole address of the site.'), findsOneWidget);
    await drainRequests(tester);
  });

  testWidgets('dialogs stay usable above the keyboard', (tester) async {
    final (_, nav) = await _open(tester, const Size(360, 640));
    nav.select(AppSection.following);
    await frames(tester);
    await tester.tap(find.text('Add'));
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await frames(tester);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Cancel'));
    await frames(tester);
    await drainRequests(tester);
  });

  testWidgets('the viewer fits a phone and keeps the screen on', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final awake = <bool>[];
    const channel = MethodChannel('sagittarix_core/shared');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      if (call.method == 'keepScreenOn') awake.add(call.arguments as bool);
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await _open(tester, const Size(320, 640), font: 1.3);
    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => PostViewer(
          posts: [for (var i = 0; i < 9; i++) post(12345678 + i)],
          initialIndex: 0,
          source: null,
        ),
      ),
    );
    await frames(tester);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.text('#12345678')).height, lessThan(30));

    await tester.tap(find.byTooltip('More'));
    await frames(tester);
    await tester.tap(find.text('Start the slideshow'));
    await frames(tester);
    expect(awake, [true]);
    navigator.pop();
    await frames(tester);
    expect(awake, [true, false]);
    await drainRequests(tester);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('tags are the same in any case', (tester) async {
    final (store, _) = await _open(tester, _phone);
    store.follow('Cat', 'danbooru');
    store.follow('cat', 'danbooru');
    expect(store.followed, hasLength(1));
    store.toggleBlacklist('Scenery');
    expect(store.isBlacklisted('scenery'), isTrue);
    store.toggleBlacklist('scenery');
    expect(store.blacklist, isEmpty);
    await drainRequests(tester);
  });

  testWidgets('nothing covers the way out of an error', (tester) async {
    await _open(tester, const Size(427, 924));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await frames(tester);
    expect(find.text('Try again').hitTestable(), findsOneWidget);
    await drainRequests(tester);
  });
}
