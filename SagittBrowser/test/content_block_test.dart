import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_browser/data/content_block.dart';

void main() {
  test('minors are blocked in every spelling', () {
    for (final tag in [
      'loli',
      'LOLI',
      'oppai_loli',
      'shota',
      'shotacon',
      'toddlercon',
      'child',
      'child_on_child',
      'aged_down',
      'elementary_school',
      'cub',
    ]) {
      expect(isHardBlockedTag(tag), isTrue, reason: tag);
    }
  });

  test('an "or" search is refused too', () {
    expect(searchesHardBlocked('cat ~shota'), isTrue);
    expect(searchesHardBlocked('cat ~child'), isTrue);
    expect(searchesHardBlocked('~cat ~dog -child'), isFalse);
  });

  test('adult tags stay', () {
    for (final tag in [
      'milf',
      'mature_female',
      'large_breasts',
      'school_uniform', // worn by adults in cosplay; not blocked on its own
      'petite',
      'flat_chest',
      'femboy',
      'chastity_cage',
      'age_difference',
      'gothic_lolita',
      'lolita_fashion',
      'lolita_hairband',
    ]) {
      expect(isHardBlockedTag(tag), isFalse, reason: tag);
    }
  });

  test('searching for a blocked tag is refused, excluding one is fine', () {
    expect(searchesHardBlocked('blonde loli'), isTrue);
    expect(searchesHardBlocked('blonde -loli -shota'), isFalse);
    expect(searchesHardBlocked('milf large_breasts'), isFalse);
    expect(searchesHardBlocked('gothic_lolita large_breasts'), isFalse);
  });
}
