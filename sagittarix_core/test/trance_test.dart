import 'package:flutter_test/flutter_test.dart';
import 'package:sagittarix_core/trance.dart';

void main() {
  test('the mantra test forgives case, punctuation and small slips', () {
    expect(mantraAccuracy('I am a good boy.', 'i am a GOOD boy'), 1);
    expect(mantraAccuracy('I obey', ''), 0);
    final slip = mantraAccuracy('I belong to my Dom', 'I belong to my Don');
    expect(slip, greaterThan(.9));
    expect(slip, lessThan(1));
    expect(mantraAccuracy('Good girl', 'something else entirely'), lessThan(.5));
  });

  test('XP only for a full session, a bonus for the mantra', () {
    TranceResult run({required bool done, String typed = 'I obey', int m = 45}) =>
        TranceResult(
          plannedMinutes: m,
          seconds: m * 60,
          completed: done,
          mantra: 'I obey',
          typed: typed,
        );
    expect(run(done: true).xp, 40); // 30 cap + 10
    expect(run(done: true, typed: 'no', m: 10).xp, 10);
    expect(run(done: false).xp, 0);
    expect(run(done: true).summary, contains('100%'));
    expect(run(done: false).summary, startsWith('Trance stopped'));
  });

  test('the toy swells slowly and never goes above the cap', () {
    var top = 0.0, bottom = 1.0;
    for (var ms = 0; ms < 8000; ms += 100) {
      final level = tranceToyLevel(Duration(milliseconds: ms), .6);
      top = level > top ? level : top;
      bottom = level < bottom ? level : bottom;
    }
    expect(top, lessThanOrEqualTo(.6));
    expect(top, greaterThan(.59));
    expect(bottom, closeTo(.15, .01));
    expect(tranceToyLevel(Duration.zero, 0), 0);
  });
}
