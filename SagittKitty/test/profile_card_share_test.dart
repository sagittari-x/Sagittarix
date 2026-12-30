import 'package:sagitt_kitty/achievement_catalog.dart';
import 'package:sagitt_kitty/profile_card_share.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

AchievementDefinition _item(String id) => AchievementDefinition(
  id: id,
  title: 'Title $id',
  description: '',
  icon: Icons.star,
  category: 'Test',
);

void main() {
  final catalog = [for (final id in 'abcdefg'.split('')) _item(id)];

  test('only known, unlocked achievements are shown, in pinned order', () {
    final shown = pinnedAchievements(
      pinnedIds: ['c', 'locked', 'a', 'gone', 'a'],
      unlockedIds: ['a', 'c', 'gone'].where((id) => id != 'gone'),
      catalog: catalog,
    );
    expect(shown.map((item) => item.id), ['c', 'a']);
  });

  test('the card never shows more than five', () {
    final ids = 'abcdefg'.split('');
    final shown = pinnedAchievements(
      pinnedIds: ids,
      unlockedIds: ids,
      catalog: catalog,
    );
    expect(shown, hasLength(maxPinnedAchievements));
  });

  test('pinning stops at five and unpinning frees a place', () {
    var pinned = <String>[];
    for (final id in 'abcdef'.split('')) {
      pinned = togglePinnedAchievement(pinned, id);
    }
    expect(pinned, ['a', 'b', 'c', 'd', 'e']);
    pinned = togglePinnedAchievement(pinned, 'c');
    expect(pinned, ['a', 'b', 'd', 'e']);
    expect(togglePinnedAchievement(pinned, 'f'), ['a', 'b', 'd', 'e', 'f']);
  });
}
