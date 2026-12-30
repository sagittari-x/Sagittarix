import 'package:sagitt_kitty/main.dart';
import 'package:flutter_test/flutter_test.dart';

UserPhrase phrase(String id, {bool enabled = true}) => UserPhrase(
  id: id,
  text: 'Phrase $id',
  enabled: enabled,
  minimumLevel: 1,
);

void main() {
  final now = DateTime(2026, 11, 25, 12);
  final data = LocalAppData(
    phrases: [phrase('a'), phrase('b'), phrase('off', enabled: false)],
    currentPhraseId: 'a',
  );

  test('snapshot lists only phrases the app could show', () {
    final s = buildWidgetSnapshot(data, now, 7);
    expect(s.phrases.map((p) => p.id), ['a', 'b']);
    expect(s.phrase!.id, 'a');
    expect(s.lastRequestId, 7);
    expect(s.app, 'kitty');
  });

  test('reroll applies the phrase the widget chose', () {
    expect(applyWidgetReroll(data, 'b', now).currentPhraseId, 'b');
  });

  test('reroll to a phrase that no longer qualifies picks another', () {
    final next = applyWidgetReroll(data, 'off', now);
    expect(next.currentPhraseId, 'b');
  });
}
