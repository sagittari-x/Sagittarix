import 'package:flutter/material.dart';

import '../models/post.dart';

enum AppSection {
  browse('Browse', Icons.travel_explore_rounded),
  following('Following', Icons.notifications_active_rounded),
  favorites('Favorites', Icons.favorite_rounded),
  settings('Settings', Icons.tune_rounded);

  const AppSection(this.label, this.icon);
  final String label;
  final IconData icon;
}

enum ShellPageKind { search, followFolder, favoriteFolder }

/// A page opened on top of a section: a search (from a tag, a followed tag,
/// ...), a Following folder's feed or a Favorites folder. It is shown inside
/// the shell, next to the navigation panel.
class ShellPage {
  ShellPage({required this.query, this.sourceId, this.onResults})
    : kind = ShellPageKind.search,
      folderId = null,
      title = query;

  ShellPage.folder(this.kind, String this.folderId)
    : query = '',
      sourceId = null,
      onResults = null,
      title = '';

  final Key key = UniqueKey();
  final ShellPageKind kind;
  final String query;
  final String? sourceId;
  final String? folderId;
  final void Function(List<Post> posts)? onResults;

  /// What the top bar shows for a search; follows its query and source.
  /// Folders take their (editable) name from the store instead.
  String title;
  String? sourceName;
}

/// Which section is selected and the stack of searches opened in each one.
///
/// Lives above [MaterialApp] (see [ShellScope]) so that full-screen routes,
/// such as the post viewer, can open a search back inside the shell.
class ShellNavigation extends ChangeNotifier {
  AppSection _section = AppSection.browse;
  final _stacks = {for (final s in AppSection.values) s: <ShellPage>[]};

  AppSection get section => _section;

  List<ShellPage> stackOf(AppSection s) => List.unmodifiable(_stacks[s]!);

  /// The search on top of the selected section, or null at its root.
  ShellPage? get top => _stacks[_section]!.lastOrNull;

  bool get canPop => _stacks[_section]!.isNotEmpty;

  /// Selecting the section that is already selected returns to its root.
  void select(AppSection s) {
    if (s == _section) {
      if (_stacks[s]!.isEmpty) return;
      _stacks[s]!.clear();
    } else {
      _section = s;
    }
    notifyListeners();
  }

  /// Opens a search on top of the selected section.
  void openSearch(
    String query, {
    String? sourceId,
    void Function(List<Post> posts)? onResults,
  }) {
    _stacks[_section]!.add(
      ShellPage(query: query, sourceId: sourceId, onResults: onResults),
    );
    notifyListeners();
  }

  void openFollowFolder(String folderId) =>
      _push(ShellPage.folder(ShellPageKind.followFolder, folderId));

  void openFavoriteFolder(String folderId) =>
      _push(ShellPage.folder(ShellPageKind.favoriteFolder, folderId));

  void _push(ShellPage page) {
    _stacks[_section]!.add(page);
    notifyListeners();
  }

  /// Closes every page of [folderId] (e.g. after the folder was deleted).
  void closeFolder(String folderId) {
    for (final stack in _stacks.values) {
      stack.removeWhere((p) => p.folderId == folderId);
    }
    notifyListeners();
  }

  /// Asked first when the user goes back; true when one of them used it up
  /// (e.g. a grid that stops picking posts).
  final backHandlers = <bool Function()>[];

  void back() {
    if (backHandlers.any((handle) => handle())) return;
    pop();
  }

  void pop() {
    if (!canPop) return;
    _stacks[_section]!.removeLast();
    notifyListeners();
  }

  /// Called by a page when the user runs another search inside it.
  void retitle(ShellPage page, String title, String sourceName) {
    if (page.title == title && page.sourceName == sourceName) return;
    page
      ..title = title
      ..sourceName = sourceName;
    notifyListeners();
  }

  static ShellNavigation of(BuildContext context) => maybeOf(context)!;

  static ShellNavigation? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ShellScope>()?.navigation;
}

class ShellScope extends InheritedWidget {
  const ShellScope({super.key, required this.navigation, required super.child});

  final ShellNavigation navigation;

  @override
  bool updateShouldNotify(ShellScope oldWidget) =>
      navigation != oldWidget.navigation;
}
