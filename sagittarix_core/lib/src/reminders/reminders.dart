import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:window_manager/window_manager.dart';

import '../ui/sagittarix_kit.dart';
import '../ui/sagittarix_theme.dart';

// Reminder machinery shared by the Sagittarix apps.
//
// Android / iOS: the next few days of reminders are planned up front and
// handed to the OS scheduler, so they arrive even when the app is closed.
// Windows: the app keeps running in the tray and shows a small corner popup
// (the main window shrinks into a borderless always-on-top card). While the
// app is open and focused the same card slides in over the app instead.
// What to remind about, and in which words, stays with each app.

enum ReminderKind { phrase, taskEnding, newTask, daily, test }

class Reminder {
  const Reminder(this.kind, this.title, this.body, {this.phraseId});

  final ReminderKind kind;
  final String title;
  final String body;
  final String? phraseId;

  IconData get icon => switch (kind) {
    ReminderKind.phrase => Icons.chat_bubble_rounded,
    ReminderKind.taskEnding => Icons.timer_rounded,
    ReminderKind.newTask => Icons.task_alt_rounded,
    ReminderKind.daily => Icons.local_fire_department_rounded,
    ReminderKind.test => Icons.notifications_active_rounded,
  };
}

/// Hands planned reminders to the Android or iOS scheduler.
class ReminderScheduler {
  ReminderScheduler({
    required this.androidIcon,
    required this.payloadOf,
    required this.onOpen,
  });

  /// Small notification icon, e.g. '@drawable/ic_stat_goodboy'.
  final String androidIcon;

  /// What a tap on [Reminder] opens (passed back to [onOpen]).
  final String Function(Reminder reminder) payloadOf;

  /// Called with the payload of the notification that was tapped, also when
  /// it launched the app.
  final void Function(String payload) onOpen;

  /// Whether this platform schedules reminders through the OS.
  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Reminders currently handed to the OS (for the settings screen).
  final scheduledCount = ValueNotifier<int>(0);

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  Timer? _debounce;
  String? _lastKey;

  Future<bool> init() async {
    if (_ready) return true;
    if (!supported) return false;
    try {
      tzdata.initializeTimeZones();
      await _plugin.initialize(
        settings: InitializationSettings(
          android: AndroidInitializationSettings(androidIcon),
          iOS: const DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (response) {
          final payload = response.payload;
          if (payload != null) onOpen(payload);
        },
      );
      final launch = await _plugin.getNotificationAppLaunchDetails();
      final payload = launch?.notificationResponse?.payload;
      if (launch?.didNotificationLaunchApp == true && payload != null) {
        onOpen(payload);
      }
      _ready = true;
    } catch (_) {
      return false;
    }
    return true;
  }

  /// Asks the OS for permission to show notifications. Returns the result.
  Future<bool> requestPermission() async {
    if (!await init()) return false;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        return await _plugin
                .resolvePlatformSpecificImplementation<
                  AndroidFlutterLocalNotificationsPlugin
                >()
                ?.requestNotificationsPermission() ??
            false;
      }
      return await _plugin
              .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin
              >()
              ?.requestPermissions(alert: true, sound: true, badge: true) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Shows a notification right away (e.g. a test from the settings).
  Future<void> showNow({required String title, required String body}) async {
    if (!await init()) return;
    await _plugin.show(
      id: 0,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'reminders',
          'Reminders',
          visibility: NotificationVisibility.private,
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
    );
  }

  /// Replans shortly after the last call. [key] fingerprints everything that
  /// changes the plan, so nothing is rescheduled when it has not changed
  /// (unless [force]); [plan] lists reminders from a time, sorted, at most
  /// the given number.
  void schedule({
    required String Function(DateTime now) key,
    required List<(DateTime, Reminder)> Function(DateTime from, int limit) plan,
    bool force = false,
  }) {
    if (!supported) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () async {
      final now = DateTime.now();
      final next = key(now);
      if (!force && next == _lastKey) return;
      _lastKey = next;
      await _replace(
        // iOS keeps at most 64 pending notifications.
        plan(now, defaultTargetPlatform == TargetPlatform.iOS ? 60 : 150),
      );
    });
  }

  Future<void> _replace(List<(DateTime, Reminder)> plan) async {
    if (!await init()) return;
    try {
      await _plugin.cancelAll();
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'reminders',
          'Reminders',
          channelDescription: 'Phrases, task and daily reminders',
          visibility: NotificationVisibility.private,
          color: Color(0xFF8B5CF6),
          importance: Importance.high,
          priority: Priority.high,
          styleInformation: BigTextStyleInformation(''),
        ),
        iOS: DarwinNotificationDetails(),
      );
      var id = 1;
      for (final (time, reminder) in plan) {
        await _plugin.zonedSchedule(
          id: id++,
          scheduledDate: tz.TZDateTime.from(time.toUtc(), tz.UTC),
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: reminder.title,
          body: reminder.body,
          payload: payloadOf(reminder),
        );
      }
      scheduledCount.value = plan.length;
    } catch (_) {
      scheduledCount.value = 0;
    }
  }
}

