import 'achievement_catalog.dart';

/// How many achievements fit on the profile card.
const maxPinnedAchievements = 5;

/// The pinned achievements that can be shown: known, still unlocked, in the
/// order they were pinned, and never more than the limit.
List<AchievementDefinition> pinnedAchievements({
  required List<String> pinnedIds,
  required Iterable<String> unlockedIds,
  required Iterable<AchievementDefinition> catalog,
}) {
  final unlocked = unlockedIds.toSet();
  final byId = {for (final item in catalog) item.id: item};
  return [
    for (final id in pinnedIds.toSet())
      if (unlocked.contains(id) && byId.containsKey(id)) byId[id]!,
  ].take(maxPinnedAchievements).toList();
}

/// Pins or unpins [id]; a full list stays unchanged.
List<String> togglePinnedAchievement(List<String> pinnedIds, String id) {
  if (pinnedIds.contains(id)) {
    return [
      for (final item in pinnedIds)
        if (item != id) item,
    ];
  }
  if (pinnedIds.length >= maxPinnedAchievements) return pinnedIds;
  return [...pinnedIds, id];
}
