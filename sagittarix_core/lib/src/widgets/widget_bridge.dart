// Bridge between the Sagittarix apps and SagittWidgets. Nobody writes into
// another component: each app publishes a small snapshot of itself in its
// own component, and the widgets app leaves requests in its own `widgets`
// component, which the apps pick up and answer through their snapshot.
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import '../dom/sub_status.dart';
import '../store/sagittarix_store.dart';

/// Key of the snapshot in each app's own component.
const widgetSnapshotKey = 'widget_snapshot';

/// Component and key where the widgets app keeps its requests.
const widgetsComponentId = 'widgets';
const widgetRequestsKey = 'requests';

/// Picks one item at random, proportionally to [weight], skipping items for
/// which [avoid] is true unless that would leave nothing.
T? pickWeighted<T>(
  List<T> items,
  double Function(T) weight, {
  bool Function(T)? avoid,
  Random? random,
}) {
  var pool = items;
  if (pool.length > 1 && avoid != null) {
    pool = [for (final item in pool) if (!avoid(item)) item];
  }
  if (pool.isEmpty) return null;
  final total = pool.fold<double>(0, (sum, item) => sum + weight(item));
  var roll = (random ?? Random()).nextDouble() * total;
  for (final item in pool) {
    roll -= weight(item);
    if (roll < 0) return item;
  }
  return pool.last;
}

class WidgetPhrase {
  const WidgetPhrase({required this.id, required this.text, this.weight = 1});

  factory WidgetPhrase.fromJson(Map<String, dynamic> json) => WidgetPhrase(
    id: '${json['id'] ?? ''}',
    text: '${json['text'] ?? ''}',
    weight: (json['weight'] as num?)?.toDouble() ?? 1,
  );

  final String id;
  final String text;
  final double weight;

  Map<String, Object?> toJson() => {'id': id, 'text': text, 'weight': weight};
}

class WidgetSnapshot {
  const WidgetSnapshot({
    required this.app,
    this.exe = '',
    this.accent = 0xFF8B5CF6,
    this.neutral = false,
    this.status = const {},
    this.phrase,
    this.phrases = const [],
    this.lastRequestId = 0,
    this.at,
  });

  /// Never throws: fields missing in an older app's snapshot get defaults.
  factory WidgetSnapshot.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic>? map(Object? v) =>
        v is Map ? Map<String, dynamic>.from(v) : null;
    final phrase = map(json['phrase']);
    return WidgetSnapshot(
      app: '${json['app'] ?? ''}',
      exe: '${json['exe'] ?? ''}',
      accent: (json['accent'] as num?)?.toInt() ?? 0xFF8B5CF6,
      neutral: json['neutral'] == true,
      status: map(json['status']) ?? const {},
      phrase: phrase == null ? null : WidgetPhrase.fromJson(phrase),
      phrases: [
        for (final p in json['phrases'] as List? ?? const [])
          if (map(p) case final m?) WidgetPhrase.fromJson(m),
      ],
      lastRequestId: (json['last_request_id'] as num?)?.toInt() ?? 0,
      at: DateTime.tryParse('${json['at'] ?? ''}'),
    );
  }

  final String app;

  /// The app's executable, to start it when it is not running.
  final String exe;
  final int accent;
  final bool neutral;

  /// What Sagitt.Dom would see at /status (`SubStatus` json).
  final Map<String, Object?> status;
  final WidgetPhrase? phrase;

  /// Phrases the app could show now (the reroll pool).
  final List<WidgetPhrase> phrases;

  /// Newest widget request the app has handled.
  final int lastRequestId;
  final DateTime? at;

  SubStatus get subStatus => SubStatus.fromJson(Map<String, dynamic>.from(status));

  /// The app refreshes its snapshot every 30 s while it runs.
  bool isRunning(DateTime now) =>
      at != null && now.difference(at!) < const Duration(seconds: 75);

  Map<String, Object?> toJson() => {
    'app': app,
    'exe': exe,
    'accent': accent,
    'neutral': neutral,
    'status': status,
    'phrase': phrase?.toJson(),
    'phrases': [for (final p in phrases) p.toJson()],
    'last_request_id': lastRequestId,
    'at': at?.toUtc().toIso8601String(),
  };
}

enum WidgetRequestKind { reroll, panic, focus }

class WidgetRequest {
  const WidgetRequest({
    required this.id,
    required this.app,
    required this.kind,
    this.phraseId,
  });

  /// Null for an unknown kind (from a newer widgets app).
  static WidgetRequest? fromJson(Map<String, dynamic> json) {
    final kind = WidgetRequestKind.values
        .where((k) => k.name == json['kind'])
        .firstOrNull;
    if (kind == null) return null;
    return WidgetRequest(
      id: (json['id'] as num?)?.toInt() ?? 0,
      app: '${json['app'] ?? ''}',
      kind: kind,
      phraseId: json['phrase_id'] as String?,
    );
  }

