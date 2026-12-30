import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_widgets/data/ecosystem.dart';
import 'package:sagitt_widgets/layout_store.dart';
import 'package:sagittarix_core/sagittarix_core.dart';
import 'package:sagittarix_core/widget_bridge.dart';

Future<SagittarixComponent> publishApp(
  String app, {
  DateTime? at,
  int handled = 0,
}) async {
  final c = await openSagittarixComponent(app, name: app, version: 1);
  await c.setString(
    widgetSnapshotKey,
    jsonEncode(
      WidgetSnapshot(
        app: app,
        exe: r'C:\app.exe',
        phrase: const WidgetPhrase(id: 'a', text: 'Phrase A'),
        phrases: const [
          WidgetPhrase(id: 'a', text: 'Phrase A'),
          WidgetPhrase(id: 'b', text: 'Phrase B'),
        ],
        lastRequestId: handled,
        at: at,
      ).toJson(),
    ),
  );
  return c;
}

void main() {
  late Directory dir;
  late List<String> started;
  late Ecosystem eco;

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    dir = await Directory.systemTemp.createTemp('widgets_eco');
    debugUseSagittarixDatabaseAt('${dir.path}${Platform.pathSeparator}t.db');
    started = [];
    eco = Ecosystem(
      await LayoutStore.open(),
      startProcess: (exe) async => started.add(exe),
      confirmWait: Duration.zero,
    );
  });

  tearDown(() {
    eco.dispose();
    debugDefaultTargetPlatformOverride = null;
    debugUseSagittarixDatabaseAt('${dir.path}${Platform.pathSeparator}x.db');
  });

  List<WidgetRequest> requests() => decodeWidgetRequests(
    eco.store.component.getString(widgetRequestsKey),
  );

  test('no app data gives an empty state', () async {
    await eco.refresh();
    expect(eco.value.app, isNull);
    expect(eco.value.dom, isNull);
    expect(eco.value.slides, isEmpty);
    expect(eco.value.phraseText, isNull);
  });

  test('reroll writes a request and shows the pending phrase until handled', () async {
    final puppy = await publishApp('puppy', at: DateTime.now());
    await eco.refresh();
    await eco.reroll();
    final r = requests().single;
    expect(r.kind, WidgetRequestKind.reroll);
    expect(r.phraseId, 'b');
    expect(eco.value.phraseText, 'Phrase B');

    // The app answers: current phrase b, request handled.
    await puppy.setString(
      widgetSnapshotKey,
      jsonEncode(
        WidgetSnapshot(
          app: 'puppy',
          phrase: const WidgetPhrase(id: 'b', text: 'Phrase B (app)'),
          lastRequestId: r.id,
          at: DateTime.now(),
        ).toJson(),
      ),
    );
    await eco.refresh();
    expect(eco.value.phraseText, 'Phrase B (app)');
  });

  test('open sends focus when the app runs and never starts a process', () async {
    await publishApp('puppy', at: DateTime.now());
    await eco.refresh();
    await eco.open('puppy');
    expect(requests().single.kind, WidgetRequestKind.focus);
    expect(started, isEmpty);
  });

  test('open starts the exe when the app is not running', () async {
    await publishApp('puppy', at: DateTime.now().subtract(const Duration(minutes: 5)));
    await eco.refresh();
    await eco.open('puppy');
    expect(started, [r'C:\app.exe']);
  });

  test('a second click while the app starts never starts a second copy', () async {
    await publishApp('puppy', at: DateTime.now().subtract(const Duration(minutes: 5)));
    await eco.refresh();
    await Future.wait([eco.open('puppy'), eco.open('puppy')]);
    await eco.open('puppy');
    expect(started, hasLength(1));
  });

  test('an app that only looks closed (after sleep) answers focus and is not started again', () async {
    eco.dispose();
    eco = Ecosystem(
      await LayoutStore.open(),
      startProcess: (exe) async => started.add(exe),
      confirmWait: const Duration(seconds: 2),
    );
    final puppy = await publishApp(
      'puppy',
      at: DateTime.now().subtract(const Duration(minutes: 5)),
    );
    await eco.refresh();
    // The app wakes up and handles the focus request.
    unawaited(Future<void>.delayed(const Duration(milliseconds: 200), () async {
      final id = requests().last.id;
      await puppy.setString(
        widgetSnapshotKey,
        jsonEncode(WidgetSnapshot(app: 'puppy', lastRequestId: id, at: DateTime.now()).toJson()),
      );
    }));
    await eco.open('puppy');
    expect(started, isEmpty);
  });

  test('panic starts the app when it is not running', () async {
    await publishApp('puppy', at: DateTime.now().subtract(const Duration(minutes: 5)));
    await eco.refresh();
    await eco.panic();
    expect(requests().single.kind, WidgetRequestKind.panic);
    expect(started, [r'C:\app.exe']);
  });

  test('panic leaves a panic request for the app', () async {
    await publishApp('puppy', at: DateTime.now());
    await eco.refresh();
    await eco.panic();
    expect(requests().single.kind, WidgetRequestKind.panic);
  });

  test('requests are capped at 50', () async {
    await publishApp('puppy', at: DateTime.now());
    await eco.refresh();
    for (var i = 0; i < 55; i++) {
      await eco.panic();
    }
    expect(requests().length, 50);
  });

  test('chosen source wins over the first app found', () async {
    await publishApp('puppy', at: DateTime.now());
    await publishApp('kitty', at: DateTime.now());
    await eco.store.setSource('kitty');
    await eco.refresh();
    expect(eco.value.app!.app, 'kitty');
  });
}
