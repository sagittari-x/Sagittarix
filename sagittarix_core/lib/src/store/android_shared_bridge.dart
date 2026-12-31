import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android: keeps the screen from switching off while something plays by
/// itself. Does nothing elsewhere.
Future<void> keepScreenOn(bool on) async {
  if (!AndroidSharedBridge.active) return;
  try {
    await AndroidSharedBridge._channel.invokeMethod<void>('keepScreenOn', on);
  } catch (error) {
    debugPrint('Could not change the screen timeout: $error');
  }
}

/// Android: asks for access to the phone's pictures and videos, which a
/// Library folder needs. True where no permission is needed.
Future<bool> requestMediaAccess() async {
  if (!AndroidSharedBridge.active) return true;
  try {
    return await AndroidSharedBridge._channel.invokeMethod<bool>(
          'requestMediaAccess',
        ) ??
        false;
  } catch (error) {
    debugPrint('Could not ask for media access: $error');
    return false;
  }
}

/// Android: apps can't open each other's database, so each one exports its
/// shared snapshots through a ContentProvider limited to apps signed with
/// the same key (`android/src/main/kotlin/com/sagittarix/core`).
abstract final class AndroidSharedBridge {
  static const _channel = MethodChannel('sagittarix_core/shared');

  static bool get active =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> publish(String owner, String id, String json) => _channel
      .invokeMethod<void>('publish', {'owner': owner, 'id': id, 'json': json});

  static Future<void> unpublish(String owner, String id) =>
      _channel.invokeMethod<void>('unpublish', {'owner': owner, 'id': id});

  static Future<void> publishDocument(String owner, String json) => _channel
      .invokeMethod<void>('publishDocument', {'owner': owner, 'json': json});

  /// Sync documents the other Sagittarix apps on this device offer.
  static Future<List<String>> readOtherDocuments() async {
    final values = await _channel.invokeListMethod<String>(
      'readOtherDocuments',
    );
    return values ?? const [];
  }

  /// JSON snapshots of the other Sagittarix apps on this device.
  static Future<List<String>> readOthers() async {
    final values = await _channel.invokeListMethod<String>('readOthers');
    return values ?? const [];
  }

  /// Keeps the app's process alive in the background with a neutral,
  /// ongoing notification (or lets it go again).
  static Future<void> keepAlive(
    bool on, {
    String title = 'Background connection',
    String text = 'Keeps your devices connected.',
  }) => _channel.invokeMethod<void>('keepAlive', {
    'on': on,
    'title': title,
    'text': text,
  });

  /// Shows the app in the launcher as a plain "Notes" entry (or as itself
  /// again). Needs the two launcher aliases in the app's manifest.
  static Future<void> setNeutralLauncher(bool neutral) =>
      _channel.invokeMethod<void>('setNeutralLauncher', {'neutral': neutral});

  static Future<bool> isNeutralLauncher() async =>
      await _channel.invokeMethod<bool>('isNeutralLauncher') ?? false;
}
