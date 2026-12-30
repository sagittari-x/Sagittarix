import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;

import 'toy_hub.dart';

// Funscript playback: a "<video>.funscript" next to a video drives the
// connected toy in sync with the picture. Stroke speed becomes vibration
// strength (within the power limit).

class Funscript {
  Funscript(this.times, this.positions);

  final List<int> times;
  final List<int> positions;

  static final _cache = <String, Funscript?>{};

  /// Reads a funscript's JSON; null when it has fewer than two actions.
  static Funscript? parse(String text) {
    final json = jsonDecode(text) as Map;
    final actions = [
      for (final a in (json['actions'] as List? ?? const []))
        (
          ((a as Map)['at'] as num).toInt(),
          (a['pos'] as num).toInt().clamp(0, 100),
        ),
    ]..sort((x, y) => x.$1.compareTo(y.$1));
    if (actions.length < 2) return null;
    return Funscript(
      [for (final a in actions) a.$1],
      [for (final a in actions) a.$2],
    );
  }

  /// Loads the script that sits next to [videoPath], if any.
  static Future<Funscript?> forVideo(String videoPath) async {
    if (_cache.containsKey(videoPath)) return _cache[videoPath];
    Funscript? script;
    try {
      final dot = videoPath.lastIndexOf('.');
      final base = dot > 0 ? videoPath.substring(0, dot) : videoPath;
      final file = File('$base.funscript');
      if (await file.exists()) script = parse(await file.readAsString());
    } catch (_) {
      script = null;
    }
    _cache[videoPath] = script;
    return script;
  }

  /// Strength 0–1 at [ms]: how fast the stroke moves at that moment.
  double levelAt(int ms) {
    if (ms < times.first || ms >= times.last) return 0;
    var low = 0, high = times.length - 1;
    while (high - low > 1) {
      final mid = (low + high) ~/ 2;
      if (times[mid] <= ms) {
        low = mid;
      } else {
        high = mid;
      }
    }
    final dt = times[high] - times[low];
    if (dt <= 0) return 0;
    final speed = (positions[high] - positions[low]).abs() * 1000 / dt;
    // ~400 units per second is a fast stroke.
    return (speed / 400).clamp(0.0, 1.0);
  }
}

/// Drives the toy from a funscript while a video plays.
class FunscriptDriver {
  FunscriptDriver({
    required this.script,
    required this.position,
    required this.playing,
    required this.hub,
    required this.cap,
  });

  final Funscript script;

  /// Where the video is now, and whether it is playing.
  final Duration Function() position;
  final bool Function() playing;

  /// The toy backend in use and the power cap (0–1, 0 = toys off).
  final ToyHub Function() hub;
  final double Function() cap;

  Timer? _timer;

  bool get running => _timer != null;

  void start() {
    if (_timer != null) return;
    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      final limit = cap();
      if (limit <= 0 || !playing()) {
        hub().vibrate(0);
        return;
      }
      // Look slightly ahead to hide network latency.
      final ms = position().inMilliseconds + 120;
      final level = (script.levelAt(ms) * limit * 20).round() / 20;
      hub().vibrate(level);
    });
  }

  void stop() {
    if (_timer == null) return;
    _timer?.cancel();
    _timer = null;
    hub().vibrate(0);
  }
}
