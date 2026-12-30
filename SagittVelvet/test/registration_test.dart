import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_velvet/data/demo_repository.dart';
import 'package:sagitt_velvet/models/models.dart';

Registration _reg(DateTime birth, {bool rules = true}) => Registration(
  nick: 'Vixen',
  birthDate: birth,
  gender: Gender.woman,
  orientation: SexualOrientation.bisexual,
  city: 'Kraków',
  lookingFor: const {ConnectionType.oneNight},
  role: KinkRole.sub,
  acceptedRules: rules,
);

void main() {
  final today = DateTime(2026, 11, 20);

  test('the age comes from the birth date, to the day', () {
    expect(ageOn(DateTime(2008, 11, 21), today), 17);
    expect(ageOn(DateTime(2008, 11, 20), today), 18);
    expect(_reg(DateTime(2008, 11, 21)).problem(today), contains('adults'));
    expect(_reg(DateTime(2008, 11, 20)).problem(today), isNull);
    expect(_reg(DateTime(1990), rules: false).problem(today), contains('rules'));
  });

  test('a new account signs in, a minor never gets one', () async {
    final repo = DemoRepository(simulate: false);
    addTearDown(repo.dispose);
    final now = DateTime.now();
    await expectLater(
      repo.register(_reg(DateTime(now.year - 16, now.month, now.day))),
      throwsArgumentError,
    );
    expect(repo.signedIn, isFalse);
    await repo.register(_reg(DateTime(now.year - 30, 1, 1)));
    expect(repo.signedIn, isTrue);
    expect(repo.me.nick, 'Vixen');
    expect(repo.me.city, 'Kraków');
    expect(repo.me.role, KinkRole.sub);
    expect(repo.me.age, greaterThanOrEqualTo(29));
  });
}
