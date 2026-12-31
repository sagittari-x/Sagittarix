import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// System notifications for the Dom about what their sub just did, shown
/// while Sagitt.Dom is not in front (minimised on Windows). On a phone the
/// app stops reading the sub in the background, so nothing arrives there. Nothing is scheduled; each notice shows once.
class DomAlerts {
  DomAlerts._();

  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static bool _failed = false;
  static int _id = 0;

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
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          windows: WindowsInitializationSettings(
            appName: 'Sagitt.Dom',
            appUserModelId: 'Sagittarix.SagittDom',
            guid: '6b1c7f0e-3c55-4d7e-9a2f-5d3b8e1a4c21',
          ),
        ),
      );
      if (defaultTargetPlatform == TargetPlatform.android) {
        await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission();
      }
      _ready = true;
    } catch (error) {
      _failed = true;
      debugPrint('Dom alerts unavailable: $error');
    }
    return _ready;
  }

  /// Shows [text] as a system notification.
  static Future<void> show(String text) async {
    if (!await _init()) return;
    try {
      await _plugin.show(
        id: _id++ % 1000,
        title: 'Sagitt.Dom',
        body: text,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'sub_news',
            'What your sub did',
            visibility: NotificationVisibility.private,
            importance: Importance.high,
            priority: Priority.high,
          ),
          windows: WindowsNotificationDetails(),
        ),
      );
    } catch (error) {
      debugPrint('Dom alert failed: $error');
    }
  }
}