  /// When it was made, in microseconds since epoch; also orders requests.
  final int id;
  final String app;
  final WidgetRequestKind kind;
  final String? phraseId;

  Map<String, Object?> toJson() => {
    'id': id,
    'app': app,
    'kind': kind.name,
    'phrase_id': ?phraseId,
  };
}

Future<WidgetSnapshot?> readWidgetSnapshot(String app) async {
  final raw = await readSagittarixDocument(app, widgetSnapshotKey);
  if (raw == null) return null;
  try {
    return WidgetSnapshot.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  } catch (_) {
    return null; // a broken snapshot must not break the widgets
  }
}

/// All stored requests, oldest first (unknown or broken entries skipped).
List<WidgetRequest> decodeWidgetRequests(String? raw) {
  if (raw == null) return const [];
  try {
    return [
      for (final item in jsonDecode(raw) as List)
        if (item is Map)
          ?WidgetRequest.fromJson(Map<String, dynamic>.from(item)),
    ]..sort((a, b) => a.id.compareTo(b.id));
  } catch (_) {
    return const [];
  }
}

Future<List<WidgetRequest>> pendingWidgetRequests(
  String app,
  int lastHandled,
) async => [
  for (final r in decodeWidgetRequests(
    await readSagittarixDocument(widgetsComponentId, widgetRequestsKey),
  ))
    if (r.app == app && r.id > lastHandled) r,
];

/// What an app should act on: the newest reroll, and only a focus or panic
/// younger than 10 s (an old one must not fire when the app starts later).
List<WidgetRequest> requestsToApply(List<WidgetRequest> pending, DateTime now) {
  final cutoff = now.subtract(const Duration(seconds: 10)).microsecondsSinceEpoch;
  WidgetRequest? newest(WidgetRequestKind k) =>
      pending.where((r) => r.kind == k).fold<WidgetRequest?>(
        null,
        (best, r) => best == null || r.id > best.id ? r : best,
      );
  final focus = newest(WidgetRequestKind.focus);
  return [
    ?newest(WidgetRequestKind.reroll),
    if (focus != null && focus.id >= cutoff) focus,
    for (final r in pending)
      if (r.kind == WidgetRequestKind.panic && r.id >= cutoff) r,
  ]..sort((a, b) => a.id.compareTo(b.id));
}

/// The newest request the app handled before, from its own last snapshot,
/// so a restart does not replay the queue.
int handledWidgetRequest(SagittarixComponent own) {
  try {
    final raw = own.getString(widgetSnapshotKey);
    if (raw == null) return 0;
    return WidgetSnapshot.fromJson(jsonDecode(raw) as Map<String, dynamic>).lastRequestId;
  } catch (_) {
    return 0;
  }
}

/// For apps the widgets only need to find and bring forward (Sagitt.Dom):
/// publishes a minimal snapshot and answers `focus` requests.
WidgetRequestWatcher startWidgetPresence(
  SagittarixComponent store, {
  required String app,
  required String exe,
  required Future<void> Function() focus,
}) {
  var handled = handledWidgetRequest(store);
  void publish() => unawaited(
    store.setString(
      widgetSnapshotKey,
      jsonEncode(
        WidgetSnapshot(
          app: app,
          exe: exe,
          lastRequestId: handled,
          at: DateTime.now(),
        ).toJson(),
      ),
    ),
  );
  publish();
  return WidgetRequestWatcher(
    app: app,
    lastHandled: () => handled,
    onRequest: (request) async {
      if (request.kind == WidgetRequestKind.focus) await focus();
      handled = request.id;
      publish();
    },
    heartbeat: () async => publish(),
  )..start();
}

/// Runs in an app: answers widget requests within ~1 s and refreshes the
/// app's snapshot every 30 s so the widgets know it is running.
class WidgetRequestWatcher {
  WidgetRequestWatcher({
    required this.app,
    required this.lastHandled,
    required this.onRequest,
    required this.heartbeat,
  });

  final String app;
  final int Function() lastHandled;
  final Future<void> Function(WidgetRequest request) onRequest;
  final Future<void> Function() heartbeat;

  Timer? _poll, _beat;
  int? _version;
  bool _busy = false;

  void start() {
    _poll ??= Timer.periodic(const Duration(seconds: 1), (_) => check());
    _beat ??= Timer.periodic(const Duration(seconds: 30), (_) => heartbeat());
    unawaited(check(force: true));
  }

  void stop() {
    _poll?.cancel();
    _beat?.cancel();
    _poll = _beat = null;
  }

  /// Reads requests when the database changed (or always with [force]).
  Future<void> check({bool force = false}) async {
    if (_busy) return;
    _busy = true;
    try {
      final version = await sagittarixDataVersion();
      if (!force && version == _version) return;
      _version = version;
      final pending = await pendingWidgetRequests(app, lastHandled());
      for (final r in requestsToApply(pending, DateTime.now())) {
        await onRequest(r);
      }
    } catch (_) {
      // The database may be busy; the next tick tries again.
    } finally {
      _busy = false;
    }
  }
}
