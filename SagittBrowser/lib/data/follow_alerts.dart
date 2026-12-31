import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:workmanager/workmanager.dart';

import '../api/booru_client.dart';
import '../models/post.dart';
import 'library_storage.dart';
import 'library_store.dart';

/// Shows one system notification.
typedef AlertSink = Future<void> Function(String title, String body);

/// Announces new posts in followed tags with a system notification, at most
/// once every [LibraryStore.alertMinutes]. Nothing stays in the
/// notification bar in between: a notification appears only when a followed
/// tag got something new.
///
/// On Android the checks run as a system background task (WorkManager), so
/// they go on with the app closed. On Windows they run while the app is open
/// and not in front (minimized or behind other windows).
///
/// Each new post is announced once. What was announced is kept in the
/// library storage, so the app and the background task share it.
class FollowAlerts {
  FollowAlerts(
    this._store, {
    AlertSink? sink,
    Future<bool> Function()? ask,
    this.onOpen,
    DateTime Function()? clock,
  }) : _sink = sink ?? SystemAlerts.show,
       _ask = ask ?? SystemAlerts.askPermission,
       _clock = clock ?? DateTime.now;

  final LibraryStore _store;
  final AlertSink _sink;
  final Future<bool> Function() _ask;
  final DateTime Function() _clock;

  /// Tapping a notification (opens the Following tab).
  final VoidCallback? onOpen;

  static const _stateKey = 'follow_alerts_v1';
  static const _frontKey = 'follow_alerts_front';
  static const _taskName = 'sagitt_browser_new_posts';

  /// The background task's frequency on Android can't go below this.
  static const _androidMinimum = 15;

  static bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Timer? _timer;
  bool _inFront = true;
  bool _running = false;
  bool? _scheduled;
  int? _minutes;
  bool _askedPermission = false;

  void start() {
    SystemAlerts.onOpen = onOpen;
    _store.addListener(_apply);
    _apply();
    // A tap that started the app, or reaches it while it runs.
    unawaited(SystemAlerts.listen());
  }

  /// The app came to the front or went away. On Android the background task
  /// stays quiet while the app is in front.
  set inFront(bool v) {
    _inFront = v;
    if (_android) {
      unawaited(
        _store.storage.write(
          _frontKey,
          v ? '${_clock().millisecondsSinceEpoch}' : '',
        ),
      );
    }
  }

  bool get _on => _store.newPostAlerts && _store.followed.isNotEmpty;

  void _apply() {
    final on = _on;
    if (on && !_askedPermission) {
      _askedPermission = true;
      unawaited(_askPermission());
    }
    if (!_store.newPostAlerts) _askedPermission = false;
    if (_android) {
      _schedule(on);
      return;
    }
    if (!on) {
      _timer?.cancel();
      _timer = null;
      _minutes = null;
      return;
    }
    if (_timer != null && _minutes == _store.alertMinutes) return;
    _minutes = _store.alertMinutes;
    _timer?.cancel();
    _timer = Timer.periodic(Duration(minutes: _minutes!), (_) => check());
  }

  /// Without the permission nothing would ever arrive: the setting goes off
  /// again instead of only looking on.
  Future<void> _askPermission() async {
    if (await _ask()) return;
    _store
      ..alertsRefused = true
      ..newPostAlerts = false;
  }

  /// Registers or cancels the Android background task.
  void _schedule(bool on) {
    if (_scheduled == on && (!on || _minutes == _store.alertMinutes)) return;
    _scheduled = on;
    _minutes = on ? _store.alertMinutes : null;
    unawaited(() async {
      try {
        final wm = Workmanager();
        if (!on) {
          await wm.cancelByUniqueName(_taskName);
          return;
        }
        await wm.registerPeriodicTask(
          _taskName,
          _taskName,
          frequency: Duration(
            minutes: _store.alertMinutes < _androidMinimum
                ? _androidMinimum
                : _store.alertMinutes,
          ),
          constraints: Constraints(networkType: NetworkType.connected),
          existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
        );
      } catch (e) {
        debugPrint('SagittBrowser: background checks unavailable: $e');
      }
    }());
  }

