import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_browser/data/library_store.dart';
import 'package:sagitt_browser/models/post.dart';
import 'package:sagitt_browser/screens/app_shell.dart';
import 'package:sagitt_browser/screens/shell_navigation.dart';
import 'package:sagitt_browser/widgets/folder_dialogs.dart';
import 'package:sagittarix_core/sagittarix_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'folders_test.dart' show post;

/// The real shell around the screens (no network: no followed tags, posts
/// without image URLs).
Future<(LibraryStore, ShellNavigation)> pumpShell(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final store = await LibraryStore.load();
  store.animations = false;
  final nav = ShellNavigation();
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    LibraryScope(
      store: store,
      child: ShellScope(
        navigation: nav,
        child: MaterialApp(
          theme: buildSagittarixTheme(store.accent),
          home: const AppShell(),
        ),
      ),
    ),
  );
  await frames(tester);
  return (store, nav);
}

/// Lets animations finish (the shell has endless glow animations, so
/// pumpAndSettle would never return).
Future<void> frames(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// The Browse tab searches on start; tests have no network, so its requests
/// fail, but their completions and the request throttle's timers arrive
/// asynchronously. Let them all run out before the test ends.
Future<void> drainRequests(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(seconds: 1));
  }
}

void main() {
  testWidgets('Following shows folders and opens one next to the panel', (
    tester,
  ) async {
    final (store, nav) = await pumpShell(tester);
    store.createFollowFolder('femboy', 'my feed');
    nav.select(AppSection.following);
    await frames(tester);

    expect(find.text('FOLDERS'), findsOneWidget);
    expect(find.text('femboy'), findsOneWidget);
    expect(find.text('my feed'), findsOneWidget);

    await tester.tap(find.text('femboy'));
    await frames(tester);

    // Folder page inside the shell: top bar title, panel still there.
    expect(find.text('An empty feed'), findsOneWidget);
    expect(find.text('MENU'), findsOneWidget);
    expect(find.byTooltip('Back (Esc)'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await drainRequests(tester);
  });

  testWidgets('Favorites shows folder covers and the folder page', (
    tester,
  ) async {
    final (store, nav) = await pumpShell(tester);
    final folder = store.createFavoriteFolder('wallpapers', 'calm ones');
    store.saveFavorite(post(1), folder.id);
    store.saveFavorite(post(2), null);
    nav.select(AppSection.favorites);
    await frames(tester);

    expect(find.text('wallpapers'), findsOneWidget);
    expect(find.text('1 posts · calm ones'), findsOneWidget);
    expect(find.text('ALL FAVORITES'), findsOneWidget);

    await tester.tap(find.text('wallpapers'));
    await frames(tester);

    expect(find.text('calm ones'), findsOneWidget);
    expect(find.textContaining('1 posts · right-click'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Deleting the folder closes its page and keeps the post.
    nav.closeFolder(folder.id);
    store.deleteFavoriteFolder(folder.id);
    await frames(tester);
    expect(find.text('wallpapers'), findsNothing);
    expect(store.favorites.length, 2);
    await drainRequests(tester);
  });

  testWidgets('New-folder picker creates a favorites folder', (tester) async {
    final (store, _) = await pumpShell(tester);
    store.createFavoriteFolder('existing', '');
    await tester.pump();

    final context = tester.element(find.byType(AppShell));
    final result = pickFolderForTest(context);
    await frames(tester);
    expect(find.text('Favorites (no folder)'), findsOneWidget);
    expect(find.text('existing'), findsWidgets);

    await tester.tap(find.text('existing').last);
    await frames(tester);
    expect((await result)?.id, store.favoriteFolders.single.id);
    await drainRequests(tester);
  });

  testWidgets('Deleting a favorites folder asks about its posts', (
    tester,
  ) async {
    final (store, _) = await pumpShell(tester);
    final folder = store.createFavoriteFolder('wallpapers', '');
    final context = tester.element(find.byType(AppShell));
    const removeLabel = 'Also remove its 2 posts from favorites';

    // Posts are kept unless the box is ticked.
    var result = confirmDeleteFavoriteFolder(context, folder, 2);
    await frames(tester);
    expect(find.textContaining('stay in your favorites'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await frames(tester);
    expect((await result)?.removePosts, isFalse);

    result = confirmDeleteFavoriteFolder(context, folder, 2);
    await frames(tester);
    await tester.tap(find.text(removeLabel));
    await frames(tester);
    expect(find.textContaining('can not be undone'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await frames(tester);
    expect((await result)?.removePosts, isTrue);

    result = confirmDeleteFavoriteFolder(context, folder, 2);
    await frames(tester);
    await tester.tap(find.text('Cancel'));
    await frames(tester);
    expect(await result, isNull);

    // An empty folder has nothing to ask about.
    result = confirmDeleteFavoriteFolder(context, folder, 0);
    await frames(tester);
    expect(find.byType(CheckboxListTile), findsNothing);
    await tester.tap(find.text('Cancel'));
    await frames(tester);
    await result;
    await drainRequests(tester);
  });

  testWidgets('"Following <artist>" snackbar hides by itself', (tester) async {
    final (store, _) = await pumpShell(tester);
    final context = tester.element(find.byType(AppShell));
    await followTag(
      context,
      'some_artist',
      'danbooru',
      category: TagCategory.artist,
    );
    await frames(tester);
    expect(find.text('Following "some_artist"'), findsOneWidget);
    expect(find.text('Add to folder'), findsOneWidget);
    expect(store.unfiledFollowed.single.tag, 'some_artist');

    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await frames(tester);
    expect(find.text('Following "some_artist"'), findsNothing);
    await drainRequests(tester);
  });
}

Future<({String? id})?> pickFolderForTest(BuildContext context) {
  final store = LibraryScope.read(context);
  return pickFolder(
    context,
    title: 'Save to…',
    folders: store.favoriteFolders,
    noneLabel: 'Favorites (no folder)',
    create: () async => null,
  );
}
