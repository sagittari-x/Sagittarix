import 'package:flutter/material.dart';

import '../data/search.dart';
import '../data/velvet_repository.dart';

enum Section {
  discover('Discover', Icons.auto_awesome_outlined),
  nearby('Nearby', Icons.near_me_outlined),
  online('Online', Icons.bolt_outlined),
  meetups('Meetups', Icons.local_bar_outlined),
  messages('Messages', Icons.chat_bubble_outline),
  favorites('Favorites', Icons.favorite_border),
  myProfile('My profile', Icons.person_outline),
  settings('Settings', Icons.tune);

  const Section(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Where the user is in the portal and what they are searching for.
class ShellController extends ChangeNotifier {
  ShellController(this.repository);

  final VelvetRepository repository;
  final searchFocus = FocusNode(debugLabel: 'portal search');
  Section _section = Section.discover;
  late SearchFilters _filters = _startingFilters;

  SearchFilters get _startingFilters =>
      repository.savedFilters ?? const SearchFilters();

  Section get section => _section;
  SearchFilters get filters => _filters;

  void go(Section section) {
    // Leaving a thread, or tapping Messages inside one, returns to the list.
    if (section != Section.messages || _section == Section.messages) {
      repository.setActiveConversation(null);
    }
    _section = section;
    notifyListeners();
  }

  /// Opens Discover with the cursor in its search bar.
  void focusSearch() {
    go(Section.discover);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => searchFocus.requestFocus(),
    );
  }

  @override
  void dispose() {
    searchFocus.dispose();
    super.dispose();
  }

  void setFilters(SearchFilters filters) {
    _filters = filters;
    notifyListeners();
  }

  void setQuery(String query) {
    _filters = _filters.copyWith(query: query);
    _section = Section.discover;
    repository.setActiveConversation(null);
    notifyListeners();
  }

  void resetFilters() => setFilters(SearchFilters(query: _filters.query));

  void restoreSavedFilters() =>
      setFilters(_startingFilters.copyWith(query: _filters.query));

  Future<void> openChat(String peerId) async {
    final id = await repository.ensureConversation(peerId);
    _section = Section.messages;
    await repository.setActiveConversation(id);
    notifyListeners();
  }

  void reset() {
    _section = Section.discover;
    _filters = _startingFilters;
    notifyListeners();
  }
}

class VelvetScope extends InheritedNotifier<VelvetRepository> {
  const VelvetScope({
    super.key,
    required VelvetRepository repository,
    required super.child,
  }) : super(notifier: repository);
}

class ShellScope extends InheritedNotifier<ShellController> {
  const ShellScope({
    super.key,
    required ShellController controller,
    required super.child,
  }) : super(notifier: controller);
}

extension VelvetContext on BuildContext {
  /// Rebuilds this widget whenever portal data changes.
  VelvetRepository get repo =>
      dependOnInheritedWidgetOfExactType<VelvetScope>()!.notifier!;

  /// For callbacks: no rebuild dependency.
  VelvetRepository get readRepo =>
      getInheritedWidgetOfExactType<VelvetScope>()!.notifier!;

  ShellController get shell =>
      dependOnInheritedWidgetOfExactType<ShellScope>()!.notifier!;

  ShellController get readShell =>
      getInheritedWidgetOfExactType<ShellScope>()!.notifier!;
}
