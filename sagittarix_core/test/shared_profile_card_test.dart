import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

SharedProfileCard _card({String title = 'Night owl'}) => SharedProfileCard(
  owner: 'puppy',
  appName: 'sagitt.puppy',
  name: 'Robin',
  title: title,
  level: 7,
  photoBase64: 'AAAA',
  facts: const ['31'],
  badges: const [SharedCardBadge(title: 'First step', category: 'Training')],
  updatedAt: DateTime.utc(2026, 11, 18),
);

void main() {
  late Directory dir;

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    dir = await Directory.systemTemp.createTemp('sagittarix_card_test');
    debugUseSagittarixDatabaseAt('${dir.path}${Platform.pathSeparator}t.db');
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    debugUseSagittarixDatabaseAt('${dir.path}${Platform.pathSeparator}x.db');
    try {
      await dir.delete(recursive: true);
    } catch (_) {
      // Windows may still hold the WAL files for a moment.
    }
  });

  test('a published card can be read back whole', () async {
    await SharedProfiles.publish(_card());
    final card = await SharedProfiles.read('puppy');
    expect(card, isNotNull);
    expect(card!.contentKey, _card().contentKey);
    expect(card.level, 7);
    expect(card.badges.single.title, 'First step');
  });

  test('cards never show up as shared collections', () async {
    await SharedProfiles.publish(_card());
    expect(await SharedCollections.list(), isEmpty);
    expect(await SharedCollections.list(owner: 'puppy'), isEmpty);
  });

  test('withdrawing removes the card', () async {
    await SharedProfiles.publish(_card());
    await SharedProfiles.unpublish('puppy');
    expect(await SharedProfiles.read('puppy'), isNull);
  });

  test('the content key ignores the time but not the content', () {
    final later = SharedProfileCard(
      owner: 'puppy',
      appName: 'sagitt.puppy',
      name: 'Robin',
      title: 'Night owl',
      level: 7,
      photoBase64: 'AAAA',
      facts: const ['31'],
      badges: const [
        SharedCardBadge(title: 'First step', category: 'Training'),
      ],
      updatedAt: DateTime.utc(2030),
    );
    expect(later.contentKey, _card().contentKey);
    expect(_card(title: 'Other').contentKey, isNot(_card().contentKey));
  });

  test('a damaged card is ignored', () {
    final broken = SharedCollection(
      owner: 'puppy',
      ownerName: 'sagitt.puppy',
      id: sharedProfileCardId,
      name: 'x',
      description: '{broken',
      items: const [],
      updatedAt: DateTime.utc(2026),
    );
    expect(SharedProfileCard.fromCollection(broken), isNull);
  });
}