// ---- Windows: corner popup ------------------------------------------------

/// What the corner popup or in-app card shows.
class PopupState {
  const PopupState(
    this.reminder, {
    required this.window,
    this.flash = false,
    this.mini = false,
  });

  final Reminder reminder;

  /// The app's mini panel instead of a reminder card.
  final bool mini;

  /// A click-through phrase flash instead of a reminder card.
  final bool flash;

  /// True when the whole window has become the corner popup.
  final bool window;
}

/// The reminder card: shown over the app, or as the whole corner popup
/// window. It closes itself after [seconds] unless the pointer rests on it.
class ReminderCard extends StatefulWidget {
  const ReminderCard({
    super.key,
    required this.state,
    required this.seconds,
    required this.onOpen,
    required this.onAnother,
    required this.onDismiss,
  });

  final PopupState state;
  final int seconds;
  final void Function(Reminder reminder) onOpen;
  final VoidCallback onAnother;
  final VoidCallback onDismiss;

  @override
  State<ReminderCard> createState() => _ReminderCardState();
}

class _ReminderCardState extends State<ReminderCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _life =
      AnimationController(
          vsync: this,
          duration: Duration(seconds: math.max(4, widget.seconds)),
        )
        ..forward().whenComplete(() {
          if (mounted && !_hover) widget.onDismiss();
        });
  bool _hover = false;

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = sagittarixAccent;
    final pink = accentLight(accent);
    final reminder = widget.state.reminder;
    final windowMode = widget.state.window;
    final card = MouseRegion(
      onEnter: (_) {
        _hover = true;
        _life.stop();
      },
      onExit: (_) {
        _hover = false;
        _life.forward().whenComplete(() {
          if (mounted && !_hover) widget.onDismiss();
        });
      },
      child: Material(
        color: Colors.transparent,
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xF21A1626),
            borderRadius: BorderRadius.circular(windowMode ? 0 : 18),
            border: Border.all(color: accent.withValues(alpha: .55)),
            boxShadow: windowMode ? null : sagittarixGlow(.35, 28),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: accent.withValues(alpha: .18),
                        boxShadow: sagittarixGlow(.4, 14),
                      ),
                      child: Icon(reminder.icon, color: pink, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            reminder.title.toUpperCase(),
                            style: TextStyle(
                              color: pink,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.2,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            reminder.body,
                            maxLines: windowMode ? 3 : 5,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: SagittarixColors.ink,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: widget.onDismiss,
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
              ),
              if (windowMode) const Spacer(),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (reminder.kind == ReminderKind.phrase)
                      TextButton.icon(
                        onPressed: widget.onAnother,
                        icon: const Icon(Icons.shuffle_rounded, size: 16),
                        label: const Text('Another'),
                      ),
                    const SizedBox(width: 6),
                    FilledButton(
                      onPressed: () => widget.onOpen(reminder),
                      child: const Text('Open'),
                    ),
                  ],
                ),
              ),
              AnimatedBuilder(
                animation: _life,
                builder: (context, _) => LinearProgressIndicator(
                  value: 1 - _life.value,
                  minHeight: 3,
                  backgroundColor: Colors.transparent,
                  color: accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (windowMode) return card;
    return sagittarixMotion
        ? TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            builder: (context, t, child) => Opacity(
              opacity: t,
              child: Transform.translate(
                offset: Offset(40 * (1 - t), 0),
                child: child,
              ),
            ),
            child: card,
          )
        : card;
  }
}

const _popupSize = Size(400, 172);

/// Shrinks the hidden main window into a borderless corner popup.
Future<bool> enterPopupWindow({
  required Future<void> Function(bool skip) setSkipTaskbar,
}) async {
  try {
    final display = await screenRetriever.getPrimaryDisplay();
    final origin = display.visiblePosition ?? Offset.zero;
    final area = display.visibleSize ?? display.size;
    await windowManager.setMinimumSize(const Size(200, 100));
    if (await windowManager.isMaximized()) await windowManager.unmaximize();
    await windowManager.setAlwaysOnTop(true);
    await setSkipTaskbar(true);
    await windowManager.setBounds(
      Rect.fromLTWH(
        origin.dx + area.width - _popupSize.width - 16,
        origin.dy + area.height - _popupSize.height - 16,
        _popupSize.width,
        _popupSize.height,
      ),
    );
    await windowManager.show(inactive: true);
    return true;
  } catch (_) {
    return false;
  }
}

/// Turns the popup back into the normal app window, hidden or opened.
Future<void> leavePopupWindow({
  required bool open,
  required Future<void> Function(bool skip) setSkipTaskbar,
}) async {
  try {
    if (!open) await windowManager.hide();
    await windowManager.setAlwaysOnTop(false);
    await setSkipTaskbar(false);
    await windowManager.setMinimumSize(const Size(900, 600));
    if (open) {
      await windowManager.show();
      await windowManager.maximize();
      await windowManager.focus();
    }
  } catch (_) {}
}
