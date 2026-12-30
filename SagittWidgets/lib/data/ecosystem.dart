// Everything the widgets show, read from the other apps' components
// (read-only), plus the requests the widgets leave in their own component.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:sagittarix_core/dom_link.dart';
import 'package:sagittarix_core/sagittarix_core.dart';
import 'package:sagittarix_core/widget_bridge.dart';

import '../layout_store.dart';

/// Apps that can drive the phrase / progress widgets, in lookup order.
const phraseSources = ['puppy', 'kitty'];

class EcosystemState {
  const EcosystemState({
    this.app,
    this.dom,
    this.domApp,
    this.slides = const [],
    this.phraseText,
  });

  /// Snapshot of the source app (puppy or kitty).
  final WidgetSnapshot? app;

  /// What the Dom last saw of the sub (Sagitt.Dom's `link.last_status`).
  final SubStatus? dom;

  /// Sagitt.Dom's own presence snapshot (to open or focus it).
  final WidgetSnapshot? domApp;

  /// Pictures shared by sagitt.browser (videos left out).
  final List<SharedMediaItem> slides;

  /// The phrase to show: a rerolled one until the app confirms it.
  final String? phraseText;
}

class Ecosystem extends ValueNotifier<EcosystemState> {
  Ecosystem(
    this.store, {
    Future<void> Function(String exe)? startProcess,
    DateTime Function()? clock,
    this.confirmWait = const Duration(milliseconds: 2500),
  }) : _startProcess = startProcess ?? _detached,
       _clock = clock ?? DateTime.now,
       super(const EcosystemState());

  final LayoutStore store;
  final Future<void> Function(String exe) _startProcess;
  final DateTime Function() _clock;

  /// How long a seemingly closed app gets to answer before it is started:
  /// after sleep its snapshot looks stale although it still runs.
  final Duration confirmWait;

  /// Apps being started (or just started) by us: never start them twice.
  final _launching = <String, DateTime>{};

  Timer? _poll;
  int? _version;
  int? _pendingId;
  String? _pendingText;

  static Future<void> _detached(String exe) =>
      Process.start(exe, const [], mode: ProcessStartMode.detached);

  void start() {
    _poll ??= Timer.periodic(const Duration(seconds: 2), (_) => _tick());
    unawaited(refresh());
  }

  Future<void> _tick() async {
    try {
      final v = await sagittarixDataVersion();
      if (v == _version) return;
      _version = v;
      await refresh();
    } catch (_) {
      // Busy database: try again on the next tick.
    }
  }

  Future<void> refresh() async {
    WidgetSnapshot? app;
    final preferred = store.source;
    for (final id in [?preferred, ...phraseSources]) {
      app = await readWidgetSnapshot(id);
      if (app != null) break;
    }
    if (app != null && _pendingId != null && app.lastRequestId >= _pendingId!) {
      _pendingId = _pendingText = null;
    }
    value = EcosystemState(
      app: app,
      dom: await _readDom(),
      domApp: await readWidgetSnapshot('dom'),
      slides: await _readSlides(),
      phraseText: _pendingText ?? app?.phrase?.text,
    );
  }

  static Future<SubStatus?> _readDom() async {
    final raw = await readSagittarixDocument('dom', 'link');
    if (raw == null) return null;
    try {
      final status = (jsonDecode(raw) as Map)['last_status'];
      return status is Map
          ? SubStatus.fromJson(Map<String, dynamic>.from(status))
          : null;
    } catch (_) {
      return null;
    }
  }

  static Future<List<SharedMediaItem>> _readSlides() async {
    try {
      return [
        for (final c in await SharedCollections.list(owner: 'browser'))
          for (final item in c.items)
            if (!item.isVideo) item,
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Asks the source app for another phrase and shows it right away.
  Future<void> reroll() async {
    final app = value.app;
    if (app == null) return;
    final pick = pickWeighted(
      app.phrases,
      (p) => p.weight,
      avoid: (p) => p.id == app.phrase?.id,
    );
    if (pick == null) return;
    final r = await _send(app.app, WidgetRequestKind.reroll, phraseId: pick.id);
    _pendingId = r.id;
    _pendingText = pick.text;
    value = EcosystemState(
      app: app,
      dom: value.dom,
      domApp: value.domApp,
      slides: value.slides,
      phraseText: pick.text,
    );
  }

  /// Panic always reaches the app: a closed app is started and applies it.
  Future<void> panic() async {
    final app = value.app;
    if (app != null) await _deliver(app.app, WidgetRequestKind.panic);
  }

  /// Brings [appId] forward when it runs, otherwise starts its exe.
  Future<void> open(String appId) => _deliver(appId, WidgetRequestKind.focus);

  /// Sends [kind] to [appId]; starts the app only when it does not answer
  /// and is not already being started (two copies would lose data).
  Future<void> _deliver(String appId, WidgetRequestKind kind) async {
    final snap = appId == 'dom' ? value.domApp : await readWidgetSnapshot(appId);
    if (snap == null) return;
    final r = await _send(appId, kind);
    if (snap.isRunning(_clock())) return;
    final since = _launching[appId];
    if (since != null && _clock().difference(since) < const Duration(seconds: 20)) return;
    _launching[appId] = _clock();
    if (await _answered(appId, r.id)) {
      _launching.remove(appId);
      return;
    }
    if (snap.exe.isNotEmpty) await _startProcess(snap.exe);
  }

  Future<bool> _answered(String appId, int id) async {
    final end = DateTime.now().add(confirmWait);
    while (true) {
      final snap = await readWidgetSnapshot(appId);
      if (snap != null && snap.lastRequestId >= id) return true;
      if (DateTime.now().isAfter(end)) return false;
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }

  Future<WidgetRequest> _send(
    String app,
    WidgetRequestKind kind, {
    String? phraseId,
  }) async {
    final old = decodeWidgetRequests(store.component.getString(widgetRequestsKey));
    var id = _clock().microsecondsSinceEpoch;
    if (old.isNotEmpty && id <= old.last.id) id = old.last.id + 1;
    final r = WidgetRequest(id: id, app: app, kind: kind, phraseId: phraseId);
    final kept = [...old, r];
    await store.component.setString(
      widgetRequestsKey,
      jsonEncode([
        for (final x in kept.skip(kept.length > 50 ? kept.length - 50 : 0))
          x.toJson(),
      ]),
    );
    return r;
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }
}
