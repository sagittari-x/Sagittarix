import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_browser/screens/shell_navigation.dart';
import 'package:sagitt_browser/widgets/post_grid.dart';

import 'folder_screens_test.dart' show drainRequests, frames, pumpShell;
import 'folders_test.dart' show post;

void main() {
  testWidgets('posts picked in Favorites are removed in one go', (
    tester,
  ) async {
    final (store, nav) = await pumpShell(tester);
    store.saveFavorites([post(1), post(2), post(3)], null);
    nav.select(AppSection.favorites);
    await frames(tester);

    await tester.tap(
      find.byTooltip('Select posts (or Ctrl+click a thumbnail)'),
    );
    await frames(tester);
    expect(find.text('Tap posts to select'), findsOneWidget);

    final tiles = find.byType(PostTile);
    await tester.tap(tiles.at(0));
    await tester.tap(tiles.at(1));
    await frames(tester);
    expect(find.text('2 selected'), findsOneWidget);

    await tester.tap(find.byTooltip('Remove from favorites'));
    await frames(tester);
    expect(store.favorites, hasLength(1));
    expect(find.text('2 selected'), findsNothing);
    await drainRequests(tester);
  });

  testWidgets('a folder moves picked posts out of it', (tester) async {
    final (store, nav) = await pumpShell(tester);
    final folder = store.createFavoriteFolder('Holes', '');
    store.saveFavorites([post(4), post(5)], folder.id);
    nav.openFavoriteFolder(folder.id);
    await frames(tester);

    await tester.tap(
      find.byTooltip('Select posts (or Ctrl+click a thumbnail)'),
    );
    await frames(tester);
    await tester.tap(find.byTooltip('Select all on screen'));
    await frames(tester);
    await tester.tap(find.byTooltip('Move out of this folder'));
    await frames(tester);
    expect(store.favoritesIn(folder.id), isEmpty);
    expect(store.favoritesIn(null), hasLength(2));
    await drainRequests(tester);
  });
}
