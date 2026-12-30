import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../app/scope.dart';
import '../app/velvet_theme.dart';
import '../data/search.dart';
import '../data/velvet_repository.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import '../widgets/profile_card.dart';
import 'filter_panel.dart';

const _nearbyRadiusKm = 25.0;

class _BrowsePage extends StatelessWidget {
  const _BrowsePage({
    required this.subtitle,
    required this.profiles,
    required this.empty,
    this.top,
  });

  final String subtitle;
  final List<Profile> profiles;
  final Widget empty;
  final Widget? top;

  @override
  Widget build(BuildContext context) {
    final padding = pagePadding(context);
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(padding, 8, padding, 14),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (top != null) ...[top!, const SizedBox(height: 12)],
                PageHeader(subtitle: subtitle),
              ],
            ),
          ),
        ),
        if (profiles.isEmpty)
          SliverFillRemaining(hasScrollBody: false, child: empty)
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(padding, 0, padding, padding + 8),
            sliver: ProfileGrid(profiles: profiles),
          ),
      ],
    );
  }
}

/// Glass search bar that lights up while typing, as in SagittBrowser.
class _SearchBar extends StatefulWidget {
  const _SearchBar();

  @override
  State<_SearchBar> createState() => _SearchBarState();
}

class _SearchBarState extends State<_SearchBar> {
  final _text = TextEditingController();
  late final FocusNode _focus = context.readShell.searchFocus;

  void _refresh() => setState(() {});

  @override
  void initState() {
    super.initState();
    _focus.addListener(_refresh);
  }

  @override
  void dispose() {
    _focus.removeListener(_refresh);
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shell = context.shell;
    final query = shell.filters.query;
    final active = shell.filters.activeCount;
    final focused = _focus.hasFocus;
    const accent = VelvetColors.violet;
    // The search can be cleared elsewhere, so follow it here.
    if (_text.text != query) _text.text = query;

    return AnimatedContainer(
      duration: sxMs(220),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        borderRadius: SagittarixShapes.radius,
        boxShadow: focused ? accentGlow(accent, .3, 30) : null,
      ),
      child: GlassBox(
        blur: true,
        glow: focused,
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            InkWell(
              borderRadius: SagittarixShapes.smallRadius,
              onTap: () => showFilterPanel(context),
              child: Container(
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: .18),
                  borderRadius: SagittarixShapes.smallRadius,
                  border: Border.all(color: accent.withValues(alpha: .5)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.tune, size: 17, color: VelvetColors.neon),
                    const SizedBox(width: 8),
                    Text(
                      active > 0 ? 'Filters · $active' : 'Filters',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: VelvetColors.neon,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _text,
                focusNode: _focus,
                onChanged: shell.setQuery,
                decoration: InputDecoration(
                  hintText: 'Search people, cities, interests',
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  prefixIcon: const Icon(Icons.search, size: 18),
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close, size: 16),
                          onPressed: () => shell.setQuery(''),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _peopleCount(int count) => count == 1 ? '1 person' : '$count people';

SearchFilters _preferences(VelvetRepository repo) =>
    repo.savedFilters ?? const SearchFilters();

String _preferencesNote(VelvetRepository repo) =>
    repo.savedFilters == null ? '' : ' · your preferences';

class DiscoverScreen extends StatelessWidget {
  const DiscoverScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final shell = context.shell;
    final filters = shell.filters;
    final results = context.repo.search(filters);
    final narrowing =
        filters.activeCount > 0 || filters.query.trim().isNotEmpty;
    return _BrowsePage(
      top: const _SearchBar(),
      subtitle: narrowing
          ? '${_peopleCount(results.length)} match your search'
          : 'People looking for the same thing tonight',
      profiles: results,
      empty: EmptyState(
        image: VelvetArt.search,
        title: 'Nobody matches yet',
        message: 'Loosen a filter or try a different search.',
        action: OutlinedButton(
          onPressed: () => shell.setFilters(const SearchFilters()),
          child: const Text('Clear search'),
        ),
      ),
    );
  }
}

class NearbyScreen extends StatelessWidget {
  const NearbyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    final results = repo.search(
      _preferences(repo).copyWith(city: null, maxDistanceKm: _nearbyRadiusKm),
    )..sort((a, b) => repo.distanceKm(a).compareTo(repo.distanceKm(b)));
    return _BrowsePage(
      subtitle:
          'Within ${_nearbyRadiusKm.round()} km of ${repo.me.city}, closest '
          'first${_preferencesNote(repo)}',
      profiles: results,
      empty: EmptyState(
        image: VelvetArt.quiet,
        title: 'Quiet around here',
        message: repo.savedFilters == null
            ? 'Nobody is within reach right now.'
            : 'Nobody nearby matches your saved preferences.',
      ),
    );
  }
}

class OnlineScreen extends StatelessWidget {
  const OnlineScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    final results = repo.search(_preferences(repo).copyWith(onlineOnly: true));
    return _BrowsePage(
      subtitle:
          '${_peopleCount(results.length)} here right now'
          '${_preferencesNote(repo)}',
      profiles: results,
      empty: EmptyState(
        image: VelvetArt.quiet,
        title: 'Nobody online',
        message: repo.savedFilters == null
            ? 'The night is young. Check back soon.'
            : 'Nobody online matches your saved preferences.',
      ),
    );
  }
}

class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final shell = context.readShell;
    final results = context.repo.favorites;
    return _BrowsePage(
      subtitle: 'The people you want to come back to',
      profiles: results,
      empty: EmptyState(
        image: VelvetArt.favorites,
        title: 'No favorites yet',
        message: 'Tap the heart on a profile to keep it close.',
        action: OutlinedButton(
          onPressed: () => shell.go(Section.discover),
          child: const Text('Discover people'),
        ),
      ),
    );
  }
}
