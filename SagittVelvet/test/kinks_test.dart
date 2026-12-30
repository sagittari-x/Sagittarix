import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_velvet/data/demo_seed.dart';
import 'package:sagitt_velvet/data/search.dart';
import 'package:sagitt_velvet/models/models.dart';

void main() {
  final now = DateTime(2026, 11, 20, 22);
  final me = seedMe(now);
  final people = seedProfiles(now);

  Profile who({
    KinkRole? role,
    Set<Kink> kinks = const {},
    Set<Kink> limits = const {},
  }) => people.first.copyWith(role: role, kinks: kinks, hardLimits: limits);

  test('a Dom who wants what the sub wants is a hot match', () {
    final dom = who(role: KinkRole.dom, kinks: me.kinks);
    expect(kinkMatch(me, dom), 100);
  });

  test('a hard limit on either side is a clash and kills the match', () {
    final pisser = who(
      role: KinkRole.dom,
      kinks: {...me.kinks, Kink.watersports},
    );
    expect(kinkClashes(me, pisser), {Kink.watersports});
    expect(kinkMatch(me, pisser), 0);
    final prude = who(role: KinkRole.dom, kinks: {Kink.oral}, limits: {Kink.impact});
    expect(kinkClashes(me, prude), {Kink.impact});
  });

  test('two subs fit worse than a sub and a Dom', () {
    final dom = who(role: KinkRole.dom, kinks: {Kink.oral, Kink.toys});
    final sub = who(role: KinkRole.sub, kinks: {Kink.oral, Kink.toys});
    expect(kinkMatch(me, dom)!, greaterThan(kinkMatch(me, sub)!));
  });

  test('nobody saying anything gives no score', () {
    expect(kinkMatch(me, who()), isNull);
  });

  test('filters pick by role and kink, and can hide clashes', () {
    final roles = searchProfiles(
      people,
      const SearchFilters(roles: {KinkRole.dom}),
      me.location,
      me: me,
    );
    expect(roles, isNotEmpty);
    expect(roles.every((p) => p.role == KinkRole.dom), isTrue);

    final chastity = searchProfiles(
      people,
      const SearchFilters(kinks: {Kink.chastity}),
      me.location,
      me: me,
    );
    expect(chastity.every((p) => p.kinks.contains(Kink.chastity)), isTrue);

    final safe = searchProfiles(
      people,
      const SearchFilters(hideClashes: true),
      me.location,
      me: me,
    );
    expect(safe.every((p) => kinkClashes(me, p).isEmpty), isTrue);
    expect(safe.length, lessThan(people.length));

    final json = const SearchFilters(
      roles: {KinkRole.sub},
      kinks: {Kink.pegging},
      hideClashes: true,
    ).toJson();
    final back = SearchFilters.fromJson(json);
    expect(back.roles, {KinkRole.sub});
    expect(back.kinks, {Kink.pegging});
    expect(back.hideClashes, isTrue);
  });
}
