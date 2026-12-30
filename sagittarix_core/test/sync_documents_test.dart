import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

SyncDocument doc(Map<String, Object?> favorites, {int minute = 0}) =>
    SyncDocument(
      owner: 'browser',
      collections: {'favorites': favorites},
      modifiedAt: DateTime.utc(2026, 1, 1, 12, minute),
    );

Map<String, Object?> favoritesOf(SyncDocument d) => d.collections['favorites']!;

void main() {
  final now = DateTime.utc(2026, 2);

  group('merge', () {
    SyncDocument merge(SyncDocument? b, SyncDocument l, SyncDocument r) =>
        mergeSyncDocuments(base: b, local: l, remote: r, now: now);

    test('additions from both sides are kept', () {
      final out = merge(
        doc({'a': 1}),
        doc({'a': 1, 'b': 2}),
        doc({'a': 1, 'c': 3}),
      );
      expect(favoritesOf(out), {'a': 1, 'b': 2, 'c': 3});
    });

    test('a deletion on either side propagates', () {
      final base = doc({'a': 1, 'b': 2});
      expect(favoritesOf(merge(base, doc({'b': 2}), base)), {'b': 2});
      expect(favoritesOf(merge(base, base, doc({'a': 1}))), {'a': 1});
    });

    test('a one-sided edit wins; on a conflict the newer document wins', () {
      final base = doc({'a': 1});
      expect(favoritesOf(merge(base, base, doc({'a': 2}))), {'a': 2});
      expect(
        favoritesOf(
          merge(base, doc({'a': 2}, minute: 9), doc({'a': 3}, minute: 1)),
        ),
        {'a': 2},
      );
      expect(
        favoritesOf(
          merge(base, doc({'a': 2}, minute: 1), doc({'a': 3}, minute: 9)),
        ),
        {'a': 3},
      );
    });

    test('an edit beats a deletion, and a first sync deletes nothing', () {
      expect(favoritesOf(merge(doc({'a': 1}), doc({'a': 2}), doc({}))), {
        'a': 2,
      });
      expect(favoritesOf(merge(null, doc({'a': 1}), doc({'b': 2}))), {
        'a': 1,
        'b': 2,
      });
    });

    test('newer document formats are ignored', () {
      final j = doc({})..toJson();
      expect(SyncDocument.fromJson({...j.toJson(), 'version': 99}), isNull);
      expect(SyncDocument.decode('nope'), isNull);
    });
  });

  group('one sync for every app', () {
    late Directory dir;
    late String pc, phone;
    void on(String db) => debugUseSagittarixDatabaseAt(db);

    setUp(() {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      dir = Directory.systemTemp.createTempSync('sagittarix_sync');
      pc = '${dir.path}${Platform.pathSeparator}pc.db';
      phone = '${dir.path}${Platform.pathSeparator}phone.db';
    });

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      on('${dir.path}${Platform.pathSeparator}end.db');
    });

    /// One run of puppy's sync: phone pulls, merges, pushes, commits.
    Future<void> sync() async {
      on(pc);
      final payload =
          jsonDecode(jsonEncode(await CompanionSync.hubPayload())) as Map;
      on(phone);
      final plan = await CompanionSync.plan(remoteKey: 'pc', payload: payload);
      final push = jsonDecode(jsonEncode(plan.toPush)) as Map;
      on(pc);
      expect(await CompanionSync.hubCanAccept(push, plan.stamps), isTrue);
      await CompanionSync.hubStore(push);
      on(phone);
      await plan.commit();
    }

    Future<Map<String, Object?>> favoritesOn(String db) async {
      on(db);
      return favoritesOf((await SyncDocuments.read('browser'))!);
    }

    test('changes and deletions reach the other device', () async {
      on(pc);
      await SyncDocuments.write(doc({'pc': 1, 'gone': 1}));
      await sync();
      expect(await favoritesOn(phone), {'pc': 1, 'gone': 1});

      on(phone);
      await SyncDocuments.write(
        doc({'pc': 1, 'phone': 2}, minute: 5).at(DateTime.now()),
      );
      await sync();
      expect(await favoritesOn(pc), {'pc': 1, 'phone': 2});
      expect(await favoritesOn(phone), {'pc': 1, 'phone': 2});
    });

    test('the hub refuses a push made from an outdated copy', () async {
      on(pc);
      await SyncDocuments.write(doc({'a': 1}));
      final payload =
          jsonDecode(jsonEncode(await CompanionSync.hubPayload())) as Map;
      on(phone);
      await SyncDocuments.write(doc({'b': 1}));
      final plan = await CompanionSync.plan(remoteKey: 'pc', payload: payload);
      on(pc);
      await SyncDocuments.write(doc({'a': 2}, minute: 30));
      expect(
        await CompanionSync.hubCanAccept(plan.toPush, plan.stamps),
        isFalse,
      );
    });
  });
}