  /// One check while the app runs (Windows); quiet while it is in front.
  Future<void> check() async {
    if (_running || _inFront) return;
    _running = true;
    try {
      await announceNew(_store, _sink, now: _clock());
    } finally {
      _running = false;
    }
  }

  /// Looks for posts newer than both what the user saw and what was already
  /// announced, and shows one notification for all followed tags, unless
  /// one was shown less than [LibraryStore.alertMinutes] ago (then the news
  /// waits for the next check). Returns whether a notification was shown.
  static Future<bool> announceNew(
    LibraryStore store,
    AlertSink sink, {
    required DateTime now,
  }) async {
    if (!store.newPostAlerts || store.followed.isEmpty) return false;
    final state = _AlertState.read(store.storage.read(_stateKey));
    try {
      final news = <String, int>{};
      final newest = <String, int>{};
      final bySite = <String, List<FollowedTag>>{};
      for (final f in store.followed) {
        final source = store.sourceById(f.sourceId);
        if (!source.available) continue;
        (bySite[Uri.parse(source.api).host] ??= []).add(f);
      }
      await Future.wait([
        for (final tags in bySite.values)
          () async {
            // One tag at a time per site, never in the user's way.
            for (final f in tags) {
              final List<Post> posts;
              try {
                posts = await store
                    .clientFor(store.sourceById(f.sourceId))
                    .search(f.tag, limit: 30, background: true);
              } on BooruException catch (e) {
                if (e.rateLimited) return;
                continue;
              }
              if (posts.isEmpty) continue;
              final top = posts
                  .map((p) => p.id)
                  .reduce((a, b) => a > b ? a : b);
              final seen = f.lastSeenId > (state.ids[f.key] ?? 0)
                  ? f.lastSeenId
                  : state.ids[f.key] ?? 0;
              // Never opened nor checked: what is there now is the start.
              if (seen == 0) {
                state.ids[f.key] = top;
                continue;
              }
              final fresh = posts
                  .where((p) => p.id > seen && store.isVisible(p))
                  .length;
              if (fresh > 0) {
                news[f.tag] = (news[f.tag] ?? 0) + fresh;
                newest[f.key] = top;
              }
            }
          }(),
      ]);
      if (news.isEmpty) return false;
      final last = state.lastShown;
      // A minute's slack: system schedulers fire a little early or late.
      if (last != null &&
          now.difference(last).inMinutes < store.alertMinutes - 1) {
        return false;
      }
      final total = news.values.fold(0, (a, b) => a + b);
      final parts = [
        for (final e
            in (news.entries.toList()
              ..sort((a, b) => b.value.compareTo(a.value))))
          '${e.value} in ${e.key}',
      ];
      await sink(
        '$total new post${total == 1 ? '' : 's'}',
        parts.take(4).join(' · ') + (parts.length > 4 ? ' · …' : ''),
      );
      state.ids.addAll(newest);
      state.lastShown = now;
      return true;
    } catch (e) {
      debugPrint('SagittBrowser: new-post check failed: $e');
      return false;
    } finally {
      // Unfollowed tags drop out.
      final keys = {for (final f in store.followed) f.key};
      state.ids.removeWhere((k, _) => !keys.contains(k));
      await store.storage.write(_stateKey, state.toJson());
    }
  }

