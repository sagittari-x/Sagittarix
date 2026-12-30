import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagittarix_core/sagittarix_core.dart';
import 'package:sagittarix_core/widget_bridge.dart';

WidgetRequest req(int id, WidgetRequestKind kind, {String app = 'puppy'}) =>
    WidgetRequest(id: id, app: app, kind: kind);

int micros(DateTime t) => t.microsecondsSinceEpoch;

void main() {
  group('pickWeighted', () {
    double w(String _) => 1;

    test('avoids current when possible', () {
      for (var seed = 0; seed < 20; seed++) {
        expect(
          pickWeighted(['a', 'b'], w, avoid: (s) => s == 'a', random: Random(seed)),
          'b',
        );
      }
    });

    test('single item is returned even if avoided', () {
      expect(pickWeighted(['a'], w, avoid: (s) => s == 'a'), 'a');
    });

    test('empty list gives null', () {
      expect(pickWeighted(<String>[], w), isNull);
    });
  });

  group('WidgetSnapshot', () {
    test('snapshot from older app parses with defaults', () {
      final s = WidgetSnapshot.fromJson({'app': 'puppy'});
      expect(s.phrases, isEmpty);
      expect(s.phrase, isNull);
      expect(s.lastRequestId, 0);
      expect(s.subStatus.level, 1);
      expect(s.accent, 0xFF8B5CF6);
    });

    test('round-trips through json', () {
      final s = WidgetSnapshot(
        app: 'kitty',
        exe: r'C:\a.exe',
        accent: 0xFFFF4FA3,
        neutral: true,
        status: const {'level': 3},
        phrase: const WidgetPhrase(id: 'p1', text: 'Hi', weight: 2),
        phrases: const [WidgetPhrase(id: 'p1', text: 'Hi', weight: 2)],
        lastRequestId: 42,
        at: DateTime.utc(2026, 11, 25, 12),
      );
      final back = WidgetSnapshot.fromJson(
        jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>,
      );
      expect(back.app, 'kitty');
      expect(back.neutral, isTrue);
      expect(back.phrase!.text, 'Hi');
      expect(back.phrases.single.weight, 2);
      expect(back.lastRequestId, 42);
      expect(back.subStatus.level, 3);
      expect(back.at, DateTime.utc(2026, 11, 25, 12));
    });

    test('isRunning within 75 seconds', () {
      final now = DateTime.utc(2026, 11, 25, 12);
      WidgetSnapshot at(int s) => WidgetSnapshot.fromJson({
        'app': 'puppy',
        'at': now.subtract(Duration(seconds: s)).toIso8601String(),
      });
      expect(at(74).isRunning(now), isTrue);
      expect(at(76).isRunning(now), isFalse);
    });
  });

  group('requestsToApply', () {
    final now = DateTime.utc(2026, 11, 25, 12);

    test('only newest reroll is applied', () {
      final out = requestsToApply([
        req(1, WidgetRequestKind.reroll),
        req(2, WidgetRequestKind.reroll),
        req(3, WidgetRequestKind.reroll),
      ], now);
      expect(out.map((r) => r.id), [3]);
    });

    test('stale panic is dropped', () {
      final stale = micros(now.subtract(const Duration(seconds: 11)));
      final fresh = micros(now.subtract(const Duration(seconds: 2)));
      expect(requestsToApply([req(stale, WidgetRequestKind.panic)], now), isEmpty);
      expect(
        requestsToApply([req(fresh, WidgetRequestKind.panic)], now).single.id,
        fresh,
      );
    });

    test('stale focus is dropped', () {
      final stale = micros(now.subtract(const Duration(seconds: 11)));
      expect(requestsToApply([req(stale, WidgetRequestKind.focus)], now), isEmpty);
    });

    test('keeps order by id across kinds', () {
      final out = requestsToApply([
        req(micros(now), WidgetRequestKind.focus),
        req(4, WidgetRequestKind.reroll),
      ], now);
      expect(out.map((r) => r.id), [4, micros(now)]);
    });
  });

  group('stored requests', () {
    late Directory dir;

    setUp(() async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      dir = await Directory.systemTemp.createTemp('sagittarix_bridge');
      debugUseSagittarixDatabaseAt('${dir.path}${Platform.pathSeparator}t.db');
    });

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      debugUseSagittarixDatabaseAt('${dir.path}${Platform.pathSeparator}x.db');
    });

    test('pending filters by app and lastHandled', () async {
      final widgets = await openSagittarixComponent('widgets', name: 'w', version: 1);
      await widgets.setString(
        widgetRequestsKey,
        jsonEncode([
          req(1, WidgetRequestKind.reroll).toJson(),
          req(2, WidgetRequestKind.reroll, app: 'kitty').toJson(),
          req(3, WidgetRequestKind.focus).toJson(),
        ]),
      );
      final out = await pendingWidgetRequests('puppy', 1);
      expect(out.map((r) => r.id), [3]);
    });

    test('no requests document gives an empty list', () async {
      expect(await pendingWidgetRequests('puppy', 0), isEmpty);
    });

    test('readWidgetSnapshot returns null without an app', () async {
      expect(await readWidgetSnapshot('puppy'), isNull);
    });

    test('presence publishes a snapshot and answers focus', () async {
      final dom = await openSagittarixComponent('dom', name: 'd', version: 1);
      var focused = 0;
      final watcher = startWidgetPresence(
        dom,
        app: 'dom',
        exe: r'C:\dom.exe',
        focus: () async => focused++,
      );
      addTearDown(watcher.stop);
      final first = await readWidgetSnapshot('dom');
      expect(first!.exe, r'C:\dom.exe');
      expect(first.isRunning(DateTime.now()), isTrue);

      final widgets = await openSagittarixComponent('widgets', name: 'w', version: 1);
      final id = DateTime.now().microsecondsSinceEpoch;
      await widgets.setString(
        widgetRequestsKey,
        jsonEncode([WidgetRequest(id: id, app: 'dom', kind: WidgetRequestKind.focus).toJson()]),
      );
      await watcher.check(force: true);
      expect(focused, 1);
      expect((await readWidgetSnapshot('dom'))!.lastRequestId, id);
      await watcher.check(force: true);
      expect(focused, 1);
    });

    test('handled request id survives a restart', () async {
      final puppy = await openSagittarixComponent('puppy', name: 'p', version: 1);
      expect(handledWidgetRequest(puppy), 0);
      await puppy.setString(
        widgetSnapshotKey,
        jsonEncode(const WidgetSnapshot(app: 'puppy', lastRequestId: 77).toJson()),
      );
      expect(handledWidgetRequest(puppy), 77);
    });

    test('presence does not replay requests handled before a restart', () async {
      final dom = await openSagittarixComponent('dom', name: 'd', version: 1);
      final id = DateTime.now().microsecondsSinceEpoch;
      await dom.setString(
        widgetSnapshotKey,
        jsonEncode(WidgetSnapshot(app: 'dom', lastRequestId: id).toJson()),
      );
      final widgets = await openSagittarixComponent('widgets', name: 'w', version: 1);
      await widgets.setString(
        widgetRequestsKey,
        jsonEncode([WidgetRequest(id: id, app: 'dom', kind: WidgetRequestKind.focus).toJson()]),
      );
      var focused = 0;
      final watcher = startWidgetPresence(
        dom,
        app: 'dom',
        exe: 'x',
        focus: () async => focused++,
      );
      addTearDown(watcher.stop);
      await watcher.check(force: true);
      expect(focused, 0);
    });
  });
}
