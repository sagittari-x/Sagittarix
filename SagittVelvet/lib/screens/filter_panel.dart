import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../app/scope.dart';
import '../app/velvet_theme.dart';
import '../data/search.dart';
import '../models/models.dart';
import '../widgets/common.dart';

const _anyDistance = 500.0;

void showFilterPanel(BuildContext context) {
  showVelvetPanel<void>(
    context,
    title: 'Filters',
    dimBackground: false,
    builder: (_) => const FilterPanel(),
  );
}

/// Every change applies at once, so results update behind the panel.
class FilterPanel extends StatelessWidget {
  const FilterPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final shell = context.shell;
    final f = shell.filters;
    final count = context.repo.search(f).length;
    void update(SearchFilters next) => shell.setFilters(next);
    final distance = f.maxDistanceKm ?? _anyDistance;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
            children: [
              const _SavedPreferences(),
              const SizedBox(height: 24),
              _Group(
                label: 'Age · ${f.ageMin}–${f.ageMax}',
                child: RangeSlider(
                  values: RangeValues(f.ageMin.toDouble(), f.ageMax.toDouble()),
                  min: minimumAge.toDouble(),
                  max: maximumAge.toDouble(),
                  divisions: maximumAge - minimumAge,
                  onChanged: (v) => update(
                    f.copyWith(ageMin: v.start.round(), ageMax: v.end.round()),
                  ),
                ),
              ),
              _Group(
                label: 'Gender',
                child: _Choices<Gender>(
                  values: Gender.values,
                  selected: f.genders,
                  labelOf: (v) => v.label,
                  onChanged: (v) => update(f.copyWith(genders: v)),
                ),
              ),
              _Group(
                label: 'Orientation',
                child: _Choices<SexualOrientation>(
                  values: SexualOrientation.values,
                  selected: f.orientations,
                  labelOf: (v) => v.label,
                  onChanged: (v) => update(f.copyWith(orientations: v)),
                ),
              ),
              _Group(
                label: 'Location',
                child: DropdownButtonFormField<String?>(
                  // Rebuilt when Reset clears the city from outside.
                  key: ValueKey(f.city),
                  initialValue: f.city,
                  items: [
                    const DropdownMenuItem(child: Text('Anywhere')),
                    for (final city in velvetCities.keys)
                      DropdownMenuItem(value: city, child: Text(city)),
                  ],
                  onChanged: (city) => update(f.copyWith(city: city)),
                ),
              ),
              _Group(
                label: f.maxDistanceKm == null
                    ? 'Distance · any'
                    : 'Distance · up to ${distance.round()} km',
                child: Slider(
                  value: distance,
                  min: 5,
                  max: _anyDistance,
                  divisions: 99,
                  onChanged: (v) => update(
                    f.copyWith(maxDistanceKm: v >= _anyDistance ? null : v),
                  ),
                ),
              ),
              _Group(
                label: 'Available',
                child: _Choices<Availability>(
                  values: Availability.values,
                  selected: f.availability,
                  labelOf: (v) => v.label,
                  onChanged: (v) => update(f.copyWith(availability: v)),
                ),
              ),
              _Group(
                label: 'Looking for',
                child: _Choices<ConnectionType>(
                  values: ConnectionType.values,
                  selected: f.connectionTypes,
                  labelOf: (v) => v.label,
                  onChanged: (v) => update(f.copyWith(connectionTypes: v)),
                ),
              ),
              _Group(
                label: 'Their role',
                child: _Choices<KinkRole>(
                  values: KinkRole.values,
                  selected: f.roles,
                  labelOf: (v) => v.label,
                  onChanged: (v) => update(f.copyWith(roles: v)),
                ),
              ),
              _Group(
                label: 'Into (any of)',
                child: _Choices<Kink>(
                  values: Kink.values,
                  selected: f.kinks,
                  labelOf: (v) => v.label,
                  onChanged: (v) => update(f.copyWith(kinks: v)),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Hide clashes with my hard limits'),
                subtitle: const Text('Both ways: theirs and mine.'),
                value: f.hideClashes,
                onChanged: (v) => update(f.copyWith(hideClashes: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Online now'),
                value: f.onlineOnly,
                onChanged: (v) => update(f.copyWith(onlineOnly: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('With photos'),
                value: f.withPhotos,
                onChanged: (v) => update(f.copyWith(withPhotos: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Verified only'),
                value: f.verifiedOnly,
                onChanged: (v) => update(f.copyWith(verifiedOnly: v)),
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
            child: Row(
              children: [
                TextButton(
                  onPressed: f.activeCount == 0 ? null : shell.resetFilters,
                  child: const Text('Reset'),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    count == 1 ? 'Show 1 profile' : 'Show $count profiles',
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SavedPreferences extends StatelessWidget {
  const _SavedPreferences();

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    final shell = context.shell;
    final current = shell.filters;
    final saved = repo.savedFilters;
    final applied = saved != null && saved.sameFiltersAs(current);
    final theme = Theme.of(context).textTheme;

    return GlassBox(
      glow: applied,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                applied ? Icons.bookmark : Icons.bookmark_border,
                size: 18,
                color: VelvetColors.neon,
              ),
              const SizedBox(width: 8),
              Text('My preferences', style: theme.titleMedium),
            ],
          ),
          const SizedBox(height: 4),
          Text(switch ((saved, applied)) {
            (_, true) => 'Saved. They apply whenever you come back.',
            (null, _) => 'Save these filters so they are ready next time.',
            _ => 'Your current filters differ from the saved ones.',
          }, style: theme.bodySmall),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (!applied)
                OutlinedButton(
                  onPressed: current.activeCount == 0
                      ? null
                      : () => repo.saveFilters(current),
                  child: Text(saved == null ? 'Save filters' : 'Save changes'),
                ),
              if (saved != null && !applied)
                TextButton(
                  onPressed: shell.restoreSavedFilters,
                  child: const Text('Use saved'),
                ),
              if (saved != null)
                TextButton(
                  onPressed: () => repo.saveFilters(null),
                  child: const Text('Forget'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [SectionLabel(label), const SizedBox(height: 10), child],
    ),
  );
}

class _Choices<T> extends StatelessWidget {
  const _Choices({
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onChanged,
  });

  final List<T> values;
  final Set<T> selected;
  final String Function(T) labelOf;
  final ValueChanged<Set<T>> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final value in values)
        FilterChip(
          label: Text(labelOf(value)),
          selected: selected.contains(value),
          onSelected: (on) => onChanged(
            on ? {...selected, value} : ({...selected}..remove(value)),
          ),
        ),
    ],
  );
}