  /// The Android background task: loads the library read-only, checks and
  /// notifies. Skipped while the app is in front.
  static Future<bool> runInBackground() async {
    try {
      final storage = await LibraryStorage.open();
      final front = int.tryParse(storage.read(_frontKey) ?? '');
      final now = DateTime.now();
      // A stale flag (the app was killed in front) stops counting after 6 h.
      if (front != null &&
          now.difference(DateTime.fromMillisecondsSinceEpoch(front)) <
              const Duration(hours: 6)) {
        return true;
      }
      final store = await LibraryStore.load(
        vault: const SecureCredentialVault(),
        storage: storage,
      );
      await announceNew(store, SystemAlerts.show, now: now);
    } catch (e) {
      debugPrint('SagittBrowser: background check failed: $e');
    }
    // Always done: a failed check is simply tried again next time.
    return true;
  }

  /// Prepares the Android background task (call once at start).
  static Future<void> initBackground() async {
    if (!_android) return;
    try {
      await Workmanager().initialize(alertsCallbackDispatcher);
    } catch (e) {
      debugPrint('SagittBrowser: background checks unavailable: $e');
    }
  }

  void dispose() {
    _timer?.cancel();
    _store.removeListener(_apply);
  }
}

/// Entry point of the Android background task.
@pragma('vm:entry-point')
void alertsCallbackDispatcher() {
  Workmanager().executeTask((task, _) async {
    WidgetsFlutterBinding.ensureInitialized();
    return FollowAlerts.runInBackground();
  });
}

/// What was announced: the newest post id per followed tag and when the
/// last notification was shown.
class _AlertState {
  _AlertState(this.ids, this.lastShown);

  final Map<String, int> ids;
  DateTime? lastShown;

  static _AlertState read(String? raw) {
    try {
      if (raw != null) {
        final j = jsonDecode(raw) as Map;
        final last = (j['last'] as num?)?.toInt();
        return _AlertState({
          for (final e in (j['ids'] as Map? ?? const {}).entries)
            '${e.key}': (e.value as num).toInt(),
        }, last == null ? null : DateTime.fromMillisecondsSinceEpoch(last));
      }
    } catch (e) {
      debugPrint('SagittBrowser: could not read new-post state: $e');
    }
    return _AlertState({}, null);
  }

  String toJson() => jsonEncode({
    'ids': ids,
    if (lastShown != null) 'last': lastShown!.millisecondsSinceEpoch,
  });
}

/// System notifications (Android and Windows).
abstract final class SystemAlerts {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static bool _failed = false;
  static VoidCallback? onOpen;

  static bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.android);

  static Future<bool> _init() async {
    if (_ready) return true;
    if (_failed || !_supported) return false;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_browser'),
          windows: WindowsInitializationSettings(
            appName: 'SagittBrowser',
            appUserModelId: 'Sagittarix.SagittBrowser',
            guid: '0efb8f2d-9fb4-4344-a0b8-eb3426bbb359',
          ),
        ),
        onDidReceiveNotificationResponse: (_) => onOpen?.call(),
      );
      _ready = true;
    } catch (error) {
      _failed = true;
      debugPrint('SagittBrowser: notifications unavailable: $error');
    }
    return _ready;
  }

  /// Taps from now on reach [onOpen]; a tap that started the app does too.
  static Future<void> listen() async {
    if (!await _init()) return;
    try {
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) onOpen?.call();
    } catch (e) {
      debugPrint('SagittBrowser: could not read the launch notification: $e');
    }
  }

  /// Android 13+ asks before an app may notify. False only when refused.
  static Future<bool> askPermission() async {
    if (defaultTargetPlatform != TargetPlatform.android) return true;
    if (!await _init()) return true;
    try {
      return await _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >()
              ?.requestNotificationsPermission() ??
          true;
    } catch (e) {
      debugPrint('SagittBrowser: notification permission unavailable: $e');
      return true;
    }
  }

  static Future<void> show(String title, String body) async {
    if (!await _init()) return;
    await _plugin.show(
      id: 1,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'new_posts',
          'New posts in followed tags',
          visibility: NotificationVisibility.private,
          autoCancel: true,
        ),
        windows: WindowsNotificationDetails(),
      ),
    );
  }
}
