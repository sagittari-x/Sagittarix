import 'dart:convert';
import 'dart:math' as math;
import 'dart:math';
import 'dart:async';
import 'dart:io' show Directory, File, Platform, Process;

import 'package:audioplayers/audioplayers.dart';
import 'package:cryptography/cryptography.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:home_widget/home_widget.dart';
import 'package:hotkey_manager/hotkey_manager.dart';
import 'package:local_auth/local_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:local_notifier/local_notifier.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path_provider/path_provider.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_windows/webview_windows.dart';
import 'package:window_manager/window_manager.dart';

import 'achievement_catalog.dart';

import 'package:sagittarix_core/sagittarix_core.dart';
import 'package:sagittarix_core/dom_link.dart' as dom;
import 'package:sagittarix_core/lan_sync.dart';
import 'package:sagittarix_core/library.dart';
import 'package:sagittarix_core/trance.dart';
import 'package:sagittarix_core/reminders.dart';
import 'package:sagittarix_core/toys.dart';
import 'package:sagittarix_core/widget_bridge.dart';

import 'profile_card_share.dart';
import 'sissy_academy_import.dart';

part 'lovense.dart';
part 'rewards.dart';

/// True when running as a native Windows desktop app (custom window frame).
bool get _desktopWindow =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

/// Launched at Windows sign-in with `--background`: start hidden in the tray.
bool _startInBackground = false;

/// Whether the normal window has been maximised and shown yet.
bool _windowShownOnce = false;

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  _startInBackground = args.contains('--background');
  try {
    MediaKit.ensureInitialized();
  } catch (_) {
    // Video playback is optional; pictures still work without it.
  }
  var windowReady = false;
  if (_desktopWindow) {
    try {
      await windowManager.ensureInitialized().timeout(
        const Duration(seconds: 3),
      );
      windowReady = true;
    } catch (_) {
      // Fall back to the normal system window.
    }
    if (windowReady) {
      try {
        // Creates the plugin's taskbar object; see _setSkipTaskbar.
        await windowManager.waitUntilReadyToShow().timeout(
          const Duration(seconds: 3),
        );
        _taskbarReady = true;
      } catch (_) {
        // The window works; it just stays on the taskbar.
      }
    }
  }
  // Draw the UI first; window styling must never block the first frame.
  runApp(const GoodBoyApp());
  if (windowReady && _startInBackground) {
    // The runner skips showing the window; only style it for later.
    unawaited(
      Future<void>.delayed(const Duration(milliseconds: 300), () async {
        try {
          await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
          await windowManager.setMinimumSize(const Size(900, 600));
          await windowManager.hide();
        } catch (_) {}
      }),
    );
  } else if (windowReady) {
    // Maximising only sticks once the window is visible with a frame drawn.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => Future<void>.delayed(
        const Duration(milliseconds: 150),
        _styleDesktopWindow,
      ),
    );
  }
}

bool _taskbarReady = false;

/// window_manager dereferences its taskbar object without checking it, and
/// only waitUntilReadyToShow creates it. Calling setSkipTaskbar before that
/// crashes the process, which no Dart catch can stop.
Future<void> _setSkipTaskbar(bool skip) async {
  if (_taskbarReady) await windowManager.setSkipTaskbar(skip);
}

/// Borderless, maximised window with our own controls.
Future<void> _styleDesktopWindow() async {
  try {
    await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
    await windowManager.setMinimumSize(const Size(900, 600));
    await windowManager.maximize();
    await windowManager.focus();
    _windowShownOnce = true;
  } catch (_) {
    // Keep the default frame if styling fails.
  }
}

Future<void> _toggleFullScreen() async {
  if (!_desktopWindow) return;
  await windowManager.setFullScreen(!await windowManager.isFullScreen());
}

// Dark glass skin with one user-selectable neon accent.
const _defaultAccent = Color(0xFF8B5CF6);
const _accentChoices = <String, Color>{
  'Violet': Color(0xFF8B5CF6),
  'Hot pink': Color(0xFFFF4FA3),
  'Cyan': Color(0xFF22D3EE),
  'Lime': Color(0xFFA3E635),
  'Amber': Color(0xFFFBBF24),
};

/// Current neon accent; set by the shell from the saved settings.
Color get _accent => sagittarixAccent;
set _accent(Color value) => sagittarixAccent = value;

// UI building blocks shared through sagittarix_core (sagittarix_kit.dart).
typedef _Surface = GlassSurface;
typedef _Tag = AccentTag;
typedef _PageIntro = PageIntro;
typedef _EmptyState = GlassEmptyState;
typedef _Reveal = Reveal;
typedef _Pulse = Pulse;
typedef _PillTabs<T> = PillTabs<T>;
typedef _GlassDropdown<T> = GlassDropdown<T>;
typedef _StripePainter = StripePainter;
typedef _ResponsiveRow = ResponsiveRow;

Color get _pink => Color.lerp(_accent, const Color(0xFFFFFFFF), .3)!;
const _ink = Color(0xFFEDEBF5); // primary text on dark surfaces
const _onColor = Color(0xFF0B0A12); // text on accent fills
const _muted = Color(0xFFA7A3B8);
const _bg = Color(0xFF0B0A12);
const _card = Color(0xFF16131F);
const _glass = Color(0x0DFFFFFF);
const _glassBorder = Color(0x1AFFFFFF);
const _menuColor = Color(0xFF1C1830);

/// Documents of this app inside the shared Sagittarix database.
const _storageKey = 'state';
const _sagittarixId = 'puppy';
const _sagittarixName = 'sagitt.puppy';
const _sagittarixVersion = 1;

/// Where data lived before Sagittarix (SharedPreferences); copied once.
const _legacyStorageKey = 'good_boy_app_state_v1';
const _legacySyncKey = 'good_boy_sync_v1';

/// Opens this app's part of the Sagittarix database. Falls back to the old
/// SharedPreferences store if the database can't be opened (and in tests).
Future<SagittarixComponent> _openStore() async {
  final prefs = await SharedPreferences.getInstance();
  final testing = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
  if (!testing) {
    try {
      return await openSagittarixComponent(
        _sagittarixId,
        name: _sagittarixName,
        version: _sagittarixVersion,
        legacy: () async => {
          _storageKey: ?prefs.getString(_legacyStorageKey),
          _syncPrefsKey: ?prefs.getString(_legacySyncKey),
        },
      );
    } catch (error) {
      debugPrint('Sagittarix database unavailable, using local prefs: $error');
    }
  }
  return _PrefsComponent(prefs);
}

/// The old SharedPreferences store behind the Sagittarix interface (tests).
@visibleForTesting
SagittarixComponent prefsStore(SharedPreferences prefs) =>
    _PrefsComponent(prefs);

/// The pre-Sagittarix store behind the same interface (fallback only).
class _PrefsComponent implements SagittarixComponent {
  _PrefsComponent(this._prefs);

  final SharedPreferences _prefs;
  static const _map = {
    _storageKey: _legacyStorageKey,
    _syncPrefsKey: _legacySyncKey,
  };

  String _key(String key) => _map[key] ?? key;

  @override
  String get id => _sagittarixId;

  @override
  String get location => 'local preferences (fallback)';

  @override
  String? getString(String key) => _prefs.getString(_key(key));

  @override
  Future<bool> setString(String key, String value) =>
      _prefs.setString(_key(key), value);

  @override
  Future<bool> remove(String key) => _prefs.remove(_key(key));

  @override
  Iterable<String> get keys => _prefs.getKeys();
}

/// Where this app's data is stored (shown in Settings → Local data).
String _storeLocation = '';
const _mono = 'Consolas';
const _radius = BorderRadius.all(Radius.circular(20));

const _hardBorder = BorderSide(color: _glassBorder);

List<BoxShadow> _glow([double alpha = .35, double blur = 24]) =>
    sagittarixGlow(alpha, blur);

BoxDecoration _glassBox({BorderRadius radius = _radius, Color? fill}) =>
    sagittarixGlass(radius: radius, fill: fill);

enum AppSection {
  home('Dashboard', Icons.space_dashboard_rounded),
  tasks('Tasks & Rewards', Icons.task_alt_rounded),
  progress('Progress & Counters', Icons.insights_rounded),
  achievements('Slut Trophies', Icons.emoji_events_rounded),
  academy('Sissy Academy', Icons.school_rounded),
  library('Library', Icons.video_library_rounded),
  lockedUp('Chastity Sessions', Icons.lock_rounded),
  settings('Slut Settings', Icons.tune_rounded);

  const AppSection(this.label, this.icon);
  final String label;
  final IconData icon;
}

enum TaskOutcome {
  completed('Completed'),
  skipped('Skipped'),
  expired('Expired');

  const TaskOutcome(this.label);
  final String label;
}

class TaskItem {
  const TaskItem({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.intensity,
    required this.minimumLevel,
    required this.xp,
    required this.weight,
    required this.cooldownHours,
    required this.dailyLimit,
    required this.enabled,
    this.durationMinutes = 30,
    this.penaltyXp = 0,
    this.reward = '',
    this.scheduleDays = const [],
    this.scheduleTime = '',
    this.proof = 'none',
    this.proofMinutes = 0,
    this.nextTaskId = '',
    this.toyPattern = '',
    this.toyMinutes = 0,
    this.safety = '',
  });

  /// How to do it without getting hurt, kept apart from the order itself so
  /// the description can stay as dirty as the title.
  final String safety;

  /// Weekdays (1 = Monday) on which the task is assigned at [scheduleTime].
  /// Scheduled tasks are left out of the random draw.
  final List<int> scheduleDays;

  /// 'HH:mm', empty when the task is not scheduled.
  final String scheduleTime;

  /// 'none', 'photo' (attach a picture) or 'timer' (wait [proofMinutes]).
  final String proof;
  final int proofMinutes;

  /// Task assigned right after this one is completed (a chain).
  final String nextTaskId;

  /// Toy pattern offered while the task runs ('' = none).
  final String toyPattern;
  final int toyMinutes;

  bool get scheduled => scheduleDays.isNotEmpty && scheduleTime.isNotEmpty;

  final String id;
  final String title;
  final String description;
  final String category;
  final int intensity;
  final int minimumLevel;
  final int xp;
  final double weight;
  final int cooldownHours;
  final int dailyLimit;
  final bool enabled;
  final int durationMinutes;
  final int penaltyXp;
  final String reward;

  factory TaskItem.fromJson(Map<String, dynamic> json) => TaskItem(
    id: json['id'] as String,
    title: json['title'] as String,
    description: json['description'] as String? ?? '',
    safety: json['safety'] as String? ?? '',
    category: json['category'] as String? ?? 'General',
    intensity: (json['intensity'] as num?)?.toInt() ?? 1,
    minimumLevel: (json['min_level'] as num?)?.toInt() ?? 1,
    xp: (json['xp'] as num?)?.toInt() ?? 50,
    weight: (json['weight'] as num?)?.toDouble() ?? 1,
    cooldownHours: (json['cooldown_hours'] as num?)?.toInt() ?? 0,
    dailyLimit: (json['max_per_day'] as num?)?.toInt() ?? 0,
    enabled: json['enabled'] as bool? ?? true,
    durationMinutes: (json['duration_minutes'] as num?)?.toInt() ?? 30,
    penaltyXp: (json['penalty_xp'] as num?)?.toInt() ?? 0,
    reward: json['reward'] as String? ?? '',
    scheduleDays: [
      for (final day in (json['schedule_days'] as List? ?? const []))
        (day as num).toInt(),
    ],
    scheduleTime: json['schedule_time'] as String? ?? '',
    proof: json['proof'] as String? ?? 'none',
    proofMinutes: (json['proof_minutes'] as num?)?.toInt() ?? 0,
    nextTaskId: json['next_task_id'] as String? ?? '',
    toyPattern: json['toy_pattern'] as String? ?? '',
    toyMinutes: (json['toy_minutes'] as num?)?.toInt() ?? 0,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    if (safety.isNotEmpty) 'safety': safety,
    'category': category,
    'intensity': intensity,
    'min_level': minimumLevel,
    'xp': xp,
    'weight': weight,
    'cooldown_hours': cooldownHours,
    'max_per_day': dailyLimit,
    'enabled': enabled,
    'duration_minutes': durationMinutes,
    'penalty_xp': penaltyXp,
    'reward': reward,
    if (scheduleDays.isNotEmpty) 'schedule_days': scheduleDays,
    if (scheduleTime.isNotEmpty) 'schedule_time': scheduleTime,
    if (proof != 'none') 'proof': proof,
    if (proofMinutes > 0) 'proof_minutes': proofMinutes,
    if (nextTaskId.isNotEmpty) 'next_task_id': nextTaskId,
    if (toyPattern.isNotEmpty) 'toy_pattern': toyPattern,
    if (toyMinutes > 0) 'toy_minutes': toyMinutes,
  };

  TaskItem copyWith({bool? enabled, String? id, String? title}) => TaskItem(
    id: id ?? this.id,
    title: title ?? this.title,
    description: description,
    safety: safety,
    category: category,
    intensity: intensity,
    minimumLevel: minimumLevel,
    xp: xp,
    weight: weight,
    cooldownHours: cooldownHours,
    dailyLimit: dailyLimit,
    enabled: enabled ?? this.enabled,
    durationMinutes: durationMinutes,
    penaltyXp: penaltyXp,
    reward: reward,
    scheduleDays: scheduleDays,
    scheduleTime: scheduleTime,
    proof: proof,
    proofMinutes: proofMinutes,
    nextTaskId: nextTaskId,
    toyPattern: toyPattern,
    toyMinutes: toyMinutes,
  );
}

/// How to do a task without getting hurt, small and apart from the order.
class _SafetyNote extends StatelessWidget {
  const _SafetyNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.health_and_safety_outlined, size: 14, color: _muted),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(color: _muted, fontSize: 11.5),
          ),
        ),
      ],
    ),
  );
}

class TaskRecord {
  const TaskRecord({
    required this.taskId,
    required this.title,
    this.category = 'General',
    required this.outcome,
    required this.recordedAt,
    required this.xpAwarded,
    this.reward = '',
    this.penaltyXp = 0,
    this.proofPath = '',
  });

  /// Picture attached as proof (a path on the device that took it).
  final String proofPath;

  final String taskId;
  final String title;
  final String category;
  final TaskOutcome outcome;
  final DateTime recordedAt;
  final int xpAwarded;
  final String reward;
  final int penaltyXp;

  factory TaskRecord.fromJson(Map<String, dynamic> json) => TaskRecord(
    taskId: json['task_id'] as String,
    title: json['title'] as String,
    category: json['category'] as String? ?? 'General',
    outcome: TaskOutcome.values.byName(json['outcome'] as String),
    recordedAt: DateTime.parse(json['recorded_at'] as String),
    xpAwarded: (json['xp_awarded'] as num).toInt(),
    reward: json['reward'] as String? ?? '',
    penaltyXp: (json['penalty_xp'] as num?)?.toInt() ?? 0,
    proofPath: json['proof_path'] as String? ?? '',
  );

  Map<String, Object?> toJson() => {
    'task_id': taskId,
    'title': title,
    'category': category,
    'outcome': outcome.name,
    'recorded_at': recordedAt.toIso8601String(),
    'xp_awarded': xpAwarded,
    'reward': reward,
    'penalty_xp': penaltyXp,
    if (proofPath.isNotEmpty) 'proof_path': proofPath,
  };
}

class UserPhrase {
  const UserPhrase({
    required this.id,
    required this.text,
    required this.enabled,
    required this.minimumLevel,
    this.category = 'General',
    this.intensity = 1,
    this.weight = 1,
    this.windowStartMinute,
    this.windowEndMinute,
    this.showInBanner = true,
    this.showInNotification = true,
  });

  final String id;
  final String text;
  final bool enabled;
  final int minimumLevel;
  final String category;
  final int intensity;
  final double weight;

  /// Optional daily time window (minutes after midnight); null = any time.
  final int? windowStartMinute;
  final int? windowEndMinute;
  final bool showInBanner;
  final bool showInNotification;

  bool activeAt(DateTime time) {
    final start = windowStartMinute, end = windowEndMinute;
    if (start == null || end == null) return true;
    final minute = time.hour * 60 + time.minute;
    return start <= end
        ? minute >= start && minute < end
        : minute >= start || minute < end;
  }

  factory UserPhrase.fromJson(Map<String, dynamic> json) => UserPhrase(
    id: json['id'] as String,
    text: json['text'] as String,
    enabled: json['enabled'] as bool? ?? true,
    minimumLevel:
        ((json['minimum_level'] ?? json['min_level']) as num?)?.toInt() ?? 1,
    category: json['category'] as String? ?? 'General',
    intensity: ((json['intensity'] as num?)?.toInt() ?? 1).clamp(1, 5),
    weight: (json['weight'] as num?)?.toDouble() ?? 1,
    windowStartMinute: (json['window_start_minute'] as num?)?.toInt(),
    windowEndMinute: (json['window_end_minute'] as num?)?.toInt(),
    showInBanner: json['show_in_app_banner'] as bool? ?? true,
    showInNotification: json['show_in_notification'] as bool? ?? true,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'text': text,
    'enabled': enabled,
    'minimum_level': minimumLevel,
    'category': category,
    'intensity': intensity,
    'weight': weight,
    'window_start_minute': windowStartMinute,
    'window_end_minute': windowEndMinute,
    'show_in_app_banner': showInBanner,
    'show_in_notification': showInNotification,
  };

  UserPhrase copyWith({
    String? text,
    bool? enabled,
    int? minimumLevel,
    String? category,
    int? intensity,
    double? weight,
    bool? showInBanner,
    bool? showInNotification,
  }) => UserPhrase(
    id: id,
    text: text ?? this.text,
    enabled: enabled ?? this.enabled,
    minimumLevel: minimumLevel ?? this.minimumLevel,
    category: category ?? this.category,
    intensity: intensity ?? this.intensity,
    weight: weight ?? this.weight,
    windowStartMinute: windowStartMinute,
    windowEndMinute: windowEndMinute,
    showInBanner: showInBanner ?? this.showInBanner,
    showInNotification: showInNotification ?? this.showInNotification,
  );
}

class CompletionSound {
  const CompletionSound({
    required this.id,
    required this.name,
    required this.path,
    this.enabled = true,
  });

  final String id;
  final String name;

  /// Absolute path on this device (sounds are device-local).
  final String path;
  final bool enabled;

  factory CompletionSound.fromJson(Map<String, dynamic> json) =>
      CompletionSound(
        id: json['id'] as String,
        name: json['name'] as String? ?? 'Sound',
        path: json['path'] as String,
        enabled: json['enabled'] as bool? ?? true,
      );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'path': path,
    'enabled': enabled,
  };

  CompletionSound copyWith({bool? enabled}) => CompletionSound(
    id: id,
    name: name,
    path: path,
    enabled: enabled ?? this.enabled,
  );
}

class ManualSession {
  const ManualSession({
    required this.startedAt,
    this.endedAt,
    this.mode = 'Cage',
    this.plug = false,
    this.plugSize = '',
    this.outfit = const [],
    this.awayMinutes = 0,
    this.xpAwarded = 0,
    this.lock,
  });

  /// Keyholder lock, when the session was started with one.
  final KeyholderLock? lock;

  final DateTime startedAt;
  final DateTime? endedAt;
  final String mode;
  final bool plug;
  final String plugSize;
  final List<String> outfit;
  final int awayMinutes;
  final int xpAwarded;

  factory ManualSession.fromJson(Map<String, dynamic> json) => ManualSession(
    startedAt: DateTime.parse(json['started_at'] as String),
    endedAt: json['ended_at'] == null
        ? null
        : DateTime.parse(json['ended_at'] as String),
    mode: json['mode'] as String? ?? 'Cage',
    plug: json['plug'] as bool? ?? false,
    plugSize: json['plug_size'] as String? ?? '',
    outfit:
        (json['outfit'] as List<dynamic>?)
            ?.map((item) => item as String)
            .toList() ??
        const [],
    awayMinutes: (json['away_minutes'] as num?)?.toInt() ?? 0,
    xpAwarded: (json['xp_awarded'] as num?)?.toInt() ?? 0,
    lock: json['lock'] == null
        ? null
        : KeyholderLock.fromJson(
            Map<String, dynamic>.from(json['lock'] as Map),
          ),
  );

  Map<String, Object?> toJson() => {
    'started_at': startedAt.toIso8601String(),
    'ended_at': endedAt?.toIso8601String(),
    'mode': mode,
    'plug': plug,
    'plug_size': plugSize,
    'outfit': outfit,
    'away_minutes': awayMinutes,
    'xp_awarded': xpAwarded,
    if (lock != null) 'lock': lock!.toJson(),
  };

  ManualSession withLock(KeyholderLock? value) => ManualSession(
    startedAt: startedAt,
    endedAt: endedAt,
    mode: mode,
    plug: plug,
    plugSize: plugSize,
    outfit: outfit,
    awayMinutes: awayMinutes,
    xpAwarded: xpAwarded,
    lock: value,
  );

  ManualSession finish(DateTime end, int away, int xp) => ManualSession(
    startedAt: startedAt,
    endedAt: end,
    mode: mode,
    plug: plug,
    plugSize: plugSize,
    outfit: outfit,
    awayMinutes: away,
    xpAwarded: xp,
    lock: lock,
  );
}

class OutfitPreset {
  const OutfitPreset({required this.name, required this.items});

  final String name;
  final List<String> items;

  factory OutfitPreset.fromJson(Map<String, dynamic> json) => OutfitPreset(
    name: json['name'] as String,
    items: (json['items'] as List<dynamic>).map((e) => e as String).toList(),
  );

  Map<String, Object?> toJson() => {'name': name, 'items': items};
}

class TimeTrackerAward {
  const TimeTrackerAward({
    required this.awardedAt,
    required this.xpAwarded,
    required this.completedIntervals,
  });

  final DateTime awardedAt;
  final int xpAwarded;
  final int completedIntervals;

  factory TimeTrackerAward.fromJson(Map<String, dynamic> json) =>
      TimeTrackerAward(
        awardedAt: DateTime.parse(json['awarded_at'] as String),
        xpAwarded: (json['xp_awarded'] as num).toInt(),
        completedIntervals: (json['completed_intervals'] as num).toInt(),
      );

  Map<String, Object?> toJson() => {
    'awarded_at': awardedAt.toIso8601String(),
    'xp_awarded': xpAwarded,
    'completed_intervals': completedIntervals,
  };
}

class AcademyModule {
  const AcademyModule({
    required this.id,
    required this.title,
    required this.description,
    this.xp = 0,
    this.done = false,
  });

  final String id;
  final String title;
  final String description;

  /// XP granted when the module is marked done.
  final int xp;
  final bool done;

  factory AcademyModule.fromJson(Map<String, dynamic> json) => AcademyModule(
    id: json['id'] as String,
    title: json['title'] as String,
    description: json['description'] as String? ?? '',
    xp: (json['xp'] as num?)?.toInt() ?? 0,
    done: json['done'] as bool? ?? false,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    if (xp > 0) 'xp': xp,
    if (done) 'done': done,
  };

  AcademyModule copyWith({String? title, String? description, bool? done}) =>
      AcademyModule(
        id: id,
        title: title ?? this.title,
        description: description ?? this.description,
        xp: xp,
        done: done ?? this.done,
      );
}

class AcademyCourse {
  const AcademyCourse({
    required this.id,
    required this.title,
    required this.description,
    this.modules = const [],
    this.image = '',
  });

  final String id;
  final String title;
  final String description;
  final List<AcademyModule> modules;

  /// Cover picture copied into app storage on import ('' = none).
  final String image;

  factory AcademyCourse.fromJson(Map<String, dynamic> json) => AcademyCourse(
    id: json['id'] as String,
    title: json['title'] as String,
    description: json['description'] as String? ?? '',
    modules: _decodeList(json['modules'], AcademyModule.fromJson),
    image: json['image'] as String? ?? '',
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'modules': modules.map((module) => module.toJson()).toList(),
    if (image.isNotEmpty) 'image': image,
  };

  AcademyCourse copyWith({
    String? title,
    String? description,
    List<AcademyModule>? modules,
  }) => AcademyCourse(
    id: id,
    title: title ?? this.title,
    description: description ?? this.description,
    modules: modules ?? this.modules,
    image: image,
  );
}

class LocalAppData {
  const LocalAppData({
    this.tasks = const [],
    this.history = const [],
    this.phrases = const [],
    this.sessions = const [],
    this.timeAwards = const [],
    this.academyCourses = const [],
    this.unlockedAchievementIds = const [],
    this.assignedTaskId = '',
    this.taskStartedAt,
    this.nextTaskAt,
    this.autoNextTask = true,
    this.timeTrackerStartedAt,
    this.timeTrackerLastClaimAt,
    this.xp = 0,
    this.leakedCount = 0,
    this.cockMindCount = 0,
    this.playProfile = _hardProfile,
    this.goalBeforeExtreme = 0,
    this.maximumIntensity = 5,
    this.dailyGoal = 1,
    this.weeklyGoal = 5,
    this.serviceDayStartHour = 4,
    this.weekStartDay = DateTime.monday,
    this.streakBonusEnabled = false,
    this.timeTrackerIntervalMinutes = 30,
    this.timeTrackerXpPerInterval = 10,
    this.timeTrackerDailyXpCap = 100,
    this.counterServiceDay = '',
    this.globalPause = false,
    this.pausedAt,
    this.neutralMode = false,
    this.profileName = '',
    this.profileTitle = '',
    this.profileAbout = '',
    this.profilePhotoBase64,
    this.profileCardAchievementIds = const [],
    this.shareProfileCard = false,
    this.showVelvetCard = false,
    this.sissyAcademy,
    this.sissyAcademyXpClassIds = const [],
    this.accentColor = 0xFF8B5CF6,
    this.artSet = 'places',
    this.animations = true,
    this.autoTrophies = true,
    this.currentPhraseId = '',
    this.phraseNotifications = false,
    this.phraseActiveStartHour = 9,
    this.phraseActiveEndHour = 22,
    this.phraseQuietStartHour = 23,
    this.phraseQuietEndHour = 8,
    this.phraseMaxPerHour = 2,
    this.phraseMinIntervalMinutes = 30,
    this.phraseNotifiedAt = const [],
    this.closeToTray = true,
    this.launchAtSignIn = false,
    this.soundsEnabled = true,
    this.completionSounds = const [],
    this.outfitPresets = const [],
    this.trainingRuns = const [],
    this.libraryFolders = const [],
    this.libraryFavorites = const [],
    this.libraryMuted = true,
    this.libraryKind = 'all',
    this.libraryMinVideos = 0,
    this.libraryAutoSeconds = 0,
    this.devicesEnabled = false,
    this.deviceUrl = 'ws://127.0.0.1:12345',
    this.deviceMaxPower = 50,
    this.funscriptSync = true,
    this.coins = 0,
    this.shopItems = const [],
    this.rewardItems = const [],
    this.rewardDraws = const [],
    this.rewardChance = 0,
    this.punishSkipped = false,
    this.punishExpired = false,
    this.rewardMaxIntensity = 5,
    this.punishMaxIntensity = 3,
    this.goalRewardDaily = true,
    this.goalRewardWeekly = true,
    this.punishMissedDay = false,
    this.goalCheckedDay = '',
    this.purchases = const [],
    this.claimedChallenges = const [],
    this.streakFreezes = 0,
    this.frozenDays = const [],
    this.overlayPhrases = false,
    this.overlayIntervalMinutes = 15,
    this.ttsPhrases = false,
    this.autoBackups = true,
    this.lockPinHash = '',
    this.lockPinSalt = '',
    this.lockAfterMinutes = 5,
    this.lockBiometric = false,
    this.panicKey = true,
    this.onboarded = true,
    this.deviceBackend = 'intiface',
    this.lovenseAddress = '127.0.0.1',
    this.deviceRewardBuzz = false,
    this.lovenseAutoConnect = false,
    this.trainerToyLinks = const {},
    this.trainerToyPower = 100,
    this.lovenseToyPrefs = const {},
    this.customToyPatterns = const [],
    this.taskReminders = true,
    this.dailyReminder = false,
    this.dailyReminderHour = 20,
    this.reminderStyle = 'popup',
    this.popupSeconds = 12,
    this.startHidden = true,
  });

  final bool devicesEnabled;
  final String deviceUrl;
  final int deviceMaxPower;
  final bool funscriptSync;
  final int coins;
  final List<ShopItem> shopItems;

  /// Rewards & punishments: their own pool, separate from tasks.
  final List<RewardItem> rewardItems;
  final List<RewardDraw> rewardDraws;

  /// % chance of drawing a reward after a completed task (0 = off).
  final int rewardChance;
  final bool punishSkipped;
  final bool punishExpired;
  final int rewardMaxIntensity;
  final int punishMaxIntensity;

  /// Goals ↔ rewards: a reward when the daily / weekly goal is reached,
  /// a punishment when yesterday's daily goal was missed.
  final bool goalRewardDaily;
  final bool goalRewardWeekly;
  final bool punishMissedDay;

  /// Last service day (yyyy-mm-dd) already checked for a missed goal.
  final String goalCheckedDay;
  final List<Purchase> purchases;
  final List<String> claimedChallenges;
  final int streakFreezes;
  final List<String> frozenDays;
  final bool overlayPhrases;
  final int overlayIntervalMinutes;
  final bool ttsPhrases;
  final bool autoBackups;

  /// SHA-256 of salt + PIN; empty when no PIN is set.
  final String lockPinHash;
  final String lockPinSalt;
  final int lockAfterMinutes;
  final bool lockBiometric;
  final bool panicKey;

  /// False only on a fresh install until the welcome wizard is done.
  final bool onboarded;

  /// 'intiface' (Intiface Central) or 'lovense' (Lovense Remote Game Mode).
  final String deviceBackend;
  final String lovenseAddress;
  final bool deviceRewardBuzz;
  final bool lovenseAutoConnect;
  final Map<String, String> trainerToyLinks;
  final int trainerToyPower;
  final Map<String, LovenseToyPrefs> lovenseToyPrefs;
  final List<CustomToyPattern> customToyPatterns;
  final bool taskReminders;
  final bool dailyReminder;
  final int dailyReminderHour;

  /// Windows delivery: 'popup', 'toast' or 'both'.
  final String reminderStyle;
  final int popupSeconds;

  /// Start hidden in the tray when launched at Windows sign-in.
  final bool startHidden;

  /// Device-local media folders and favourites (absolute paths).
  final List<String> libraryFolders;
  final List<String> libraryFavorites;
  final bool libraryMuted;
  final String libraryKind;

  /// Mixed Library lists: at least this many videos in every 10 files (0 = natural).
  final int libraryMinVideos;

  /// Feed auto-advance: pictures change after this many seconds and videos
  /// move on when they end. 0 = off (manual scrolling, videos loop).
  final int libraryAutoSeconds;

  final List<TrainingRun> trainingRuns;

  final List<OutfitPreset> outfitPresets;

  final bool soundsEnabled;
  final List<CompletionSound> completionSounds;

  final bool closeToTray;
  final bool launchAtSignIn;

  final bool animations;
  final bool autoTrophies;
  final String currentPhraseId;
  final bool phraseNotifications;
  final int phraseActiveStartHour;
  final int phraseActiveEndHour;
  final int phraseQuietStartHour;
  final int phraseQuietEndHour;
  final int phraseMaxPerHour;
  final int phraseMinIntervalMinutes;
  final List<DateTime> phraseNotifiedAt;

  final int accentColor;
  final String artSet;
  final SissyAcademyProfile? sissyAcademy;
  final List<String> sissyAcademyXpClassIds;
  final List<TaskItem> tasks;
  final List<TaskRecord> history;
  final List<UserPhrase> phrases;
  final List<ManualSession> sessions;
  final List<TimeTrackerAward> timeAwards;
  final List<AcademyCourse> academyCourses;
  final List<String> unlockedAchievementIds;
  final String assignedTaskId;
  final DateTime? taskStartedAt;
  final DateTime? nextTaskAt;
  final bool autoNextTask;
  final DateTime? timeTrackerStartedAt;
  final DateTime? timeTrackerLastClaimAt;
  final int xp;
  final int leakedCount;
  final int cockMindCount;
  final String playProfile;

  /// The daily goal to return to when Extreme goes off (0 = none kept).
  final int goalBeforeExtreme;
  final int maximumIntensity;
  final int dailyGoal;
  final int weeklyGoal;
  final int serviceDayStartHour;
  final int weekStartDay;
  final bool streakBonusEnabled;
  final int timeTrackerIntervalMinutes;
  final int timeTrackerXpPerInterval;
  final int timeTrackerDailyXpCap;
  final String counterServiceDay;
  final bool globalPause;

  /// Since when the running task's clock stands still.
  final DateTime? pausedAt;
  final bool neutralMode;
  final String profileName;
  final String profileTitle;
  final String profileAbout;
  final String? profilePhotoBase64;

  /// Achievements pinned to the profile card (see [maxPinnedAchievements]).
  final List<String> profileCardAchievementIds;

  /// Offer the profile card to Sagitt.Velvet.
  final bool shareProfileCard;

  /// Show the card Sagitt.Velvet offers on this profile.
  final bool showVelvetCard;

  int get level => xp ~/ 500 + 1;
  int get xpInLevel => xp % 500;
  int get completedTasks =>
      history.where((item) => item.outcome == TaskOutcome.completed).length;
  int get skippedTasks =>
      history.where((item) => item.outcome == TaskOutcome.skipped).length;
  ManualSession? get activeSession =>
      sessions.where((session) => session.endedAt == null).firstOrNull;

  factory LocalAppData.fromJson(Map<String, dynamic> json) => LocalAppData(
    tasks: _decodeList(json['tasks'], TaskItem.fromJson),
    history: _decodeList(json['history'], TaskRecord.fromJson),
    phrases: _decodeList(json['phrases'], UserPhrase.fromJson),
    sessions: _decodeList(json['sessions'], ManualSession.fromJson),
    timeAwards: _decodeList(json['time_awards'], TimeTrackerAward.fromJson),
    academyCourses: _decodeList(
      json['academy_courses'],
      AcademyCourse.fromJson,
    ),
    unlockedAchievementIds:
        (json['unlocked_achievement_ids'] as List<dynamic>?)
            ?.map((item) => item as String)
            .toList() ??
        const [],
    assignedTaskId: json['assigned_task_id'] as String? ?? '',
    taskStartedAt: json['task_started_at'] == null
        ? null
        : DateTime.parse(json['task_started_at'] as String),
    nextTaskAt: json['next_task_at'] == null
        ? null
        : DateTime.parse(json['next_task_at'] as String),
    autoNextTask: json['auto_next_task'] as bool? ?? true,
    timeTrackerStartedAt: json['time_tracker_started_at'] == null
        ? null
        : DateTime.parse(json['time_tracker_started_at'] as String),
    timeTrackerLastClaimAt: json['time_tracker_last_claim_at'] == null
        ? null
        : DateTime.parse(json['time_tracker_last_claim_at'] as String),
    xp: (json['xp'] as num?)?.toInt() ?? 0,
    leakedCount: (json['leaked_count'] as num?)?.toInt() ?? 0,
    cockMindCount: (json['cock_mind_count'] as num?)?.toInt() ?? 0,
    goalBeforeExtreme: (json['goal_before_extreme'] as num?)?.toInt() ?? 0,
    playProfile: json['play_profile'] == _extremeProfile
        ? _extremeProfile
        : _hardProfile,
    // Data saved before the profiles existed moves to Hard once.
    maximumIntensity: json.containsKey('play_profile')
        ? (json['maximum_intensity'] as num?)?.toInt() ?? 5
        : 5,
    dailyGoal: (json['daily_goal'] as num?)?.toInt() ?? 1,
    weeklyGoal: (json['weekly_goal'] as num?)?.toInt() ?? 5,
    serviceDayStartHour: (json['service_day_start_hour'] as num?)?.toInt() ?? 4,
    weekStartDay: (json['week_start_day'] as num?)?.toInt() ?? DateTime.monday,
    streakBonusEnabled: json['streak_bonus_enabled'] as bool? ?? false,
    timeTrackerIntervalMinutes:
        (json['time_tracker_interval_minutes'] as num?)?.toInt() ?? 30,
    timeTrackerXpPerInterval:
        (json['time_tracker_xp_per_interval'] as num?)?.toInt() ?? 10,
    timeTrackerDailyXpCap:
        (json['time_tracker_daily_xp_cap'] as num?)?.toInt() ?? 100,
    counterServiceDay: json['counter_service_day'] as String? ?? '',
    globalPause: json['global_pause'] as bool? ?? false,
    pausedAt: DateTime.tryParse(json['paused_at'] as String? ?? ''),
    neutralMode: json['neutral_mode'] as bool? ?? false,
    profileName: json['profile_name'] as String? ?? '',
    profileTitle: json['profile_title'] as String? ?? '',
    profileAbout: json['profile_about'] as String? ?? '',
    profilePhotoBase64: json['profile_photo_base64'] as String?,
    profileCardAchievementIds: [
      for (final id
          in json['profile_card_achievement_ids'] as List? ?? const [])
        '$id',
    ],
    shareProfileCard: json['share_profile_card'] as bool? ?? false,
    showVelvetCard: json['show_velvet_card'] as bool? ?? false,
    sissyAcademy: json['sissy_academy'] is Map
        ? SissyAcademyProfile.fromJson(
            Map<String, dynamic>.from(json['sissy_academy'] as Map),
          )
        : null,
    accentColor: (json['accent_color'] as num?)?.toInt() ?? 0xFF8B5CF6,
    artSet: json['art_set'] as String? ?? 'places',
    animations: json['animations'] as bool? ?? true,
    autoTrophies: json['auto_trophies'] as bool? ?? true,
    currentPhraseId: json['current_phrase_id'] as String? ?? '',
    phraseNotifications: json['phrase_notifications'] as bool? ?? false,
    phraseActiveStartHour:
        (json['phrase_active_start_hour'] as num?)?.toInt() ?? 9,
    phraseActiveEndHour:
        (json['phrase_active_end_hour'] as num?)?.toInt() ?? 22,
    phraseQuietStartHour:
        (json['phrase_quiet_start_hour'] as num?)?.toInt() ?? 23,
    phraseQuietEndHour: (json['phrase_quiet_end_hour'] as num?)?.toInt() ?? 8,
    phraseMaxPerHour: (json['phrase_max_per_hour'] as num?)?.toInt() ?? 2,
    phraseMinIntervalMinutes:
        (json['phrase_min_interval_minutes'] as num?)?.toInt() ?? 30,
    closeToTray: json['close_to_tray'] as bool? ?? true,
    soundsEnabled: json['sounds_enabled'] as bool? ?? true,
    outfitPresets: _decodeList(json['outfit_presets'], OutfitPreset.fromJson),
    trainingRuns: _decodeList(json['training_runs'], TrainingRun.fromJson),
    libraryFolders:
        (json['library_folders'] as List<dynamic>?)
            ?.map((item) => item as String)
            .toList() ??
        const [],
    libraryFavorites:
        (json['library_favorites'] as List<dynamic>?)
            ?.map((item) => item as String)
            .toList() ??
        const [],
    libraryMuted: json['library_muted'] as bool? ?? true,
    libraryKind: json['library_kind'] as String? ?? 'all',
    libraryMinVideos: ((json['library_min_videos'] as num?)?.toInt() ?? 0)
        .clamp(0, 9),
    libraryAutoSeconds: ((json['library_auto_seconds'] as num?)?.toInt() ?? 0)
        .clamp(0, 3600),
    devicesEnabled: json['devices_enabled'] as bool? ?? false,
    deviceUrl: json['device_url'] as String? ?? 'ws://127.0.0.1:12345',
    deviceMaxPower: (json['device_max_power'] as num?)?.toInt() ?? 50,
    funscriptSync: json['funscript_sync'] as bool? ?? true,
    coins: (json['coins'] as num?)?.toInt() ?? 0,
    shopItems: _decodeList(json['shop_items'], ShopItem.fromJson),
    rewardItems: _decodeList(json['reward_items'], RewardItem.fromJson),
    rewardDraws: _decodeList(json['reward_draws'], RewardDraw.fromJson),
    rewardChance: ((json['reward_chance'] as num?)?.toInt() ?? 0).clamp(0, 100),
    punishSkipped: json['punish_skipped'] as bool? ?? false,
    punishExpired: json['punish_expired'] as bool? ?? false,
    rewardMaxIntensity: ((json['reward_max_intensity'] as num?)?.toInt() ?? 5)
        .clamp(1, 5),
    punishMaxIntensity: ((json['punish_max_intensity'] as num?)?.toInt() ?? 3)
        .clamp(1, 5),
    goalRewardDaily: json['goal_reward_daily'] as bool? ?? true,
    goalRewardWeekly: json['goal_reward_weekly'] as bool? ?? true,
    punishMissedDay: json['punish_missed_day'] as bool? ?? false,
    goalCheckedDay: json['goal_checked_day'] as String? ?? '',
    purchases: _decodeList(json['purchases'], Purchase.fromJson),
    claimedChallenges: [
      for (final item in (json['claimed_challenges'] as List? ?? const []))
        '$item',
    ],
    streakFreezes: (json['streak_freezes'] as num?)?.toInt() ?? 0,
    frozenDays: [
      for (final item in (json['frozen_days'] as List? ?? const [])) '$item',
    ],
    overlayPhrases: json['overlay_phrases'] as bool? ?? false,
    overlayIntervalMinutes:
        (json['overlay_interval_minutes'] as num?)?.toInt() ?? 15,
    ttsPhrases: json['tts_phrases'] as bool? ?? false,
    autoBackups: json['auto_backups'] as bool? ?? true,
    lockPinHash: json['lock_pin_hash'] as String? ?? '',
    lockPinSalt: json['lock_pin_salt'] as String? ?? '',
    lockAfterMinutes: (json['lock_after_minutes'] as num?)?.toInt() ?? 5,
    lockBiometric: json['lock_biometric'] as bool? ?? false,
    panicKey: json['panic_key'] as bool? ?? true,
    onboarded: json['onboarded'] as bool? ?? json.containsKey('tasks'),
    deviceBackend: json['device_backend'] as String? ?? 'intiface',
    lovenseAddress: json['lovense_address'] as String? ?? '127.0.0.1',
    deviceRewardBuzz: json['device_reward_buzz'] as bool? ?? false,
    lovenseAutoConnect: json['lovense_auto_connect'] as bool? ?? false,
    trainerToyLinks: {
      if (json['trainer_toy_links'] is Map)
        for (final entry in (json['trainer_toy_links'] as Map).entries)
          '${entry.key}': '${entry.value}',
    },
    trainerToyPower: ((json['trainer_toy_power'] as num?)?.toInt() ?? 100)
        .clamp(10, 100),
    lovenseToyPrefs: decodeLovenseToyPrefs(json['lovense_toy_prefs']),
    customToyPatterns: [
      for (final item in json['custom_toy_patterns'] as List? ?? const [])
        CustomToyPattern.fromJson(Map<String, dynamic>.from(item as Map)),
    ],
    taskReminders: json['task_reminders'] as bool? ?? true,
    dailyReminder: json['daily_reminder'] as bool? ?? false,
    dailyReminderHour: (json['daily_reminder_hour'] as num?)?.toInt() ?? 20,
    reminderStyle: json['reminder_style'] as String? ?? 'popup',
    popupSeconds: (json['popup_seconds'] as num?)?.toInt() ?? 12,
    startHidden: json['start_hidden'] as bool? ?? true,
    completionSounds: _decodeList(
      json['completion_sounds'],
      CompletionSound.fromJson,
    ),
    launchAtSignIn: json['launch_at_sign_in'] as bool? ?? false,
    phraseNotifiedAt:
        (json['phrase_notified_at'] as List<dynamic>?)
            ?.map((item) => DateTime.parse(item as String))
            .toList() ??
        const [],
    sissyAcademyXpClassIds:
        (json['sissy_academy_xp_class_ids'] as List<dynamic>?)
            ?.map((item) => item as String)
            .toList() ??
        const [],
  );

  Map<String, Object?> toJson() => {
    'tasks': tasks.map((item) => item.toJson()).toList(),
    'history': history.map((item) => item.toJson()).toList(),
    'phrases': phrases.map((item) => item.toJson()).toList(),
    'sessions': sessions.map((item) => item.toJson()).toList(),
    'time_awards': timeAwards.map((item) => item.toJson()).toList(),
    'academy_courses': academyCourses.map((course) => course.toJson()).toList(),
    'unlocked_achievement_ids': unlockedAchievementIds,
    'assigned_task_id': assignedTaskId,
    'task_started_at': taskStartedAt?.toIso8601String(),
    'next_task_at': nextTaskAt?.toIso8601String(),
    'auto_next_task': autoNextTask,
    'time_tracker_started_at': timeTrackerStartedAt?.toIso8601String(),
    'time_tracker_last_claim_at': timeTrackerLastClaimAt?.toIso8601String(),
    'xp': xp,
    'leaked_count': leakedCount,
    'cock_mind_count': cockMindCount,
    'play_profile': playProfile,
    'goal_before_extreme': goalBeforeExtreme,
    'maximum_intensity': maximumIntensity,
    'daily_goal': dailyGoal,
    'weekly_goal': weeklyGoal,
    'service_day_start_hour': serviceDayStartHour,
    'week_start_day': weekStartDay,
    'streak_bonus_enabled': streakBonusEnabled,
    'time_tracker_interval_minutes': timeTrackerIntervalMinutes,
    'time_tracker_xp_per_interval': timeTrackerXpPerInterval,
    'time_tracker_daily_xp_cap': timeTrackerDailyXpCap,
    'counter_service_day': counterServiceDay,
    'global_pause': globalPause,
    'paused_at': pausedAt?.toIso8601String(),
    'neutral_mode': neutralMode,
    'profile_name': profileName,
    'profile_title': profileTitle,
    'profile_about': profileAbout,
    'profile_photo_base64': profilePhotoBase64,
    'profile_card_achievement_ids': profileCardAchievementIds,
    'share_profile_card': shareProfileCard,
    'show_velvet_card': showVelvetCard,
    'sissy_academy': sissyAcademy?.toJson(),
    'sissy_academy_xp_class_ids': sissyAcademyXpClassIds,
    'accent_color': accentColor,
    'art_set': artSet,
    'animations': animations,
    'auto_trophies': autoTrophies,
    'current_phrase_id': currentPhraseId,
    'phrase_notifications': phraseNotifications,
    'phrase_active_start_hour': phraseActiveStartHour,
    'phrase_active_end_hour': phraseActiveEndHour,
    'phrase_quiet_start_hour': phraseQuietStartHour,
    'phrase_quiet_end_hour': phraseQuietEndHour,
    'phrase_max_per_hour': phraseMaxPerHour,
    'phrase_min_interval_minutes': phraseMinIntervalMinutes,
    'close_to_tray': closeToTray,
    'sounds_enabled': soundsEnabled,
    'outfit_presets': outfitPresets.map((item) => item.toJson()).toList(),
    'training_runs': trainingRuns.map((item) => item.toJson()).toList(),
    'library_folders': libraryFolders,
    'library_favorites': libraryFavorites,
    'library_muted': libraryMuted,
    'library_kind': libraryKind,
    'library_min_videos': libraryMinVideos,
    'library_auto_seconds': libraryAutoSeconds,
    'devices_enabled': devicesEnabled,
    'device_url': deviceUrl,
    'device_max_power': deviceMaxPower,
    'funscript_sync': funscriptSync,
    'coins': coins,
    'shop_items': [for (final item in shopItems) item.toJson()],
    'reward_items': [for (final item in rewardItems) item.toJson()],
    'reward_draws': [for (final item in rewardDraws) item.toJson()],
    'reward_chance': rewardChance,
    'punish_skipped': punishSkipped,
    'punish_expired': punishExpired,
    'reward_max_intensity': rewardMaxIntensity,
    'punish_max_intensity': punishMaxIntensity,
    'goal_reward_daily': goalRewardDaily,
    'goal_reward_weekly': goalRewardWeekly,
    'punish_missed_day': punishMissedDay,
    'goal_checked_day': goalCheckedDay,
    'purchases': [for (final item in purchases) item.toJson()],
    'claimed_challenges': claimedChallenges,
    'streak_freezes': streakFreezes,
    'frozen_days': frozenDays,
    'overlay_phrases': overlayPhrases,
    'overlay_interval_minutes': overlayIntervalMinutes,
    'tts_phrases': ttsPhrases,
    'auto_backups': autoBackups,
    'lock_pin_hash': lockPinHash,
    'lock_pin_salt': lockPinSalt,
    'lock_after_minutes': lockAfterMinutes,
    'lock_biometric': lockBiometric,
    'panic_key': panicKey,
    'onboarded': onboarded,
    'device_backend': deviceBackend,
    'lovense_address': lovenseAddress,
    'device_reward_buzz': deviceRewardBuzz,
    'lovense_auto_connect': lovenseAutoConnect,
    'trainer_toy_links': trainerToyLinks,
    'trainer_toy_power': trainerToyPower,
    'lovense_toy_prefs': {
      for (final entry in lovenseToyPrefs.entries)
        entry.key: entry.value.toJson(),
    },
    'custom_toy_patterns': [
      for (final item in customToyPatterns) item.toJson(),
    ],
    'task_reminders': taskReminders,
    'daily_reminder': dailyReminder,
    'daily_reminder_hour': dailyReminderHour,
    'reminder_style': reminderStyle,
    'popup_seconds': popupSeconds,
    'start_hidden': startHidden,
    'completion_sounds': completionSounds.map((item) => item.toJson()).toList(),
    'launch_at_sign_in': launchAtSignIn,
    'phrase_notified_at': phraseNotifiedAt
        .map((item) => item.toIso8601String())
        .toList(),
  };

  LocalAppData copyWith({
    List<TaskItem>? tasks,
    List<TaskRecord>? history,
    List<UserPhrase>? phrases,
    List<ManualSession>? sessions,
    List<TimeTrackerAward>? timeAwards,
    List<AcademyCourse>? academyCourses,
    List<String>? unlockedAchievementIds,
    String? assignedTaskId,
    DateTime? taskStartedAt,
    DateTime? nextTaskAt,
    bool clearTaskStartedAt = false,
    DateTime? pausedAt,
    bool clearPausedAt = false,
    bool clearNextTaskAt = false,
    bool? autoNextTask,
    DateTime? timeTrackerStartedAt,
    DateTime? timeTrackerLastClaimAt,
    bool clearTimeTracker = false,
    int? xp,
    int? leakedCount,
    int? cockMindCount,
    String? playProfile,
    int? goalBeforeExtreme,
    int? maximumIntensity,
    int? dailyGoal,
    int? weeklyGoal,
    int? serviceDayStartHour,
    int? weekStartDay,
    bool? streakBonusEnabled,
    int? timeTrackerIntervalMinutes,
    int? timeTrackerXpPerInterval,
    int? timeTrackerDailyXpCap,
    String? counterServiceDay,
    bool? globalPause,
    bool? neutralMode,
    String? profileName,
    String? profileTitle,
    String? profileAbout,
    String? profilePhotoBase64,
    List<String>? profileCardAchievementIds,
    bool? shareProfileCard,
    bool? showVelvetCard,
    bool clearProfilePhoto = false,
    SissyAcademyProfile? sissyAcademy,
    List<String>? sissyAcademyXpClassIds,
    int? accentColor,
    String? artSet,
    bool? animations,
    bool? autoTrophies,
    String? currentPhraseId,
    bool? phraseNotifications,
    int? phraseActiveStartHour,
    int? phraseActiveEndHour,
    int? phraseQuietStartHour,
    int? phraseQuietEndHour,
    int? phraseMaxPerHour,
    int? phraseMinIntervalMinutes,
    List<DateTime>? phraseNotifiedAt,
    bool? closeToTray,
    bool? launchAtSignIn,
    bool? soundsEnabled,
    List<CompletionSound>? completionSounds,
    List<OutfitPreset>? outfitPresets,
    List<TrainingRun>? trainingRuns,
    List<String>? libraryFolders,
    List<String>? libraryFavorites,
    bool? libraryMuted,
    String? libraryKind,
    int? libraryMinVideos,
    int? libraryAutoSeconds,
    bool? devicesEnabled,
    String? deviceUrl,
    int? deviceMaxPower,
    bool? funscriptSync,
    int? coins,
    List<ShopItem>? shopItems,
    List<RewardItem>? rewardItems,
    List<RewardDraw>? rewardDraws,
    int? rewardChance,
    bool? punishSkipped,
    bool? punishExpired,
    int? rewardMaxIntensity,
    int? punishMaxIntensity,
    bool? goalRewardDaily,
    bool? goalRewardWeekly,
    bool? punishMissedDay,
    String? goalCheckedDay,
    List<Purchase>? purchases,
    List<String>? claimedChallenges,
    int? streakFreezes,
    List<String>? frozenDays,
    bool? overlayPhrases,
    int? overlayIntervalMinutes,
    bool? ttsPhrases,
    bool? autoBackups,
    String? lockPinHash,
    String? lockPinSalt,
    int? lockAfterMinutes,
    bool? lockBiometric,
    bool? panicKey,
    bool? onboarded,
    String? deviceBackend,
    String? lovenseAddress,
    bool? deviceRewardBuzz,
    bool? lovenseAutoConnect,
    Map<String, String>? trainerToyLinks,
    int? trainerToyPower,
    Map<String, LovenseToyPrefs>? lovenseToyPrefs,
    List<CustomToyPattern>? customToyPatterns,
    bool? taskReminders,
    bool? dailyReminder,
    int? dailyReminderHour,
    String? reminderStyle,
    int? popupSeconds,
    bool? startHidden,
  }) => LocalAppData(
    devicesEnabled: devicesEnabled ?? this.devicesEnabled,
    deviceUrl: deviceUrl ?? this.deviceUrl,
    deviceMaxPower: deviceMaxPower ?? this.deviceMaxPower,
    funscriptSync: funscriptSync ?? this.funscriptSync,
    coins: coins ?? this.coins,
    shopItems: shopItems ?? this.shopItems,
    rewardItems: rewardItems ?? this.rewardItems,
    rewardDraws: rewardDraws ?? this.rewardDraws,
    rewardChance: rewardChance ?? this.rewardChance,
    punishSkipped: punishSkipped ?? this.punishSkipped,
    punishExpired: punishExpired ?? this.punishExpired,
    rewardMaxIntensity: rewardMaxIntensity ?? this.rewardMaxIntensity,
    punishMaxIntensity: punishMaxIntensity ?? this.punishMaxIntensity,
    goalRewardDaily: goalRewardDaily ?? this.goalRewardDaily,
    goalRewardWeekly: goalRewardWeekly ?? this.goalRewardWeekly,
    punishMissedDay: punishMissedDay ?? this.punishMissedDay,
    goalCheckedDay: goalCheckedDay ?? this.goalCheckedDay,
    purchases: purchases ?? this.purchases,
    claimedChallenges: claimedChallenges ?? this.claimedChallenges,
    streakFreezes: streakFreezes ?? this.streakFreezes,
    frozenDays: frozenDays ?? this.frozenDays,
    overlayPhrases: overlayPhrases ?? this.overlayPhrases,
    overlayIntervalMinutes:
        overlayIntervalMinutes ?? this.overlayIntervalMinutes,
    ttsPhrases: ttsPhrases ?? this.ttsPhrases,
    autoBackups: autoBackups ?? this.autoBackups,
    lockPinHash: lockPinHash ?? this.lockPinHash,
    lockPinSalt: lockPinSalt ?? this.lockPinSalt,
    lockAfterMinutes: lockAfterMinutes ?? this.lockAfterMinutes,
    lockBiometric: lockBiometric ?? this.lockBiometric,
    panicKey: panicKey ?? this.panicKey,
    onboarded: onboarded ?? this.onboarded,
    deviceBackend: deviceBackend ?? this.deviceBackend,
    lovenseAddress: lovenseAddress ?? this.lovenseAddress,
    deviceRewardBuzz: deviceRewardBuzz ?? this.deviceRewardBuzz,
    lovenseAutoConnect: lovenseAutoConnect ?? this.lovenseAutoConnect,
    trainerToyLinks: trainerToyLinks ?? this.trainerToyLinks,
    trainerToyPower: trainerToyPower ?? this.trainerToyPower,
    lovenseToyPrefs: lovenseToyPrefs ?? this.lovenseToyPrefs,
    customToyPatterns: customToyPatterns ?? this.customToyPatterns,
    taskReminders: taskReminders ?? this.taskReminders,
    dailyReminder: dailyReminder ?? this.dailyReminder,
    dailyReminderHour: dailyReminderHour ?? this.dailyReminderHour,
    reminderStyle: reminderStyle ?? this.reminderStyle,
    popupSeconds: popupSeconds ?? this.popupSeconds,
    startHidden: startHidden ?? this.startHidden,
    libraryFolders: libraryFolders ?? this.libraryFolders,
    libraryFavorites: libraryFavorites ?? this.libraryFavorites,
    libraryMuted: libraryMuted ?? this.libraryMuted,
    libraryKind: libraryKind ?? this.libraryKind,
    libraryMinVideos: libraryMinVideos ?? this.libraryMinVideos,
    libraryAutoSeconds: libraryAutoSeconds ?? this.libraryAutoSeconds,
    trainingRuns: trainingRuns ?? this.trainingRuns,
    outfitPresets: outfitPresets ?? this.outfitPresets,
    soundsEnabled: soundsEnabled ?? this.soundsEnabled,
    completionSounds: completionSounds ?? this.completionSounds,
    closeToTray: closeToTray ?? this.closeToTray,
    launchAtSignIn: launchAtSignIn ?? this.launchAtSignIn,
    autoTrophies: autoTrophies ?? this.autoTrophies,
    currentPhraseId: currentPhraseId ?? this.currentPhraseId,
    phraseNotifications: phraseNotifications ?? this.phraseNotifications,
    phraseActiveStartHour: phraseActiveStartHour ?? this.phraseActiveStartHour,
    phraseActiveEndHour: phraseActiveEndHour ?? this.phraseActiveEndHour,
    phraseQuietStartHour: phraseQuietStartHour ?? this.phraseQuietStartHour,
    phraseQuietEndHour: phraseQuietEndHour ?? this.phraseQuietEndHour,
    phraseMaxPerHour: phraseMaxPerHour ?? this.phraseMaxPerHour,
    phraseMinIntervalMinutes:
        phraseMinIntervalMinutes ?? this.phraseMinIntervalMinutes,
    phraseNotifiedAt: phraseNotifiedAt ?? this.phraseNotifiedAt,
    animations: animations ?? this.animations,
    accentColor: accentColor ?? this.accentColor,
    artSet: artSet ?? this.artSet,
    sissyAcademy: sissyAcademy ?? this.sissyAcademy,
    sissyAcademyXpClassIds:
        sissyAcademyXpClassIds ?? this.sissyAcademyXpClassIds,
    tasks: tasks ?? this.tasks,
    history: history ?? this.history,
    phrases: phrases ?? this.phrases,
    sessions: sessions ?? this.sessions,
    timeAwards: timeAwards ?? this.timeAwards,
    academyCourses: academyCourses ?? this.academyCourses,
    unlockedAchievementIds:
        unlockedAchievementIds ?? this.unlockedAchievementIds,
    assignedTaskId: assignedTaskId ?? this.assignedTaskId,
    taskStartedAt: clearTaskStartedAt
        ? null
        : taskStartedAt ?? this.taskStartedAt,
    nextTaskAt: clearNextTaskAt ? null : nextTaskAt ?? this.nextTaskAt,
    autoNextTask: autoNextTask ?? this.autoNextTask,
    timeTrackerStartedAt: clearTimeTracker
        ? null
        : timeTrackerStartedAt ?? this.timeTrackerStartedAt,
    timeTrackerLastClaimAt: clearTimeTracker
        ? null
        : timeTrackerLastClaimAt ?? this.timeTrackerLastClaimAt,
    xp: xp ?? this.xp,
    leakedCount: leakedCount ?? this.leakedCount,
    cockMindCount: cockMindCount ?? this.cockMindCount,
    playProfile: playProfile ?? this.playProfile,
    goalBeforeExtreme: goalBeforeExtreme ?? this.goalBeforeExtreme,
    maximumIntensity: maximumIntensity ?? this.maximumIntensity,
    dailyGoal: dailyGoal ?? this.dailyGoal,
    weeklyGoal: weeklyGoal ?? this.weeklyGoal,
    serviceDayStartHour: serviceDayStartHour ?? this.serviceDayStartHour,
    weekStartDay: weekStartDay ?? this.weekStartDay,
    streakBonusEnabled: streakBonusEnabled ?? this.streakBonusEnabled,
    timeTrackerIntervalMinutes:
        timeTrackerIntervalMinutes ?? this.timeTrackerIntervalMinutes,
    timeTrackerXpPerInterval:
        timeTrackerXpPerInterval ?? this.timeTrackerXpPerInterval,
    timeTrackerDailyXpCap: timeTrackerDailyXpCap ?? this.timeTrackerDailyXpCap,
    counterServiceDay: counterServiceDay ?? this.counterServiceDay,
    globalPause: globalPause ?? this.globalPause,
    pausedAt: clearPausedAt ? null : pausedAt ?? this.pausedAt,
    neutralMode: neutralMode ?? this.neutralMode,
    profileName: profileName ?? this.profileName,
    profileTitle: profileTitle ?? this.profileTitle,
    profileAbout: profileAbout ?? this.profileAbout,
    profilePhotoBase64: clearProfilePhoto
        ? null
        : profilePhotoBase64 ?? this.profilePhotoBase64,
    profileCardAchievementIds:
        profileCardAchievementIds ?? this.profileCardAchievementIds,
    shareProfileCard: shareProfileCard ?? this.shareProfileCard,
    showVelvetCard: showVelvetCard ?? this.showVelvetCard,
  );
}

List<T> _decodeList<T>(dynamic raw, T Function(Map<String, dynamic>) decode) {
  if (raw == null) return [];
  return (raw as List<dynamic>)
      .map((item) => decode(Map<String, dynamic>.from(item as Map)))
      .toList();
}

ThemeData _buildTheme([Color accent = _defaultAccent]) {
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  const inputRadius = BorderRadius.all(Radius.circular(12));
  const strong = TextStyle(fontWeight: FontWeight.w700);
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: _bg,
    colorScheme: ColorScheme.fromSeed(
      seedColor: accent,
      brightness: Brightness.dark,
      surface: _card,
      primary: accent,
      onPrimary: _onColor,
      secondary: accent,
      onSecondary: _onColor,
      onSurface: _ink,
      outline: _glassBorder,
    ),
    fontFamilyFallback: const ['Segoe UI', 'Roboto', 'Helvetica Neue', 'Arial'],
    textTheme: const TextTheme(
      displayMedium: TextStyle(color: _ink, fontWeight: FontWeight.w800),
      headlineMedium: TextStyle(
        color: _ink,
        fontWeight: FontWeight.w800,
        letterSpacing: -.4,
      ),
      headlineSmall: TextStyle(color: _ink, fontWeight: FontWeight.w800),
      titleLarge: TextStyle(color: _ink, fontWeight: FontWeight.w800),
      titleMedium: TextStyle(color: _ink, fontWeight: FontWeight.w700),
      bodyMedium: TextStyle(color: _ink, height: 1.5),
      bodySmall: TextStyle(color: _muted, height: 1.4),
      labelLarge: TextStyle(color: _ink, fontWeight: FontWeight.w700),
      labelSmall: TextStyle(color: _muted, fontWeight: FontWeight.w600),
    ),
    dividerTheme: const DividerThemeData(color: _glassBorder, thickness: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: _glass,
      border: const OutlineInputBorder(
        borderRadius: inputRadius,
        borderSide: _hardBorder,
      ),
      enabledBorder: const OutlineInputBorder(
        borderRadius: inputRadius,
        borderSide: _hardBorder,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: inputRadius,
        borderSide: BorderSide(color: accent, width: 2),
      ),
    ),
    cardTheme: const CardThemeData(
      color: _card,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: _radius, side: _hardBorder),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: Color(0xFF17142A),
      shape: RoundedRectangleBorder(borderRadius: _radius, side: _hardBorder),
    ),
    datePickerTheme: sagittarixDatePicker(),
    timePickerTheme: sagittarixTimePicker(accent),
    canvasColor: _menuColor,
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: _glass,
        foregroundColor: _ink,
        selectedBackgroundColor: accent,
        selectedForegroundColor: _onColor,
        side: const BorderSide(color: _glassBorder),
      ),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: const WidgetStatePropertyAll(_menuColor),
        shape: WidgetStatePropertyAll(shape),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: _menuColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _glassBorder),
      ),
      textStyle: const TextStyle(color: _ink, fontSize: 12),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: const Color(0xFF1C1830),
      shape: shape,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: const Color(0xFF221D33),
      contentTextStyle: const TextStyle(color: _ink),
      shape: shape,
      behavior: SnackBarBehavior.floating,
    ),
    switchTheme: SwitchThemeData(
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      trackColor: WidgetStateProperty.resolveWith(
        (s) =>
            s.contains(WidgetState.selected) ? accent : const Color(0x26FFFFFF),
      ),
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? _onColor : _ink,
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: accent,
      linearTrackColor: const Color(0x14FFFFFF),
      borderRadius: BorderRadius.circular(4),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: _glass,
      selectedColor: accent.withValues(alpha: .25),
      side: _hardBorder,
      shape: const StadiumBorder(),
      labelStyle: const TextStyle(color: _ink),
      secondaryLabelStyle: const TextStyle(color: _ink),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        foregroundColor: _onColor,
        backgroundColor: accent,
        disabledBackgroundColor: const Color(0x14FFFFFF),
        disabledForegroundColor: _muted,
        elevation: 0,
        textStyle: const TextStyle(fontWeight: FontWeight.w800),
        shape: shape,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: _ink,
        backgroundColor: _glass,
        side: const BorderSide(color: Color(0x24FFFFFF)),
        textStyle: strong,
        shape: shape,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Color.lerp(accent, Colors.white, .3),
        shape: shape,
        textStyle: strong,
      ),
    ),
  );
}

final _messengerKey = GlobalKey<ScaffoldMessengerState>();
final _navigatorKey = GlobalKey<NavigatorState>();

/// Shows [message] with an Undo button; Undo saves [before] back.
/// Used for one-click actions that are easy to hit by mistake.
void _showUndo(
  String message,
  LocalAppData before,
  void Function(LocalAppData) save,
) {
  _messengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 6),
        persist: false,
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            save(before);
            _messengerKey.currentState
              ?..hideCurrentSnackBar()
              ..showSnackBar(const SnackBar(content: Text('Undone.')));
          },
        ),
      ),
    );
}

class GoodBoyApp extends StatelessWidget {
  const GoodBoyApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    scaffoldMessengerKey: _messengerKey,
    navigatorKey: _navigatorKey,
    title: 'sagitt.puppy',
    debugShowCheckedModeBanner: false,
    theme: _buildTheme(),
    builder: (context, child) =>
        _ReminderLayer(child: _LockLayer(child: child!)),
    home: const AppBootstrap(),
  );
}

class AppBootstrap extends StatefulWidget {
  const AppBootstrap({super.key});

  @override
  State<AppBootstrap> createState() => _AppBootstrapState();
}

class _AppBootstrapState extends State<AppBootstrap> {
  late Future<(SagittarixComponent, LocalAppData)> _load = _loadLocalData();

  Future<(SagittarixComponent, LocalAppData)> _loadLocalData() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      _uiAssets = manifest
          .listAssets()
          .where((path) => path.startsWith('assets/ui/'))
          .toSet();
    } catch (_) {
      _uiAssets = const {};
    }
    await _migrateWindowsData();
    final preferences = await _openStore();
    _storeLocation = preferences.location;
    final encoded = preferences.getString(_storageKey);
    final decoded = encoded == null
        ? const <String, dynamic>{}
        : jsonDecode(encoded) as Map<String, dynamic>;
    var data = _normalizeForServiceDay(
      _dedupeTaskIds(LocalAppData.fromJson(decoded)),
      DateTime.now(),
    );
    // Before a task is picked: the Dom's queue comes first.
    _domInbox = dom.DomInbox(store: preferences)..actions = _DomActions();
    if (!data.globalPause) {
      final existing = data.tasks
          .where((task) => task.id == data.assignedTaskId && task.enabled)
          .firstOrNull;
      final assigned =
          existing ??
          (data.autoNextTask
              ? _domQueuedTask(data) ??
                    _pickTask(data.copyWith(assignedTaskId: ''))
              : null);
      data = assigned == null
          ? data.copyWith(
              assignedTaskId: '',
              clearTaskStartedAt: true,
              clearNextTaskAt: true,
            )
          : data.copyWith(
              assignedTaskId: assigned.id,
              taskStartedAt: existing == null
                  ? DateTime.now()
                  : data.taskStartedAt ?? DateTime.now(),
              clearNextTaskAt: true,
            );
    }
    _sync.load(preferences, _syncedPart(data));
    _sync.domInbox = _domInbox;
    // A Dom who left before this was cleaned up on unpairing.
    if (_sync.pairedDoms.isEmpty) _domInbox?.domGone();
    // The Dom's standing rules are checked while a Dom holds the leash.
    _domRules?.cancel();
    _domRules = Timer.periodic(const Duration(seconds: 30), (_) {
      final inbox = _domInbox;
      if (inbox == null ||
          !inbox.needsWatch ||
          !_sync.domAccess ||
          _sync.pairedDoms.isEmpty) {
        return;
      }
      try {
        inbox.watch(dom.SubStatus.fromJson(_domStatus()));
      } catch (error) {
        debugPrint('Dom rules: $error');
      }
    });
    _locked.value = data.lockPinHash.isNotEmpty;
    final saved = await preferences.setString(
      _storageKey,
      jsonEncode(data.toJson()),
    );
    if (!saved) throw StateError('The platform did not confirm the save.');
    return (preferences, data);
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<(SagittarixComponent, LocalAppData)>(
        future: _load,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Scaffold(
              body: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Your local data could not be opened.',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'The saved data was left untouched. Check the app storage '
                          'and try again.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: () => setState(() {
                            _load = _loadLocalData();
                          }),
                          child: const Text('Try again'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          final (preferences, data) = snapshot.requireData;
          return GoodBoyShell(preferences: preferences, initialData: data);
        },
      );
}

class GoodBoyShell extends StatefulWidget {
  const GoodBoyShell({
    required this.preferences,
    required this.initialData,
    super.key,
  });

  final SagittarixComponent preferences;
  final LocalAppData initialData;

  @override
  State<GoodBoyShell> createState() => _GoodBoyShellState();
}

class _GoodBoyShellState extends State<GoodBoyShell>
    with WidgetsBindingObserver, WindowListener, TrayListener {
  late LocalAppData _data = widget.initialData;
  AppSection _section = AppSection.home;
  String? _storageError;
  bool _saving = false;
  bool _menuOpen = false;
  Timer? _taskTimer;
  int _widgetRequestId = 0;
  WidgetRequestWatcher? _widgetWatcher;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _readData = () => _data;
    libraryHost = const _AppLibraryHost();
    _locked.addListener(_onLockChanged);
    if (_desktopWindow) {
      windowManager.addListener(this);
      trayManager.addListener(this);
      _setupTray();
      // Keeps the sign-in entry pointing at this exe (renamed builds, moves).
      if (_data.launchAtSignIn) {
        unawaited(_setLaunchAtSignIn(true, hidden: _data.startHidden));
      }
    }
    _taskTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _checkTasks(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkTasks());
    _deliverReminder = _deliver;
    _reminderActions
      ..open = _openReminder
      ..dismiss = _dismissReminder
      ..another = _anotherPhrase;
    _openSectionRequest.addListener(_onOpenSectionRequest);
    _onOpenSectionRequest();
    _sync.apply = (state) => _save(_withSyncedPart(_readData(), state));
    _sync.readSubStatus = _domStatus;
    _sync.readProof = _domProof;
    _domSave = _save;
    _domNotify = _notify;
    _sync.start();
    if (_desktopWindow) {
      // Continue after requests handled before a restart (no replay).
      _widgetRequestId = handledWidgetRequest(widget.preferences);
      _publishWidgetSnapshot();
      _widgetWatcher = WidgetRequestWatcher(
        app: _sagittarixId,
        lastHandled: () => _widgetRequestId,
        onRequest: _onWidgetRequest,
        heartbeat: () async => _publishWidgetSnapshot(),
      )..start();
    }
    _autoConnectLovense();
    _miniSave = _save;
    unawaited(_updateHomeWidget(_data));
    unawaited(_checkHomeWidgets());
    _panic = _doPanic;
    if (_desktopWindow) {
      unawaited(
        hotKeyManager.unregisterAll().whenComplete(
          () => _updatePanicKey(_data.panicKey),
        ),
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_autoBackup(_data));
      if (!_data.onboarded && mounted) {
        showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => Theme(
            data: _buildTheme(_accent),
            child: _WelcomeWizard(onSave: _save),
          ),
        );
      }
    });
    if (_scheduledReminders) {
      unawaited(
        _initLocalNotifications().then((_) {
          _onOpenSectionRequest();
          _scheduleReminders(_readData(), force: true);
        }),
      );
    }
  }

  Future<void> _doPanic() async {
    _safeStop();
    _domSafety('Hit panic');
    if (_miniActive) await _leaveMini(open: false);
    _popup.value = null;
    if (_popupWindowActive) {
      _popupWindowActive = false;
      await _leavePopupWindow(open: false);
    }
    _lockNow();
    if (_desktopWindow) {
      _noteBackground();
      await windowManager.hide();
    }
  }

  @override
  void onWindowMinimize() => _noteBackground();

  @override
  void onWindowFocus() => _noteForeground();

  // ---- Reminders --------------------------------------------------------

  bool _popupWindowActive = false;
  final _firedReminders = <String>{};

  void _onOpenSectionRequest() {
    final section = _openSectionRequest.value;
    if (section == null || !mounted) return;
    _openSectionRequest.value = null;
    setState(() => _section = section);
  }

  Future<void> _deliver(_Reminder original) async {
    // Never show reminder text over the lock screen.
    final reminder = _locked.value
        ? _Reminder(original.kind, 'sagitt.puppy', 'A new reminder is ready.')
        : original;
    if (!_desktopWindow) {
      _popup.value = _PopupState(reminder, window: false);
      return;
    }
    if (reminder.kind == _ReminderKind.phrase && !_locked.value) {
      unawaited(_speak(reminder.body));
    }
    if (_flashing || _miniActive) {
      await _showToast(reminder);
      return;
    }
    if (_popupWindowActive) {
      _popup.value = _PopupState(reminder, window: true);
      return;
    }
    var visible = false, minimized = false, focused = false;
    try {
      visible = await windowManager.isVisible();
      minimized = await windowManager.isMinimized();
      focused = await windowManager.isFocused();
    } catch (_) {}
    if (visible && !minimized && focused) {
      _popup.value = _PopupState(reminder, window: false);
      return;
    }
    if (visible || minimized) {
      await _showToast(reminder);
      return;
    }
    final style = _data.reminderStyle;
    if (style != 'popup') await _showToast(reminder);
    if (style == 'toast') return;
    _popup.value = _PopupState(reminder, window: true);
    try {
      await WidgetsBinding.instance.endOfFrame.timeout(
        const Duration(milliseconds: 400),
      );
    } catch (_) {}
    if (await _enterPopupWindow()) {
      _popupWindowActive = true;
    } else {
      _popup.value = null;
      if (style == 'popup') await _showToast(reminder);
    }
  }

  Future<void> _showToast(_Reminder reminder) async {
    try {
      if (!_notifierReady) {
        await localNotifier.setup(appName: 'sagitt.puppy');
        _notifierReady = true;
      }
      final toast = LocalNotification(
        title: reminder.title,
        body: reminder.body,
      );
      toast.onClick = () => _openReminder(reminder);
      await toast.show();
    } catch (_) {}
  }

  Future<void> _openReminder(_Reminder reminder) async {
    _popup.value = null;
    if (_popupWindowActive) {
      _popupWindowActive = false;
      _windowShownOnce = true;
      await _leavePopupWindow(open: true);
    } else if (_desktopWindow) {
      await _showWindow();
    }
    if (mounted) setState(() => _section = reminder.section);
  }

  Future<void> _dismissReminder() async {
    _popup.value = null;
    if (_popupWindowActive) {
      _popupWindowActive = false;
      await _leavePopupWindow(open: false);
    }
  }

  void _anotherPhrase() {
    final current = _popup.value;
    final phrase = _pickPhrase(
      _eligiblePhrases(_data, DateTime.now(), forNotification: true),
      avoidId: current?.reminder.phraseId ?? _data.currentPhraseId,
    );
    if (phrase == null) return;
    _save(_data.copyWith(currentPhraseId: phrase.id));
    _popup.value = _PopupState(
      _phraseReminder(phrase, _data.neutralMode),
      window: current?.window ?? false,
    );
  }

  Future<void> _maybeFlash(DateTime now) async {
    final data = _data;
    if (!data.overlayPhrases ||
        data.neutralMode ||
        data.globalPause ||
        _locked.value ||
        _flashing ||
        _popupWindowActive) {
      return;
    }
    final gap = Duration(minutes: data.overlayIntervalMinutes);
    if (now.difference(_lastFlash) < gap) return;
    // A random moment after the interval (checks run every 30 s).
    if (Random().nextDouble() > .35) return;
    if (!_hourInRange(
          now.hour,
          data.phraseActiveStartHour,
          data.phraseActiveEndHour,
        ) ||
        _hourInRange(
          now.hour,
          data.phraseQuietStartHour,
          data.phraseQuietEndHour,
        )) {
      return;
    }
    try {
      if (await windowManager.isVisible()) return;
    } catch (_) {
      return;
    }
    final phrase = _pickPhrase(
      _eligiblePhrases(data, now, forNotification: true),
      avoidId: data.currentPhraseId,
    );
    if (phrase != null) await _flashOverlay(phrase.text);
  }

  /// Task-ending and daily check-in reminders for the in-process timer.
  _Reminder? _timedReminder(DateTime now) {
    final data = _data;
    if (data.taskReminders && !data.globalPause) {
      final task = _assignedTask(data);
      final started = data.taskStartedAt;
      if (task != null && started != null && task.durationMinutes >= 10) {
        final end = started.add(Duration(minutes: task.durationMinutes));
        if (now.isAfter(end.subtract(const Duration(minutes: 5))) &&
            now.isBefore(end) &&
            _firedReminders.add(
              'end:${task.id}:${started.millisecondsSinceEpoch}',
            )) {
          return _taskEndingReminder(task, data.neutralMode);
        }
      }
    }
    final lock = data.activeSession?.lock;
    if (lock != null &&
        !lock.hideTimer &&
        now.isAfter(lock.plannedEnd) &&
        _firedReminders.add('release:${lock.plannedEnd.toIso8601String()}')) {
      return data.neutralMode
          ? const _Reminder(
              _ReminderKind.daily,
              'Reminder',
              'Your timer has ended.',
            )
          : const _Reminder(
              _ReminderKind.daily,
              'Release time',
              'Your lock time is up. You may unlock now, good boy.',
            );
    }
    if (data.dailyReminder && now.hour == data.dailyReminderHour) {
      final key = 'daily:${now.year}-${now.month}-${now.day}';
      if (!_firedReminders.contains(key) &&
          _completedOnServiceDay(
                data,
                _serviceDayStart(now, data.serviceDayStartHour),
              ) ==
              0) {
        _firedReminders.add(key);
        return _dailyReminder(data.neutralMode);
      }
    }
    return null;
  }

  @override
  void dispose() {
    _widgetWatcher?.stop();
    _locked.removeListener(_onLockChanged);
    WidgetsBinding.instance.removeObserver(this);
    if (_desktopWindow) {
      windowManager.removeListener(this);
      trayManager.removeListener(this);
    }
    _taskTimer?.cancel();
    _sync.stop();
    _domRules?.cancel();
    _domRules = null;
    _openSectionRequest.removeListener(_onOpenSectionRequest);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _noteBackground();
    }
    if (state == AppLifecycleState.resumed) {
      _noteForeground();
      _checkTasks();
      _scheduleReminders(_data);
      _sync.onResume();
      unawaited(_checkHomeWidgets());
    }
  }

  /// Picks up what was tapped or chosen on the Android widgets.
  Future<void> _checkHomeWidgets() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final tap = homeWidgetTap(
        await HomeWidget.getWidgetData<String>(homeWidgetTapKey),
        DateTime.now(),
      );
      await HomeWidget.saveWidgetData<String>(homeWidgetTapKey, null);
      if (!mounted) return;
      if (tap == 'stop') {
        await _doPanic();
        _notify('Stopped. Toys stay off until you leave the app and return.');
      } else if (tap != null) {
        _openSectionRequest.value = tap == 'timer'
            ? (_data.activeSession == null
                  ? AppSection.tasks
                  : AppSection.lockedUp)
            : AppSection.values.where((s) => s.name == tap).firstOrNull;
      }
      final phrase = await HomeWidget.getWidgetData<String>(
        homeWidgetPhraseKey,
      );
      if (phrase == null || !mounted) return;
      if (await _save(applyWidgetReroll(_data, phrase, DateTime.now()))) {
        await HomeWidget.saveWidgetData<String>(homeWidgetPhraseKey, null);
      }
    } on PlatformException catch (_) {
      // The widgets' storage is unavailable: nothing to pick up.
    } on MissingPluginException catch (_) {}
  }

  Future<void> _checkTasks() async {
    if (!mounted || _saving) return;
    final checkNow = DateTime.now();
    if (checkNow.difference(_lastMilestoneCheck).inSeconds >= 30) {
      _lastMilestoneCheck = checkNow;
      if (_newMilestones(_data, checkNow).isNotEmpty) {
        await _save(_data);
        return;
      }
      final frozen = _autoStreakFreeze(_data, checkNow);
      if (frozen != null) {
        await _save(frozen);
        _notify('Streak freeze used for yesterday. Your streak is safe.');
        return;
      }
      // Runs after the freeze, so a frozen day is never punished.
      final missed = _missedDayCheck(_data, checkNow);
      if (missed != null) {
        await _save(_data.copyWith(goalCheckedDay: missed.day));
        if (missed.punish) {
          unawaited(
            _presentDraw(
              _punishmentKind,
              'Missed the daily goal (${missed.day})',
              _save,
            ),
          );
        }
        return;
      }
      if (_desktopWindow) {
        final timed = _timedReminder(checkNow);
        if (timed != null) unawaited(_deliver(timed));
        unawaited(_maybeFlash(checkNow));
      }
      final due = _desktopWindow ? _duePhrase(_data, checkNow) : null;
      if (due != null) {
        unawaited(_deliver(_phraseReminder(due, _data.neutralMode)));
        await _save(
          _data.copyWith(
            currentPhraseId: due.id,
            phraseNotifiedAt: [
              ..._data.phraseNotifiedAt.where(
                (time) => checkNow.difference(time).inHours < 24,
              ),
              checkNow,
            ],
          ),
        );
        return;
      }
      final banner = _eligiblePhrases(_data, checkNow);
      if (banner.isNotEmpty &&
          !banner.any((item) => item.id == _data.currentPhraseId)) {
        await _save(_data.copyWith(currentPhraseId: _pickPhrase(banner)!.id));
        return;
      }
    }
    if (_data.globalPause) return;
    final now = DateTime.now();
    final current = _assignedTask(_data);
    // A due task waits for the one that is running.
    final scheduledTask = current == null
        ? _dueScheduledTask(_data, now)
        : null;
    if (scheduledTask != null) {
      await _save(
        _data.copyWith(
          assignedTaskId: scheduledTask.id,
          taskStartedAt: now,
          clearNextTaskAt: true,
        ),
      );
      if (_data.taskReminders) {
        unawaited(
          _deliver(
            _Reminder(
              _ReminderKind.newTask,
              'Scheduled task',
              _data.neutralMode
                  ? 'A scheduled task is waiting.'
                  : scheduledTask.title,
            ),
          ),
        );
      }
      return;
    }
    if (current != null &&
        _data.taskStartedAt != null &&
        !now.isBefore(
          _data.taskStartedAt!.add(Duration(minutes: current.durationMinutes)),
        )) {
      await _recordTask(_data, current, TaskOutcome.expired, _save, _notify);
      return;
    }
    if (_data.autoNextTask &&
        _data.nextTaskAt != null &&
        !now.isBefore(_data.nextTaskAt!)) {
      final task = _domQueuedTask(_data) ?? _pickTask(_data);
      if (task != null) {
        await _save(
          _data.copyWith(
            assignedTaskId: task.id,
            taskStartedAt: now,
            clearNextTaskAt: true,
          ),
        );
        if (_desktopWindow && _data.taskReminders) {
          unawaited(_deliver(_newTaskReminder(task, _data.neutralMode)));
        }
      } else {
        final saved = await _save(
          _data.tasks.isEmpty
              ? _data.copyWith(clearNextTaskAt: true)
              : _data.copyWith(nextTaskAt: _nextTaskTime(now)),
        );
        if (saved && mounted) _notify('No eligible tasks are available yet.');
      }
      return;
    }
    if (current != null) setState(() {});
  }

  String? _publishedCardKey;

  /// Keeps the card offered to Sagitt.Velvet in step with the profile.
  void _syncProfileCard(LocalAppData data, {required bool wasSharing}) {
    if (!data.shareProfileCard) {
      _publishedCardKey = null;
      if (wasSharing) {
        unawaited(SharedProfiles.unpublish('puppy').catchError((Object _) {}));
      }
      return;
    }
    final card = _puppyProfileCard(data);
    if (card.contentKey == _publishedCardKey) return;
    _publishedCardKey = card.contentKey;
    unawaited(
      SharedProfiles.publish(card).catchError((Object _) {
        _publishedCardKey = null;
      }),
    );
  }

  void _publishWidgetSnapshot() => unawaited(
    widget.preferences.setString(
      widgetSnapshotKey,
      jsonEncode(
        buildWidgetSnapshot(_data, DateTime.now(), _widgetRequestId).toJson(),
      ),
    ),
  );

  Future<void> _onWidgetRequest(WidgetRequest request) async {
    switch (request.kind) {
      case WidgetRequestKind.reroll:
        await _save(applyWidgetReroll(_data, request.phraseId, DateTime.now()));
      case WidgetRequestKind.panic:
        await _doPanic();
      case WidgetRequestKind.focus:
        await windowManager.show();
        await windowManager.focus();
    }
    _widgetRequestId = request.id;
    _publishWidgetSnapshot();
  }

  Future<bool> _save(LocalAppData next) async {
    var dataToSave = _followPause(
      _normalizeForServiceDay(next, DateTime.now()),
      DateTime.now(),
    );
    if (!dataToSave.autoNextTask && dataToSave.nextTaskAt != null) {
      dataToSave = dataToSave.copyWith(clearNextTaskAt: true);
    }
    if (!_data.autoNextTask &&
        dataToSave.autoNextTask &&
        dataToSave.assignedTaskId.isEmpty &&
        dataToSave.tasks.isNotEmpty &&
        dataToSave.nextTaskAt == null) {
      dataToSave = dataToSave.copyWith(
        nextTaskAt: _nextTaskTime(DateTime.now()),
      );
    }
    final unlockedNow = _newMilestones(dataToSave, DateTime.now());
    if (unlockedNow.isNotEmpty) {
      dataToSave = dataToSave.copyWith(
        unlockedAchievementIds: [
          ...dataToSave.unlockedAchievementIds,
          ...unlockedNow.map((item) => item.id),
        ],
      );
    }
    final assigned = _assignedTask(dataToSave);
    if (assigned == null && dataToSave.assignedTaskId.isNotEmpty) {
      dataToSave = dataToSave.copyWith(
        assignedTaskId: '',
        clearTaskStartedAt: true,
      );
    }
    if (!dataToSave.globalPause &&
        dataToSave.assignedTaskId.isEmpty &&
        dataToSave.nextTaskAt == null &&
        ((_data.tasks.isEmpty && next.tasks.isNotEmpty) ||
            (_data.assignedTaskId.isNotEmpty &&
                assigned == null &&
                next.assignedTaskId.isNotEmpty) ||
            (_data.globalPause && !next.globalPause))) {
      final task = _domQueuedTask(dataToSave) ?? _pickTask(dataToSave);
      if (task != null) {
        dataToSave = dataToSave.copyWith(
          assignedTaskId: task.id,
          taskStartedAt: DateTime.now(),
        );
      }
    }
    final previous = _data;
    setState(() {
      // At once, so a second change made before this one is written builds
      // on it instead of undoing it.
      _data = dataToSave;
      _saving = true;
      _storageError = null;
    });
    try {
      final saved = await widget.preferences.setString(
        _storageKey,
        jsonEncode(dataToSave.toJson()),
      );
      if (!saved) throw StateError('The platform did not confirm the save.');
      if (!mounted) return false;
      setState(() => _saving = false);
      _syncProfileCard(dataToSave, wasSharing: previous.shareProfileCard);
      if (_widgetWatcher != null) _publishWidgetSnapshot();
      if (dataToSave.level > previous.level && dataToSave.xp > 0) {
        _celebrateLevelUp(context, dataToSave.level);
      }
      for (final item in unlockedNow) {
        _celebrateTrophy(item);
      }
      if (_desktopWindow) {
        unawaited(windowManager.setPreventClose(dataToSave.closeToTray));
      }
      _scheduleReminders(dataToSave);
      _sync.noteLocalChange(_syncedPart(dataToSave));
      unawaited(_autoBackup(dataToSave));
      unawaited(_updateHomeWidget(dataToSave));
      if (_desktopWindow) unawaited(_updatePanicKey(dataToSave.panicKey));
      return true;
    } catch (error) {
      if (!mounted) return false;
      setState(() {
        if (identical(_data, dataToSave)) _data = previous;
        _saving = false;
        _storageError = 'Changes could not be saved: $error';
      });
      return false;
    }
  }

  void _celebrateTrophy(AchievementDefinition item) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 5),
        content: Row(
          children: [
            Icon(item.icon, color: _accent),
            const SizedBox(width: 12),
            Expanded(
              child: Text.rich(
                TextSpan(
                  text: 'Trophy unlocked · ',
                  style: const TextStyle(color: _muted),
                  children: [
                    TextSpan(
                      text: item.title,
                      style: const TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  DateTime _lastMilestoneCheck = DateTime.fromMillisecondsSinceEpoch(0);

  // ---- Windows tray -------------------------------------------------------

  bool _trayHintShown = false;

  Future<void> _setupTray() async {
    try {
      await trayManager.setIcon('assets/app/tray.ico');
      await trayManager.setToolTip('sagitt.puppy');
      await trayManager.setContextMenu(
        Menu(
          items: [
            MenuItem(key: 'show', label: 'Show sagitt.puppy'),
            MenuItem(key: 'mini', label: 'Mini panel'),
            MenuItem.separator(),
            MenuItem(key: 'phrase', label: 'Next phrase'),
            MenuItem(key: 'leaked', label: 'Add 1 · Leaked'),
            MenuItem(key: 'cock_mind', label: 'Add 1 · Cock Mind'),
            MenuItem.separator(),
            MenuItem(key: 'panic', label: 'Panic: stop toys and hide'),
            MenuItem(key: 'quit', label: 'Quit sagitt.puppy'),
          ],
        ),
      );
      await windowManager.setPreventClose(_data.closeToTray);
    } catch (_) {
      // The tray is optional; the app works without it.
    }
  }

  Future<void> _showWindow() async {
    if (_miniActive) {
      await _leaveMini(open: true);
      return;
    }
    if (_popupWindowActive) {
      _popup.value = null;
      _popupWindowActive = false;
      _windowShownOnce = true;
      await _leavePopupWindow(open: true);
      return;
    }
    await windowManager.show();
    if (!_windowShownOnce) {
      _windowShownOnce = true;
      await windowManager.maximize();
    }
    await windowManager.focus();
  }

  @override
  void onTrayIconMouseDown() => _showWindow();

  @override
  void onTrayIconRightMouseDown() => trayManager.popUpContextMenu();

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    final now = DateTime.now();
    switch (menuItem.key) {
      case 'show':
        _showWindow();
      case 'mini':
        _enterMini();
      case 'phrase':
        final phrase = _pickPhrase(
          _eligiblePhrases(_data, now),
          avoidId: _data.currentPhraseId,
        );
        if (phrase != null) {
          _save(_data.copyWith(currentPhraseId: phrase.id));
          _deliver(_phraseReminder(phrase, _data.neutralMode));
        }
      case 'leaked':
        final today = _normalizeForServiceDay(_data, now);
        _save(today.copyWith(leakedCount: today.leakedCount + 1));
      case 'cock_mind':
        final today = _normalizeForServiceDay(_data, now);
        _save(today.copyWith(cockMindCount: today.cockMindCount + 1));
      case 'panic':
        _doPanic();
      case 'quit':
        _quit();
    }
  }

  Future<void> _quit() async {
    await _intiface.disconnect();
    await _lovense.disconnect();
    await _sync.stopHub();
    try {
      await hotKeyManager.unregisterAll();
    } catch (_) {}
    await windowManager.setPreventClose(false);
    await trayManager.destroy();
    await windowManager.destroy();
  }

  @override
  void onWindowClose() async {
    if (!_data.closeToTray) {
      await _quit();
      return;
    }
    _noteBackground();
    await windowManager.hide();
    if (!_trayHintShown) {
      _trayHintShown = true;
      await _showPlainNotification(
        'sagitt.puppy is still running in the tray. Right-click its icon to quit.',
      );
    }
  }

  void _notify(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    _accent = Color(_data.accentColor);
    _artSet = _artSets.containsKey(_data.artSet) ? _data.artSet : 'places';
    _motion = _data.animations && !MediaQuery.of(context).disableAnimations;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.f11): _toggleFullScreen,
        // Ctrl+1…8 jump between sections, Ctrl+N creates a task.
        for (final (i, key) in const [
          LogicalKeyboardKey.digit1,
          LogicalKeyboardKey.digit2,
          LogicalKeyboardKey.digit3,
          LogicalKeyboardKey.digit4,
          LogicalKeyboardKey.digit5,
          LogicalKeyboardKey.digit6,
          LogicalKeyboardKey.digit7,
          LogicalKeyboardKey.digit8,
        ].indexed)
          if (i < AppSection.values.length)
            SingleActivator(key, control: true): () =>
                _select(AppSection.values[i]),
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): () {
          _select(AppSection.tasks);
          _showTaskEditor(context, data: _data, onSave: _save);
        },
      },
      child: Focus(
        autofocus: true,
        child: Theme(
          data: _buildTheme(_accent),
          child: KeyedSubtree(
            key: ValueKey('${_data.accentColor}/$_artSet/$_motion'),
            child: _buildShell(context),
          ),
        ),
      ),
    );
  }

  Widget _buildShell(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= 1200;
      final compact = !wide;
      return PopScope(
        // Android back: closes the menu, then returns to the Dashboard.
        canPop: !_menuOpen && _section == AppSection.home,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (_menuOpen) {
            setState(() => _menuOpen = false);
          } else {
            _select(AppSection.home);
          }
        },
        child: Scaffold(
          body: SafeArea(
            child: _WorkspaceBackground(
              child: Row(
                children: [
                  if (wide)
                    _NavigationPanel(
                      selected: _section,
                      data: _data,
                      onSelect: _select,
                    ),
                  Expanded(
                    child: Column(
                      children: [
                        _TopBar(
                          section: _section,
                          data: _data,
                          compact: compact,
                          onMenu: () => setState(() => _menuOpen = !_menuOpen),
                          onProfile: () =>
                              _showProfileCard(context, _data, _save),
                        ),
                        if (_menuOpen && !wide)
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxHeight: constraints.maxHeight * .5,
                            ),
                            child: SingleChildScrollView(
                              child: _CompactNavigation(
                                selected: _section,
                                onSelect: (section) {
                                  _select(section);
                                  setState(() => _menuOpen = false);
                                },
                              ),
                            ),
                          ),
                        if (_storageError != null)
                          MaterialBanner(
                            content: Text(_storageError!),
                            actions: [
                              TextButton(
                                onPressed: () =>
                                    setState(() => _storageError = null),
                                child: const Text('Dismiss'),
                              ),
                            ],
                          ),
                        Expanded(
                          child: _SectionContent(
                            section: _section,
                            data: _data,
                            saving: _saving,
                            compact: compact,
                            onSave: _save,
                            onNavigate: _select,
                            onNotify: _notify,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (wide)
                    _ProfilePanel(
                      data: _data,
                      onEdit: () => _showProfileEditor(context, _data, _save),
                      onChoosePhoto: () =>
                          _pickProfilePhoto(context, _data, _save),
                      onRemovePhoto: () =>
                          _save(_data.copyWith(clearProfilePhoto: true)),
                    ),
                ],
              ),
            ),
          ),
          bottomNavigationBar: SafeArea(
            top: false,
            child: _GameTaskbar(
              data: _data,
              section: _section,
              onStopSession: _stopActiveSession,
            ),
          ),
        ),
      );
    },
  );

  void _stopActiveSession() => _endActiveSession(context, _save, _notify);

  void _select(AppSection section) {
    setState(() {
      _section = section;
      _menuOpen = false;
    });
  }
}

class _WorkspaceBackground extends StatefulWidget {
  const _WorkspaceBackground({required this.child});

  final Widget child;

  @override
  State<_WorkspaceBackground> createState() => _WorkspaceBackgroundState();
}

class _WorkspaceBackgroundState extends State<_WorkspaceBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 40),
  );

  void _sync() {
    if (_motion && !_clock.isAnimating) {
      _clock.repeat();
    } else if (!_motion && _clock.isAnimating) {
      _clock.stop();
    }
  }

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _WorkspaceBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
    key: const ValueKey('workspace-background'),
    decoration: const BoxDecoration(color: _bg),
    child: CustomPaint(
      painter: _WorkspacePainter(_accent, _clock),
      child: RepaintBoundary(child: widget.child),
    ),
  );
}

class _WorkspacePainter extends CustomPainter {
  _WorkspacePainter(this.accent, this.clock) : super(repaint: clock);

  final Color accent;
  final Animation<double> clock;

  /// Fixed particle field: (x, y, radius, phase, speed), all normalised.
  static final _particles = [
    for (var i = 0; i < 48; i++)
      () {
        final r = math.Random(i * 7919 + 13);
        return (
          r.nextDouble(),
          r.nextDouble(),
          .6 + r.nextDouble() * 1.6,
          r.nextDouble(),
          .4 + r.nextDouble() * .8,
        );
      }(),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.value;
    final a = t * math.pi * 2;

    void glow(Offset center, double radius, double alpha) {
      final rect = Rect.fromCircle(center: center, radius: radius);
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = RadialGradient(
            colors: [
              accent.withValues(alpha: alpha),
              accent.withValues(alpha: 0),
            ],
          ).createShader(rect),
      );
    }

    glow(
      Offset(
        size.width * (.2 + .08 * math.sin(a)),
        size.height * (-.05 + .07 * math.cos(a)),
      ),
      size.width * .55,
      .20,
    );
    glow(
      Offset(
        size.width * (1.0 + .05 * math.cos(a * 2)),
        size.height * (.5 + .14 * math.sin(a)),
      ),
      size.width * .4,
      .09,
    );
    glow(
      Offset(size.width * (.55 + .18 * math.sin(a + 2)), size.height * 1.05),
      size.width * .35,
      .07,
    );

    final dot = Paint();
    for (final (x, y, radius, phase, speed) in _particles) {
      final yy = (y - t * speed * 2) % 1.0;
      final twinkle = .5 + .5 * math.sin(a * 6 + phase * math.pi * 2);
      final center = Offset(
        (x + .015 * math.sin(a * 2 + phase * 6)) * size.width,
        yy * size.height,
      );
      dot.color = accent.withValues(alpha: .06 * twinkle);
      canvas.drawCircle(center, radius * 3.2, dot);
      dot.color = accent.withValues(alpha: .12 + .4 * twinkle);
      canvas.drawCircle(center, radius, dot);
    }
  }

  @override
  bool shouldRepaint(covariant _WorkspacePainter oldDelegate) =>
      oldDelegate.accent != accent || oldDelegate.clock != clock;
}

List<AchievementDefinition> _pinnedOnCard(
  LocalAppData data, [
  List<String>? pinnedIds,
]) => pinnedAchievements(
  pinnedIds: pinnedIds ?? data.profileCardAchievementIds,
  unlockedIds: data.unlockedAchievementIds,
  catalog: allAchievements,
);

SharedProfileCard _puppyProfileCard(LocalAppData data) => SharedProfileCard(
  owner: 'puppy',
  appName: 'sagitt.puppy',
  name: data.profileName.trim(),
  title: data.profileTitle.trim(),
  level: data.level,
  photoBase64: data.profilePhotoBase64,
  badges: [
    for (final item in _pinnedOnCard(data))
      SharedCardBadge(title: item.title, category: item.category),
  ],
  updatedAt: DateTime.now(),
);

/// The card Sagitt.Velvet offers, shown as it is: it opens nothing.
class _LinkedVelvetCard extends StatefulWidget {
  const _LinkedVelvetCard();

  @override
  State<_LinkedVelvetCard> createState() => _LinkedVelvetCardState();
}

class _LinkedVelvetCardState extends State<_LinkedVelvetCard> {
  late final Future<SharedProfileCard?> _card = SharedProfiles.read('velvet')
      .catchError((Object _) => null);

  @override
  Widget build(BuildContext context) => FutureBuilder<SharedProfileCard?>(
    future: _card,
    builder: (context, snapshot) {
      final card = snapshot.data;
      if (card != null) return SagittarixProfileCardView(card: card);
      if (snapshot.connectionState != ConnectionState.done) {
        return const SizedBox.shrink();
      }
      return const Text(
        'No card yet. Turn on sharing in Sagitt.Velvet, My profile.',
        style: TextStyle(color: _muted, fontSize: 12),
      );
    },
  );
}

Future<void> _showProfileEditor(
  BuildContext context,
  LocalAppData data,
  ValueChanged<LocalAppData> onSave,
) => showDialog<void>(
  context: context,
  builder: (dialogContext) => _ProfileEditorDialog(data: data, onSave: onSave),
);

class _ProfileEditorDialog extends StatefulWidget {
  const _ProfileEditorDialog({required this.data, required this.onSave});

  final LocalAppData data;
  final ValueChanged<LocalAppData> onSave;

  @override
  State<_ProfileEditorDialog> createState() => _ProfileEditorDialogState();
}

class _ProfileEditorDialogState extends State<_ProfileEditorDialog> {
  late final _nameController = TextEditingController(
    text: widget.data.profileName,
  );
  late final _titleController = TextEditingController(
    text: widget.data.profileTitle,
  );
  late final _aboutController = TextEditingController(
    text: widget.data.profileAbout,
  );
  late List<String> _pinned = [
    for (final item in _pinnedOnCard(widget.data)) item.id,
  ];
  late bool _share = widget.data.shareProfileCard;
  late bool _showVelvet = widget.data.showVelvetCard;

  Future<void> _pickAchievements() async {
    final unlocked = widget.data.unlockedAchievementIds.toSet();
    final options = [
      for (final item in allAchievements)
        if (unlocked.contains(item.id)) item,
    ];
    var draft = _pinned;
    final result = await showDialog<List<String>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: Text(
            'Pin achievements (${draft.length}/$maxPinnedAchievements)',
          ),
          content: SizedBox(
            width: 440,
            height: 420,
            child: options.isEmpty
                ? const Text('Unlock an achievement to pin it here.')
                : ListView(
                    children: [
                      for (final item in options)
                        CheckboxListTile(
                          value: draft.contains(item.id),
                          title: Text(item.title),
                          subtitle: Text(item.category),
                          onChanged:
                              !draft.contains(item.id) &&
                                  draft.length >= maxPinnedAchievements
                              ? null
                              : (_) => setDialog(
                                  () => draft = togglePinnedAchievement(
                                    draft,
                                    item.id,
                                  ),
                                ),
                        ),
                    ],
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, draft),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
    if (result != null && mounted) setState(() => _pinned = result);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _titleController.dispose();
    _aboutController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Edit profile card'),
    content: SizedBox(
      width: 460,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameController,
              maxLength: 40,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Display name',
                hintText: 'Name shown on your profile',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _titleController,
              maxLength: 60,
              decoration: const InputDecoration(
                labelText: 'Title or role',
                hintText: 'How you want to describe yourself',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _aboutController,
              maxLength: 240,
              minLines: 3,
              maxLines: 5,
              decoration: const InputDecoration(
                labelText: 'About you',
                hintText: 'Your interests, preferences, or goals',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Pinned achievements '
                    '(${_pinned.length}/$maxPinnedAchievements)',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton(
                  onPressed: _pickAchievements,
                  child: const Text('Choose'),
                ),
              ],
            ),
            for (final item in _pinnedOnCard(widget.data, _pinned))
              _PinnedAchievement(title: item.title),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Share this card with Sagitt.Velvet'),
              subtitle: const Text(
                'Velvet can show your photo, name, title, level and pinned '
                'achievements on your profile there.',
              ),
              value: _share,
              onChanged: (value) => setState(() => _share = value),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Pin my Sagitt.Velvet profile'),
              subtitle: const Text(
                'Shows the card Velvet shares with this app.',
              ),
              value: _showVelvet,
              onChanged: (value) => setState(() => _showVelvet = value),
            ),
            if (_showVelvet) const _LinkedVelvetCard(),
            const SizedBox(height: 8),
            const Text(
              'This profile card is stored on this device.',
              style: TextStyle(color: _muted),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          widget.onSave(
            _readData().copyWith(
              profileName: _nameController.text.trim(),
              profileTitle: _titleController.text.trim(),
              profileAbout: _aboutController.text.trim(),
              profileCardAchievementIds: _pinned,
              shareProfileCard: _share,
              showVelvetCard: _showVelvet,
            ),
          );
          Navigator.pop(context);
        },
        child: const Text('Save profile'),
      ),
    ],
  );
}

Future<void> _pickProfilePhoto(
  BuildContext context,
  LocalAppData data,
  ValueChanged<LocalAppData> onSave,
) async {
  try {
    final selectedFile = await FilePicker.pickFile(type: FileType.image);
    if (selectedFile == null) return;
    final fileSize = await selectedFile.length();
    if (fileSize != null && fileSize > 20 * 1024 * 1024) {
      throw const FormatException('Choose an image smaller than 20 MB.');
    }
    final bytes = await selectedFile.readAsBytes();
    if (bytes.isEmpty) {
      throw const FormatException('The selected image could not be read.');
    }
    if (bytes.length > 20 * 1024 * 1024) {
      throw const FormatException('Choose an image smaller than 20 MB.');
    }
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      throw const FormatException(
        'The selected file is not a supported image.',
      );
    }
    final oriented = img.bakeOrientation(decoded);
    final cropSize = math.min(oriented.width, oriented.height);
    final cropped = img.copyCrop(
      oriented,
      x: (oriented.width - cropSize) ~/ 2,
      y: (oriented.height - cropSize) ~/ 2,
      width: cropSize,
      height: cropSize,
    );
    final avatar = img.copyResize(
      cropped,
      width: 256,
      height: 256,
      interpolation: img.Interpolation.average,
    );
    final optimizedPhoto = base64Encode(img.encodeJpg(avatar, quality: 82));
    onSave(_readData().copyWith(profilePhotoBase64: optimizedPhoto));
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Profile photo updated.')));
    }
  } on PlatformException catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open the image picker: $error')),
      );
    }
  } on FormatException catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }
}

class _NavigationPanel extends StatelessWidget {
  const _NavigationPanel({
    required this.selected,
    required this.data,
    required this.onSelect,
  });

  final AppSection selected;
  final LocalAppData data;
  final ValueChanged<AppSection> onSelect;

  @override
  Widget build(BuildContext context) => Container(
    width: 248,
    margin: const EdgeInsets.fromLTRB(16, 16, 0, 16),
    decoration: _glassBox(radius: const BorderRadius.all(Radius.circular(24))),
    padding: const EdgeInsets.fromLTRB(14, 22, 14, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Brand(),
        const SizedBox(height: 18),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              for (final section in AppSection.values)
                _NavButton(
                  section: section,
                  selected: selected == section,
                  onPressed: () => onSelect(section),
                ),
            ],
          ),
        ),
        if (MediaQuery.sizeOf(context).height >= 860) ...[
          const SizedBox(height: 10),
          const _ArtSlot(name: 'sidebar_mascot', aspectRatio: 1.6),
        ],
        const SizedBox(height: 10),
        _StreakCard(streak: _currentStreakDays(data, DateTime.now())),
        const SizedBox(height: 10),
        const Center(
          child: Tooltip(
            message: 'Part of the Sagittarix app ecosystem',
            child: Text(
              'SAGITTARIX',
              style: TextStyle(
                color: Color(0x668C88A0),
                fontSize: 9,
                fontWeight: FontWeight.w700,
                letterSpacing: 3,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// The profile card on a phone, where the side panel has no room.
Future<void> _showProfileCard(
  BuildContext context,
  LocalAppData data,
  ValueChanged<LocalAppData> onSave,
) => showDialog<void>(
  context: context,
  builder: (dialogContext) {
    void leave(VoidCallback next) {
      Navigator.pop(dialogContext);
      next();
    }

    return AlertDialog(
      scrollable: true,
      content: SizedBox(
        width: 340,
        child: _ProfileCard(
          data: data,
          onEdit: () =>
              leave(() => _showProfileEditor(context, _readData(), onSave)),
          onChoosePhoto: () =>
              leave(() => _pickProfilePhoto(context, _readData(), onSave)),
          onRemovePhoto: () => leave(
            () => onSave(_readData().copyWith(clearProfilePhoto: true)),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Close'),
        ),
      ],
    );
  },
);

class _ProfilePanel extends StatelessWidget {
  const _ProfilePanel({
    required this.data,
    required this.onEdit,
    required this.onChoosePhoto,
    required this.onRemovePhoto,
  });

  final LocalAppData data;
  final VoidCallback onEdit;
  final VoidCallback onChoosePhoto;
  final VoidCallback onRemovePhoto;

  @override
  Widget build(BuildContext context) => Container(
    width: 300,
    margin: const EdgeInsets.fromLTRB(0, 16, 16, 16),
    alignment: Alignment.topCenter,
    decoration: _glassBox(radius: const BorderRadius.all(Radius.circular(24))),
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: _ProfileCard(
        data: data,
        onEdit: onEdit,
        onChoosePhoto: onChoosePhoto,
        onRemovePhoto: onRemovePhoto,
      ),
    ),
  );
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: Row(
      children: [
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            boxShadow: _glow(.35, 14),
          ),
          child: Image.asset(
            'assets/app/icon.png',
            width: 40,
            height: 40,
            filterQuality: FilterQuality.medium,
          ),
        ),
        const SizedBox(width: 10),
        Flexible(child: _brandText()),
      ],
    ),
  );

  Widget _brandText() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text.rich(
        TextSpan(
          text: 'sagitt',
          children: [
            TextSpan(
              text: '.',
              style: TextStyle(color: _accent),
            ),
            const TextSpan(text: 'puppy'),
          ],
        ),
        maxLines: 1,
        style: const TextStyle(
          color: _ink,
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -.4,
        ),
      ),
      const Text(
        'training companion',
        maxLines: 1,
        style: TextStyle(color: _muted, fontSize: 11),
      ),
    ],
  );
}

class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar({required this.data, this.radius = 30});

  final LocalAppData data;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    width: radius * 2,
    height: radius * 2,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: const Color(0xFF221D33),
      border: Border.all(color: _accent, width: 2),
      boxShadow: _glow(.45, 16),
      image: data.profilePhotoBase64 == null
          ? null
          : DecorationImage(
              image: MemoryImage(base64Decode(data.profilePhotoBase64!)),
              fit: BoxFit.cover,
            ),
    ),
    alignment: Alignment.center,
    child: data.profilePhotoBase64 == null
        ? Text(
            data.profileName.trim().isEmpty
                ? '?'
                : data.profileName.trim().substring(0, 1).toUpperCase(),
            style: TextStyle(
              color: _ink,
              fontSize: radius * .8,
              fontWeight: FontWeight.w800,
            ),
          )
        : null,
  );
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.data,
    required this.onEdit,
    required this.onChoosePhoto,
    required this.onRemovePhoto,
  });

  final LocalAppData data;
  final VoidCallback onEdit;
  final VoidCallback onChoosePhoto;
  final VoidCallback onRemovePhoto;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          const Expanded(
            child: Text(
              'PROFILE',
              style: TextStyle(
                color: _muted,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.6,
              ),
            ),
          ),
          TextButton(onPressed: onEdit, child: const Text('Edit profile')),
        ],
      ),
      const SizedBox(height: 8),
      Center(child: _ProfileAvatar(data: data, radius: 46)),
      const SizedBox(height: 14),
      Center(
        child: Text(
          data.profileName.trim().isEmpty
              ? 'Add your display name'
              : data.profileName,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ),
      const SizedBox(height: 6),
      Center(
        child: _Tag(
          label: data.profileTitle.trim().isEmpty
              ? 'Add your title'
              : data.profileTitle,
        ),
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          Text(
            'Level ${data.level}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const Spacer(),
          Text(
            '${data.xpInLevel} / 500 XP',
            style: const TextStyle(color: _muted, fontSize: 12),
          ),
        ],
      ),
      const SizedBox(height: 8),
      _SegBar(value: data.xpInLevel / 500, height: 8),
      const SizedBox(height: 16),
      Text(
        data.profileAbout.trim().isEmpty
            ? 'Add a short bio about yourself, your interests, or your goals.'
            : data.profileAbout,
        maxLines: 4,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: _muted, fontSize: 13, height: 1.45),
      ),
      if (_pinnedOnCard(data).isNotEmpty) ...[
        const SizedBox(height: 14),
        for (final item in _pinnedOnCard(data))
          _PinnedAchievement(title: item.title),
      ],
      if (data.showVelvetCard) ...[
        const SizedBox(height: 10),
        const _LinkedVelvetCard(),
      ],
      const SizedBox(height: 14),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          _ProfileAction(label: 'Edit card', onPressed: onEdit),
          _ProfileAction(
            label: data.profilePhotoBase64 == null
                ? 'Add photo'
                : 'Change photo',
            onPressed: onChoosePhoto,
          ),
          if (data.profilePhotoBase64 != null)
            _ProfileAction(label: 'Remove photo', onPressed: onRemovePhoto),
        ],
      ),
    ],
  );
}

class _PinnedAchievement extends StatelessWidget {
  const _PinnedAchievement({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        Icon(Icons.emoji_events_rounded, size: 16, color: _pink),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13),
          ),
        ),
      ],
    ),
  );
}

class _ProfileAction extends StatelessWidget {
  const _ProfileAction({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      textStyle: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
      minimumSize: const Size(0, 34),
    ),
    child: Text(label),
  );
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.section,
    required this.selected,
    required this.onPressed,
  });

  final AppSection section;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? _accent : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            boxShadow: selected ? _glow(.45, 22) : null,
          ),
          child: Row(
            children: [
              Icon(
                section.icon,
                size: 18,
                color: selected ? _onColor : const Color(0xFF8C88A0),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  section.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? _onColor : const Color(0xFFC9C4DA),
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              if (_desktopWindow && section.index < 8)
                Text(
                  'Ctrl ${section.index + 1}',
                  style: TextStyle(
                    fontSize: 10,
                    color: selected
                        ? _onColor.withValues(alpha: .7)
                        : const Color(0x668C88A0),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _CompactNavigation extends StatelessWidget {
  const _CompactNavigation({required this.selected, required this.onSelect});

  final AppSection selected;
  final ValueChanged<AppSection> onSelect;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
    padding: const EdgeInsets.all(10),
    decoration: _glassBox(radius: const BorderRadius.all(Radius.circular(18))),
    child: Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final section in AppSection.values)
          ChoiceChip(
            avatar: Icon(section.icon, size: 16),
            label: Text(section.label),
            selected: selected == section,
            onSelected: (_) => onSelect(section),
          ),
      ],
    ),
  );
}

class _SegBar extends StatelessWidget {
  const _SegBar({required this.value, this.height = 16});
  final double value;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    decoration: BoxDecoration(
      color: const Color(0x14FFFFFF),
      borderRadius: BorderRadius.circular(height / 2),
    ),
    alignment: Alignment.centerLeft,
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()),
      duration: _ms(900),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => FractionallySizedBox(
        widthFactor: v,
        child: Container(
          decoration: BoxDecoration(
            color: _accent,
            borderRadius: BorderRadius.circular(height / 2),
            boxShadow: _glow(.55, 10),
          ),
        ),
      ),
    ),
  );
}

class _StreakCard extends StatelessWidget {
  const _StreakCard({required this.streak});

  final int streak;

  @override
  Widget build(BuildContext context) => Container(
    decoration: _glassBox(radius: const BorderRadius.all(Radius.circular(16))),
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'DAILY STREAK',
          style: TextStyle(
            color: _muted,
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.4,
          ),
        ),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '$streak',
              style: TextStyle(
                color: _accent,
                fontSize: 30,
                fontWeight: FontWeight.w800,
                height: 1,
              ),
            ),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'days strong',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: _muted),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _SegBar(value: (streak % 7) / 7, height: 8),
      ],
    ),
  );
}

class _GameTaskbar extends StatelessWidget {
  const _GameTaskbar({
    required this.data,
    required this.section,
    required this.onStopSession,
  });

  final LocalAppData data;
  final AppSection section;
  final VoidCallback onStopSession;

  @override
  Widget build(BuildContext context) {
    final activeSession = data.activeSession != null;
    return Container(
      color: _bg,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: _glassBox(
          radius: const BorderRadius.all(Radius.circular(18)),
        ),
        // One fixed-height line: huge system fonts do not fit in it.
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.1,
          child: Row(
            children: [
              _TaskbarPill(label: 'LV ${data.level}'),
              if (MediaQuery.sizeOf(context).width > 520) ...[
                const SizedBox(width: 10),
                SizedBox(
                  width: 120,
                  child: _SegBar(value: data.xpInLevel / 500, height: 8),
                ),
              ],
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  activeSession ? 'Session active' : '${section.label} · ready',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (activeSession) ...[
                const SizedBox(width: 10),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * .4,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFFF6B81),
                        foregroundColor: _onColor,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        minimumSize: const Size(0, 36),
                      ),
                      onPressed: onStopSession,
                      child: const Text('END SESSION'),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TaskbarPill extends StatelessWidget {
  const _TaskbarPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: _accent.withValues(alpha: .15),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: _accent.withValues(alpha: .5)),
    ),
    child: Text(
      label,
      style: TextStyle(
        color: _pink,
        fontSize: 11,
        fontWeight: FontWeight.w800,
        letterSpacing: .6,
      ),
    ),
  );
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.section,
    required this.data,
    required this.compact,
    required this.onMenu,
    required this.onProfile,
  });

  final AppSection section;
  final LocalAppData data;
  final bool compact;
  final VoidCallback onMenu;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 68,
    child: Padding(
      padding: EdgeInsets.fromLTRB(compact ? 12 : 28, 12, compact ? 8 : 28, 0),
      // One fixed-height line: huge system fonts do not fit in it.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.1,
        child: Row(
          children: [
            if (compact) ...[
              TextButton(
                onPressed: onMenu,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 44),
                ),
                child: const Text('SECTIONS'),
              ),
              const SizedBox(width: 4),
            ],
            Expanded(
              child: _WindowDragArea(
                child: Align(
                  alignment: Alignment.centerLeft,
                  // Long names shrink a little instead of losing letters.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      section.label,
                      maxLines: 1,
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            if (!compact) ...[
              _StatPill(label: '${data.xp} XP'),
              const SizedBox(width: 8),
            ],
            // On the narrowest screens the bottom bar still shows the level.
            if (MediaQuery.sizeOf(context).width >= 360)
              _StatPill(label: 'LEVEL ${data.level}'),
            if (compact)
              TextButton(
                onPressed: onProfile,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 44),
                ),
                child: const Text('PROFILE'),
              ),
            if (_desktopWindow) ...[
              const SizedBox(width: 12),
              const _WindowControls(),
            ],
          ],
        ),
      ),
    ),
  );
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: _accent.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: _accent.withValues(alpha: .45)),
    ),
    child: Text(
      label,
      style: const TextStyle(
        color: _ink,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _SectionContent extends StatelessWidget {
  const _SectionContent({
    required this.section,
    required this.data,
    required this.saving,
    required this.compact,
    required this.onSave,
    required this.onNavigate,
    required this.onNotify,
  });

  final AppSection section;
  final LocalAppData data;
  final bool saving;
  final bool compact;
  final Future<bool> Function(LocalAppData) onSave;
  final ValueChanged<AppSection> onNavigate;
  final ValueChanged<String> onNotify;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 2100),
      child: AnimatedSwitcher(
        duration: _ms(280),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, .015),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        child: ListView(
          key: ValueKey(section),
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 36),
          children: [
            if (saving) const _SegBar(value: .5, height: 6),
            if (section == AppSection.home || section == AppSection.lockedUp)
              _DomInboxSlot(data: data, onNotify: onNotify),
            if (section == AppSection.home)
              _HomeView(
                data: data,
                saving: saving,
                onSave: onSave,
                onNavigate: onNavigate,
                onNotify: onNotify,
              )
            else ...[
              _SectionBanner(section: section),
              switch (section) {
                AppSection.home => const SizedBox.shrink(),
                AppSection.library => LibraryView(
                  data: _librarySettings(data),
                  onSave: (library) =>
                      onSave(_withLibrarySettings(_readData(), library)),
                  onNotify: onNotify,
                ),
                AppSection.tasks => _ContentLibrary(
                  data: data,
                  onSave: onSave,
                  onNotify: onNotify,
                ),
                AppSection.progress => _ProgressView(
                  data: data,
                  onSave: onSave,
                  onNotify: onNotify,
                ),
                AppSection.achievements => _AchievementsView(
                  data: data,
                  onSave: onSave,
                ),
                AppSection.academy => _AcademyView(
                  data: data,
                  onSave: onSave,
                  onNotify: onNotify,
                ),
                AppSection.lockedUp => _SessionsView(
                  data: data,
                  onSave: onSave,
                  onNotify: onNotify,
                ),
                AppSection.settings => _SettingsView(
                  data: data,
                  onSave: onSave,
                  onNotify: onNotify,
                ),
              },
            ],
          ],
        ),
      ),
    ),
  );
}

class _HomeView extends StatelessWidget {
  const _HomeView({
    required this.data,
    required this.saving,
    required this.onSave,
    required this.onNavigate,
    required this.onNotify,
  });

  final LocalAppData data;
  final bool saving;
  final Future<bool> Function(LocalAppData) onSave;
  final ValueChanged<AppSection> onNavigate;
  final ValueChanged<String> onNotify;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final phrase = _currentPhrase(data, now);
    final current = _assignedTask(data);
    final serviceDay = _serviceDayStart(now, data.serviceDayStartHour);
    final completedToday = _completedOnServiceDay(data, serviceDay);
    final streak = _currentStreakDays(data, now);
    final weekDone = _currentWeekCompletions(data, now);
    final session = data.activeSession;
    final name = data.profileName.trim();
    final greeting = now.hour < 5
        ? 'Good night'
        : now.hour < 12
        ? 'Good morning'
        : now.hour < 18
        ? 'Good afternoon'
        : 'Good evening';
    final subline = [
      if (data.profileTitle.trim().isNotEmpty) data.profileTitle.trim(),
      '$completedToday of ${data.dailyGoal} daily tasks done',
      if (current != null)
        'task running'
      else if (data.nextTaskAt != null)
        'next task at ${_formatDate(data.nextTaskAt!).substring(11)}',
    ].join(' · ');
    final weekMet = [
      for (var i = 6; i >= 0; i--)
        _completedOnServiceDay(data, _addDays(serviceDay, -i)) >=
            data.dailyGoal,
    ];
    final sa = data.sissyAcademy;
    final games = [
      (
        'card_tasks',
        'Task roulette',
        'DAILY',
        'Spin for a task from your own library. Beat the timer for XP.',
        AppSection.tasks,
      ),
      (
        'card_phrases',
        'Dirty Talk',
        '${data.phrases.length} PHRASES',
        'Your own phrases, one at a time, gated by level.',
        AppSection.tasks,
      ),
      (
        'card_trophies',
        'Slut Trophies',
        '${data.unlockedAchievementIds.length}/${allAchievements.length}',
        'Badges for what you have done. Mark them and show them off.',
        AppSection.achievements,
      ),
      (
        'card_academy',
        'Sissy Academy',
        sa == null ? 'STUDY' : '${sa.completedClasses}/${sa.classes.length}',
        'Your courses and the progress imported from your save.',
        AppSection.academy,
      ),
      (
        'card_chastity',
        'Chastity log',
        session == null ? 'OPEN' : 'LOCKED',
        session == null
            ? 'Start, end and review manual sessions.'
            : 'Running for ${_formatLock(now.difference(session.startedAt))}.',
        AppSection.lockedUp,
      ),
      (
        'card_progress',
        'Progress & counters',
        'STATS',
        'XP history, streaks, weekly goals and activity charts.',
        AppSection.progress,
      ),
      (
        'card_library',
        'Library',
        'FEED',
        'Scroll your own videos and pictures like a feed.',
        AppSection.library,
      ),
      (
        'card_training',
        'Training',
        '${_trainingStreak(data, now)}D STREAK',
        'Beat, hold, count and edging modes with personal bests.',
        AppSection.academy,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 18.0;
        final width = constraints.maxWidth;
        int cols(double min, int max) =>
            ((width + gap) / (min + gap)).floor().clamp(1, max);
        double tile(int n) => (width - gap * (n - 1)) / n;
        final statCols = cols(150, 4);
        final gameCols = cols(250, 4);
        final bottomCols = cols(300, 3);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: width,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: 12,
                runSpacing: 12,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: width),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name.isEmpty ? greeting : '$greeting, $name',
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(fontSize: 30),
                        ),
                        const SizedBox(height: 6),
                        Text(subline, style: const TextStyle(color: _muted)),
                      ],
                    ),
                  ),
                  FilledButton(
                    onPressed: () => onNavigate(AppSection.tasks),
                    child: const Text('+ New task'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: gap),
            _Reveal(
              order: 0,
              child: _HubHero(
                data: data,
                current: current,
                phrase: phrase,
                saving: saving,
                onSave: onSave,
                onNavigate: onNavigate,
                onNotify: onNotify,
              ),
            ),
            if (phrase != null) ...[
              const SizedBox(height: gap),
              _PhraseBanner(
                text: data.neutralMode
                    ? 'A new reminder is ready.'
                    : phrase.text,
                onNext: () {
                  final next = _pickPhrase(
                    _eligiblePhrases(data, DateTime.now()),
                    avoidId: phrase.id,
                  );
                  if (next != null) {
                    onSave(data.copyWith(currentPhraseId: next.id));
                  }
                },
              ),
            ],
            const SizedBox(height: gap),
            _EqualRows(
              columns: statCols,
              gap: gap,
              children: [
                for (final (i, stat) in [
                  _HubStat(
                    icon: Icons.military_tech_rounded,
                    label: 'Level',
                    value: '${data.level}',
                    sub:
                        '${500 - data.xpInLevel} XP to level ${data.level + 1}',
                    child: _SegBar(value: data.xpInLevel / 500, height: 8),
                  ),
                  _HubStat(
                    icon: Icons.local_fire_department_rounded,
                    label: 'Streak',
                    value: '$streak ${streak == 1 ? 'day' : 'days'}',
                    sub: 'last 7 days',
                    child: _WeekDots(met: weekMet),
                  ),
                  _HubStat(
                    icon: Icons.task_alt_rounded,
                    label: 'Tasks today',
                    value: '$completedToday / ${data.dailyGoal}',
                    sub: 'this week: $weekDone / ${data.weeklyGoal}',
                    child: _SegBar(
                      value: completedToday / data.dailyGoal,
                      height: 8,
                    ),
                  ),
                  _HubStat(
                    icon: Icons.lock_rounded,
                    label: 'Locked',
                    value: session == null
                        ? 'Not locked'
                        : _formatLock(now.difference(session.startedAt)),
                    sub: session == null
                        ? 'no active session'
                        : 'since ${_formatDate(session.startedAt)}',
                  ),
                ].indexed)
                  _Reveal(order: 1 + i, child: stat),
              ],
            ),
            const SizedBox(height: gap * 1.6),
            Text(
              "Let's play",
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final (i, game) in games.indexed)
                  SizedBox(
                    width: tile(gameCols),
                    child: _Reveal(
                      order: 5 + i,
                      child: _GameCard(
                        art: game.$1,
                        title: game.$2,
                        tag: game.$3,
                        description: game.$4,
                        onTap: () => onNavigate(game.$5),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: gap * 1.6),
            _Reveal(
              order: 11,
              child: Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  SizedBox(
                    width: tile(bottomCols),
                    child: _HubCard(
                      title: 'Daily quests',
                      child: Column(
                        children: [
                          _QuestRow(
                            label:
                                'Complete ${data.dailyGoal} task${data.dailyGoal == 1 ? '' : 's'} today',
                            value: completedToday / data.dailyGoal,
                            trailing: '$completedToday/${data.dailyGoal}',
                          ),
                          _QuestRow(
                            label: 'Weekly goal',
                            value: weekDone / data.weeklyGoal,
                            trailing: '$weekDone/${data.weeklyGoal}',
                          ),
                          _QuestRow(
                            label: 'Keep the streak alive',
                            value: completedToday >= data.dailyGoal ? 1 : 0,
                            trailing: '$streak d',
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(
                    width: tile(bottomCols),
                    child: _HubCard(
                      title: 'Daily counters',
                      child: Column(
                        children: [
                          _CounterRow(
                            label: 'Leaked',
                            value: data.leakedCount,
                            onIncrement: () {
                              final today = _normalizeForServiceDay(
                                data,
                                DateTime.now(),
                              );
                              onSave(
                                today.copyWith(
                                  leakedCount: today.leakedCount + 1,
                                ),
                              );
                            },
                          ),
                          _CounterRow(
                            label: 'Cock Mind',
                            value: data.cockMindCount,
                            onIncrement: () {
                              final today = _normalizeForServiceDay(
                                data,
                                DateTime.now(),
                              );
                              onSave(
                                today.copyWith(
                                  cockMindCount: today.cockMindCount + 1,
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(
                    width: tile(bottomCols),
                    child: _HubCard(
                      title: 'Sissy Academy',
                      trailing: sa == null
                          ? null
                          : const _Tag(label: 'Imported'),
                      child: sa == null
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Import your Sissy Academy save to see your '
                                  'degrees, classes and Locktober progress here.',
                                  style: TextStyle(color: _muted),
                                ),
                                const SizedBox(height: 14),
                                OutlinedButton(
                                  onPressed: () =>
                                      onNavigate(AppSection.academy),
                                  child: const Text('Open Academy'),
                                ),
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    _MiniStat(
                                      value: '${sa.degrees.length}',
                                      label: 'degrees',
                                    ),
                                    _MiniStat(
                                      value:
                                          '${sa.completedClasses}/${sa.classes.length}',
                                      label: 'classes',
                                    ),
                                    _MiniStat(
                                      value: _formatCredits(sa.credits),
                                      label: 'credits',
                                    ),
                                  ],
                                ),
                                if (sa.locktoberDays > 0) ...[
                                  const SizedBox(height: 14),
                                  Text(
                                    'Locktober · day ${sa.locktoberCheckIns} of ${sa.locktoberDays}',
                                    style: const TextStyle(
                                      color: _muted,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 4,
                                    runSpacing: 4,
                                    children: [
                                      for (var i = 0; i < sa.locktoberDays; i++)
                                        Container(
                                          width: 14,
                                          height: 14,
                                          decoration: BoxDecoration(
                                            color: i < sa.locktoberCheckIns
                                                ? _accent
                                                : const Color(0x12FFFFFF),
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                            boxShadow: i < sa.locktoberCheckIns
                                                ? _glow(.5, 8)
                                                : null,
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ContentLibrary extends StatefulWidget {
  const _ContentLibrary({
    required this.data,
    required this.onSave,
    required this.onNotify,
  });

  final LocalAppData data;
  final ValueChanged<LocalAppData> onSave;
  final ValueChanged<String> onNotify;

  @override
  State<_ContentLibrary> createState() => _ContentLibraryState();
}

class _ContentLibraryState extends State<_ContentLibrary> {
  String tab = 'Tasks';

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _PillTabs<String>(
        value: tab,
        options: const {
          'Tasks': 'Tasks',
          'Dirty Talk': 'Dirty Talk',
          'Shop': 'Shop',
          'Rewards & Punishments': 'Rewards & Punishments',
        },
        onChanged: (name) => setState(() => tab = name),
      ),
      const SizedBox(height: 20),
      if (tab == 'Tasks')
        _TasksView(
          data: widget.data,
          onSave: widget.onSave,
          onNotify: widget.onNotify,
        )
      else if (tab == 'Dirty Talk')
        _PhrasesView(
          data: widget.data,
          onSave: widget.onSave,
          onNotify: widget.onNotify,
        )
      else if (tab == 'Shop')
        _ShopView(
          data: widget.data,
          onSave: widget.onSave,
          onNotify: widget.onNotify,
        )
      else
        _RewardsView(
          data: widget.data,
          onSave: widget.onSave,
          onNotify: widget.onNotify,
        ),
    ],
  );
}

class _TasksView extends StatelessWidget {
  const _TasksView({
    required this.data,
    required this.onSave,
    required this.onNotify,
  });

  final LocalAppData data;
  final ValueChanged<LocalAppData> onSave;
  final ValueChanged<String> onNotify;

  Widget _taskTile(BuildContext context, TaskItem task) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: _Surface(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final status = _Tag(label: task.enabled ? 'ENABLED' : 'DISABLED');
          final text = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(task.title, style: Theme.of(context).textTheme.titleMedium),
              if (task.description.isNotEmpty)
                Text(
                  task.description,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              if (task.safety.isNotEmpty) _SafetyNote(task.safety),
              const SizedBox(height: 8),
              Wrap(
                spacing: 7,
                runSpacing: 6,
                children: [
                  _Tag(label: task.category),
                  _Tag(label: 'Intensity ${task.intensity}'),
                  _Tag(label: 'Level ${task.minimumLevel}+'),
                  _Tag(label: '${task.xp} XP'),
                  _Tag(label: 'Weight ${_formatWeight(task.weight)}'),
                  if (task.cooldownHours > 0)
                    _Tag(label: '${task.cooldownHours}h cooldown'),
                  if (task.dailyLimit > 0)
                    _Tag(label: 'Up to ${task.dailyLimit}/day'),
                  if (task.scheduled) _Tag(label: _scheduleLabel(task)),
                  if (task.proof == 'photo') const _Tag(label: 'Photo proof'),
                  if (task.proof == 'timer')
                    _Tag(label: 'Min ${task.proofMinutes} min'),
                  if (task.nextTaskId.isNotEmpty) const _Tag(label: 'Chain'),
                  if (task.toyPattern.isNotEmpty) const _Tag(label: 'Toy'),
                ],
              ),
            ],
          );
          final actions = PopupMenuButton<String>(
            tooltip: 'Task actions',
            child: const Padding(
              padding: EdgeInsets.all(8),
              child: Text('ACTIONS'),
            ),
            onSelected: (value) {
              if (value == 'toggle') {
                _replaceTask(task.copyWith(enabled: !task.enabled), onSave);
              } else if (value == 'edit') {
                _showTaskEditor(
                  context,
                  data: data,
                  onSave: onSave,
                  existing: task,
                );
              } else if (value == 'duplicate') {
                onSave(
                  data.copyWith(tasks: [...data.tasks, _duplicateTask(task)]),
                );
                onNotify('Task duplicated.');
              } else if (value == 'delete') {
                _confirmDeleteTask(context, data, task, onSave);
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'toggle',
                child: Text(task.enabled ? 'Disable' : 'Enable'),
              ),
              const PopupMenuItem(value: 'edit', child: Text('Edit')),
              const PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
              const PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          );
          // The text gets the whole width of a narrow card.
          if (constraints.maxWidth < 440) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(child: status),
                    actions,
                  ],
                ),
                text,
              ],
            );
          }
          return Row(
            children: [
              status,
              const SizedBox(width: 10),
              Expanded(child: text),
              actions,
            ],
          );
        },
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _PageIntro(
        eyebrow: 'SISSY TRAINING LIBRARY',
        title: 'Sissy Training & Challenges',
        description: 'Create, edit, duplicate, import, enable, or disable your own training tasks. Completion earns XP; skipping costs the task\'s XP penalty.',
        action: FilledButton(
          onPressed: () => _showTaskEditor(context, data: data, onSave: onSave),
          child: const Text('Create sissy task'),
        ),
      ),
      const SizedBox(height: 20),
      _Surface(
        child: LayoutBuilder(
          builder: (context, constraints) {
            const description = Text(
              'Import a JSON task list from a file. New tasks are added; tasks with the same title can be updated in place.',
            );
            final action = OutlinedButton(
              onPressed: () =>
                  _showImportDialog(context, data, onSave, onNotify),
              child: const Text('Import sissy task JSON'),
            );
            if (constraints.maxWidth < 400) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [description, const SizedBox(height: 12), action],
              );
            }
            return Row(
              children: [
                const Expanded(child: description),
                action,
              ],
            );
          },
        ),
      ),
      const SizedBox(height: 14),
      if (data.tasks.isEmpty)
        _Surface(
          child: _EmptyState(
            title: 'No sissy tasks yet',
            message: 'No sample tasks are included. Add training tasks that fit your own goals.',
            actionLabel: 'Create your first sissy task',
            onAction: () =>
                _showTaskEditor(context, data: data, onSave: onSave),
          ),
        )
      else
        _TaskLibraryList(
          data: data,
          onSave: onSave,
          itemBuilder: (task) => _taskTile(context, task),
        ),
    ],
  );
}

class _ProgressView extends StatelessWidget {
  const _ProgressView({
    required this.data,
    required this.onSave,
    required this.onNotify,
  });

  final LocalAppData data;
  final ValueChanged<LocalAppData> onSave;
  final ValueChanged<String> onNotify;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final doneToday = _completedOnServiceDay(
      data,
      _serviceDayStart(now, data.serviceDayStartHour),
    );
    final streak = _currentStreakDays(data, now);
    final weeklyStreak = _currentWeeklyStreak(data, now);
    final weekCompletions = _currentWeekCompletions(data, now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _PageIntro(
          eyebrow: 'SLUT ACTIVITY RECORD',
          title: 'Sissy Tasks, XP, Counters & Streaks',
          description: 'Review completed and skipped sissy tasks, XP, levels, daily and weekly goals, slut counters, activity history, and the optional manual timer.',
        ),
        const SizedBox(height: 20),
        _FillWrap(
          gap: 14,
          children: [
            _MetricCard(label: 'TOTAL XP', value: '${data.xp}'),
            _MetricCard(label: 'COMPLETED', value: '${data.completedTasks}'),
            _MetricCard(label: 'SKIPPED', value: '${data.skippedTasks}'),
            _MetricCard(
              label: 'DAILY STREAK',
              value: '$streak ${streak == 1 ? 'day' : 'days'}',
            ),
            _MetricCard(
              label: 'WEEKLY STREAK',
              value: '$weeklyStreak ${weeklyStreak == 1 ? 'week' : 'weeks'}',
            ),
          ],
        ),
        const SizedBox(height: 14),
        _PanelPair(
          left: _Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your goals',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
                Text('Today: $doneToday / ${data.dailyGoal} completed tasks'),
                const SizedBox(height: 6),
                _SegBar(
                  value: (data.dailyGoal == 0 ? 0 : doneToday / data.dailyGoal)
                      .clamp(0, 1)
                      .toDouble(),
                ),
                const SizedBox(height: 12),
                Text(
                  'This week: $weekCompletions / ${data.weeklyGoal} completed tasks',
                ),
                const SizedBox(height: 6),
                _SegBar(
                  value:
                      (data.weeklyGoal == 0
                              ? 0
                              : weekCompletions / data.weeklyGoal)
                          .clamp(0, 1)
                          .toDouble(),
                ),
              ],
            ),
          ),
          right: _Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Daily slut counters',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
                Text('Leaked: ${data.leakedCount}'),
                Text('Cock Mind: ${data.cockMindCount}'),
                const SizedBox(height: 6),
                Text(
                  'Counts follow the service-day boundary configured in Settings.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        _PanelPair(
          left: _Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Level ${data.level}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                _SegBar(value: data.xpInLevel / 500, height: 20),
                const SizedBox(height: 8),
                Text('${data.xpInLevel} / 500 XP to next level'),
              ],
            ),
          ),
          right: _TimeTrackerCard(
            data: data,
            onSave: onSave,
            onNotify: onNotify,
          ),
        ),
        const SizedBox(height: 14),
        _ActivitySummary(data: data),
        const SizedBox(height: 14),
        _ChallengesCard(data: data, onSave: onSave),
        const SizedBox(height: 14),
        ActivityHeatmap(
          activity: _activityDays(data),
          frozenDays: data.frozenDays.toSet(),
          caption: 'tasks and training runs per day',
        ),
        const SizedBox(height: 14),
        _TrendsCard(data: data),
        const SizedBox(height: 14),
        _HistoryCard(data: data),
      ],
    );
  }
}

class _TimeTrackerCard extends StatefulWidget {
  const _TimeTrackerCard({
    required this.data,
    required this.onSave,
    required this.onNotify,
  });

  final LocalAppData data;
  final ValueChanged<LocalAppData> onSave;
  final ValueChanged<String> onNotify;

  @override
  State<_TimeTrackerCard> createState() => _TimeTrackerCardState();
}

class _TimeTrackerCardState extends State<_TimeTrackerCard> {
  Timer? _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final startedAt = widget.data.timeTrackerStartedAt;
    final lastClaimAt = widget.data.timeTrackerLastClaimAt ?? startedAt ?? _now;
    final completedIntervals =
        _now.difference(lastClaimAt).inMinutes.clamp(0, 1000000) ~/
        widget.data.timeTrackerIntervalMinutes;
    final awardedToday = widget.data.timeAwards
        .where(
          (award) =>
              _serviceDayKey(
                award.awardedAt,
                widget.data.serviceDayStartHour,
              ) ==
              _serviceDayKey(_now, widget.data.serviceDayStartHour),
        )
        .fold<int>(0, (total, award) => total + award.xpAwarded);
    final remainingToday = widget.data.timeTrackerDailyXpCap == 0
        ? completedIntervals * widget.data.timeTrackerXpPerInterval
        : (widget.data.timeTrackerDailyXpCap - awardedToday).clamp(0, 1 << 30);
    final claimableXp = min(
      completedIntervals * widget.data.timeTrackerXpPerInterval,
      remainingToday,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Optional time tracker',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                'Manual session timer only. Task duration is never measured.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              if (startedAt == null)
                const Text('No time-tracking session is active.')
              else ...[
                Text(
                  'Session elapsed: ${_formatDuration(_now.difference(startedAt))}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  '$completedIntervals complete interval(s) ready · $claimableXp XP available',
                ),
              ],
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  if (startedAt == null)
                    FilledButton(
                      onPressed: () {
                        final now = DateTime.now();
                        widget.onSave(
                          widget.data.copyWith(
                            timeTrackerStartedAt: now,
                            timeTrackerLastClaimAt: now,
                          ),
                        );
                        widget.onNotify('Time-tracking session started.');
                      },
                      child: const Text('Start manual tracker'),
                    )
                  else ...[
                    OutlinedButton(
                      onPressed: () => _claimTimeTracker(
                        widget.data,
                        widget.onSave,
                        widget.onNotify,
                      ),
                      child: Text(
                        claimableXp > 0
                            ? 'Claim $claimableXp XP'
                            : 'No complete interval',
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        // XP that is ready is not lost by stopping.
                        if (claimableXp > 0) {
                          _claimTimeTracker(
                            widget.data,
                            widget.onSave,
                            widget.onNotify,
                          );
                        } else {
                          widget.onNotify('Time-tracking session stopped.');
                        }
                        widget.onSave(
                          _readData().copyWith(clearTimeTracker: true),
                        );
                      },
                      child: const Text('Stop tracker'),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '${widget.data.timeTrackerIntervalMinutes} min per interval · '
                '${widget.data.timeTrackerXpPerInterval} XP per interval · '
                '${widget.data.timeTrackerDailyXpCap == 0 ? 'No daily cap' : '$awardedToday / ${widget.data.timeTrackerDailyXpCap} XP today'}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

void _claimTimeTracker(
  LocalAppData data,
  ValueChanged<LocalAppData> onSave,
  ValueChanged<String> onNotify,
) {
  final startedAt = data.timeTrackerStartedAt;
  if (startedAt == null) return;
  final now = DateTime.now();
  final lastClaimAt = data.timeTrackerLastClaimAt ?? startedAt;
  final interval = Duration(minutes: data.timeTrackerIntervalMinutes);
  final intervals = now.difference(lastClaimAt).inMinutes ~/ interval.inMinutes;
  if (intervals <= 0) {
    onNotify('No complete time interval is ready to claim.');
    return;
  }
  final awardedToday = data.timeAwards
      .where(
        (award) =>
            _serviceDayKey(award.awardedAt, data.serviceDayStartHour) ==
            _serviceDayKey(now, data.serviceDayStartHour),
      )
      .fold<int>(0, (total, award) => total + award.xpAwarded);
  final requestedXp = intervals * data.timeTrackerXpPerInterval;
  final remaining = data.timeTrackerDailyXpCap == 0
      ? requestedXp
      : (data.timeTrackerDailyXpCap - awardedToday).clamp(0, 1 << 30);
  final xp = min(requestedXp, remaining);
  final nextClaimAt = lastClaimAt.add(interval * intervals);
  onSave(
    data.copyWith(
      xp: data.xp + xp,
      timeTrackerLastClaimAt: nextClaimAt,
      timeAwards: [
        ...data.timeAwards,
        TimeTrackerAward(
          awardedAt: now,
          xpAwarded: xp,
          completedIntervals: intervals,
        ),
      ],
    ),
  );
  onNotify(
    xp > 0
        ? 'Time tracker · +$xp XP for $intervals completed interval(s).'
        : '$intervals interval(s) recorded; the daily XP cap has been reached.',
  );
}

class _ActivitySummary extends StatelessWidget {
  const _ActivitySummary({required this.data});

  final LocalAppData data;

  @override
  Widget build(BuildContext context) {
    final currentWeek = _weekStart(DateTime.now(), data);
    final weeks = List.generate(
      12,
      (index) => _addDays(currentWeek, (index - 11) * DateTime.daysPerWeek),
    );
    final weeklyRecords = weeks
        .map((week) => _completedInWeek(week, data))
        .toList();
    final maxTasks = weeklyRecords.fold<int>(
      1,
      (maximum, records) => max(maximum, records.length),
    );
    final categories = <String, int>{};
    for (final record in data.history.where(
      (record) => record.outcome == TaskOutcome.completed,
    )) {
      categories.update(
        record.category,
        (count) => count + 1,
        ifAbsent: () => 1,
      );
    }
    final topCategories = categories.entries.toList()
      ..sort((first, second) => second.value.compareTo(first.value));

    return _Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Activity · 12 weeks',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 122,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var index = 0; index < weeks.length; index++)
                  Expanded(
                    child: Tooltip(
                      message:
                          '${_formatShortDate(weeks[index])}: ${weeklyRecords[index].length} completed',
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '${weeklyRecords[index].length}',
                                maxLines: 1,
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Container(
                              width: double.infinity,
                              height: math.max(
                                6,
                                62 * weeklyRecords[index].length / maxTasks,
                              ),
                              decoration: BoxDecoration(
                                color: weeklyRecords[index].isEmpty
                                    ? const Color(0x14FFFFFF)
                                    : _accent,
                                borderRadius: BorderRadius.circular(6),
                                boxShadow: weeklyRecords[index].isEmpty
                                    ? null
                                    : _glow(.45, 12),
                              ),
                            ),
                            const SizedBox(height: 5),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              // One width for all, so all shrink alike.
                              child: SizedBox(
                                width: MediaQuery.textScalerOf(context)
                                    .scale(32),
                                child: Text(
                                  '${weeks[index].month}/${weeks[index].day}',
                                  maxLines: 1,
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 28),
          Text(
            'Task categories',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          if (topCategories.isEmpty)
            const Text('Completed task categories will appear here.')
          else
            for (final entry in topCategories.take(5))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Expanded(child: Text(entry.key)),
                    Text('${entry.value} completed'),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _AchievementsView extends StatefulWidget {
  const _AchievementsView({required this.data, required this.onSave});

  final LocalAppData data;
  final ValueChanged<LocalAppData> onSave;

  @override
  State<_AchievementsView> createState() => _AchievementsViewState();
}

class _AchievementsViewState extends State<_AchievementsView> {
  String _filter = 'All';
  String _category = 'All';

  @override
  Widget build(BuildContext context) {
    final unlocked = widget.data.unlockedAchievementIds.toSet();
    final categories = {
      'All',
      ...allAchievements.map((item) => item.category),
    }.toList()..sort();
    final unlockedCount = allAchievements
        .where((item) => unlocked.contains(item.id))
        .length;
    final visible = allAchievements
        .where((item) {
          final isUnlocked = unlocked.contains(item.id);
          return _filter == 'All' ||
              (_filter == 'Unlocked' && isUnlocked) ||
              (_filter == 'Locked' && !isUnlocked);
        })
        .where((item) => _category == 'All' || item.category == _category);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _PageIntro(
          eyebrow: 'SLUT TROPHY CATALOG',
          title: 'Sissy Training & Cage Trophies',
          description:
              'Milestones marked AUTO unlock by themselves; mark the rest '
              'yourself when you have earned them.',
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: _glassBox(),
          child: Row(
            children: [
              Icon(Icons.emoji_events_rounded, color: _pink),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  '$unlockedCount / ${allAchievements.length} unlocked',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _SegBar(
                  value: unlockedCount / allAchievements.length,
                  height: 8,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 16,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _PillTabs<String>(
              value: _filter,
              options: const {
                'All': 'All',
                'Unlocked': 'Unlocked',
                'Locked': 'Locked',
              },
              onChanged: (value) => setState(() => _filter = value),
            ),
            _GlassDropdown<String>(
              value: _category,
              items: {for (final category in categories) category: category},
              onChanged: (value) => setState(() => _category = value),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (visible.isEmpty)
          const _Surface(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No achievements match these filters.'),
            ),
          )
        else
          for (final item in visible)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _Surface(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final narrow = constraints.maxWidth < 360;
                    final state = unlocked.contains(item.id)
                        ? 'UNLOCKED'
                        : 'LOCKED';
                    final unlock = Switch(
                      value: unlocked.contains(item.id),
                      onChanged: (value) {
                        final next = {...unlocked};
                        if (value) {
                          next.add(item.id);
                        } else {
                          next.remove(item.id);
                        }
                        widget.onSave(
                          widget.data.copyWith(
                            unlockedAchievementIds: next.toList(),
                          ),
                        );
                      },
                    );
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: _TrophyArt(
                        category: item.category,
                        unlocked: unlocked.contains(item.id),
                        icon: item.icon,
                      ),
                      title: Row(
                        children: [
                          Flexible(child: Text(item.title)),
                          if (item.tracked) ...[
                            const SizedBox(width: 8),
                            const _Tag(label: 'Auto'),
                          ],
                        ],
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${item.category} · ${item.description}'
                            '${narrow ? '' : '\n$state'}',
                            maxLines: narrow ? null : 3,
                            overflow: narrow ? null : TextOverflow.ellipsis,
                          ),
                          if (narrow)
                            Row(
                              children: [
                                Expanded(child: Text(state)),
                                unlock,
                              ],
                            ),
                        ],
                      ),
                      trailing: narrow ? null : unlock,
                    );
                  },
                ),
              ),
            ),
      ],
    );
  }
}

class _PhrasesView extends StatefulWidget {
  const _PhrasesView({
    required this.data,
    required this.onSave,
    required this.onNotify,
  });

  final LocalAppData data;
  final ValueChanged<LocalAppData> onSave;
  final ValueChanged<String> onNotify;

  @override
  State<_PhrasesView> createState() => _PhrasesViewState();
}

class _PhrasesViewState extends State<_PhrasesView> {
  String _query = '';
  String _category = 'All';

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final onSave = widget.onSave;
    final onNotify = widget.onNotify;
    final counts = <String, int>{};
    for (final phrase in data.phrases) {
      counts[phrase.category] = (counts[phrase.category] ?? 0) + 1;
    }
    final categories = counts.keys.toList()..sort();
    final category = categories.contains(_category) ? _category : 'All';
    final query = _query.trim().toLowerCase();
    final visible = [
      for (final phrase in data.phrases)
        if ((category == 'All' || phrase.category == category) &&
            (query.isEmpty || phrase.text.toLowerCase().contains(query)))
          phrase,
    ];
    final now = DateTime.now();
    final eligible = _eligiblePhrases(data, now).length;

    void replace(UserPhrase phrase) => onSave(
      data.copyWith(
        phrases: [
          for (final item in data.phrases) item.id == phrase.id ? phrase : item,
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _PageIntro(
          eyebrow: 'YOUR OWN SISSY TRIGGERS',
          title: 'Dirty Talk & Reminders',
          description:
              'Write, import and export your own phrases. They rotate in the '
              'dashboard banner and, if you turn on reminders, arrive as '
              'notifications on your schedule.',
          action: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: () => _showPhraseEditor(context, data, onSave),
                child: const Text('Write dirty phrase'),
              ),
              OutlinedButton(
                onPressed: () =>
                    _showPhraseJsonDialog(context, data, onSave, onNotify),
                child: const Text('Import phrases'),
              ),
              OutlinedButton(
                onPressed: () =>
                    _showPhraseExportDialog(context, data, onNotify),
                child: const Text('Export phrases'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: _glassBox(),
          child: Row(
            children: [
              Icon(
                data.phraseNotifications
                    ? Icons.notifications_active_rounded
                    : Icons.notifications_off_rounded,
                color: _pink,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  data.phraseNotifications
                      ? 'Reminders on · ${data.phraseActiveStartHour}:00–'
                            '${data.phraseActiveEndHour}:00, up to '
                            '${data.phraseMaxPerHour}/hour, at least '
                            '${data.phraseMinIntervalMinutes} min apart. '
                            '$eligible phrase(s) eligible right now.'
                      : 'Reminders are off. Turn them on in Slut Settings → '
                            'Phrase reminders. $eligible phrase(s) can show '
                            'in the dashboard banner right now.',
                  style: const TextStyle(color: _muted),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (data.phrases.isEmpty)
          _Surface(
            child: _EmptyState(
              title: 'No dirty phrases yet',
              message:
                  'Your dirty phrases are user-written. Nothing is preloaded.',
              actionLabel: 'Write a dirty phrase',
              onAction: () => _showPhraseEditor(context, data, onSave),
            ),
          )
        else ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: _glassBox(),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: _fieldWidth(context, 280),
                  child: TextField(
                    onChanged: (value) => setState(() => _query = value),
                    decoration: const InputDecoration(
                      hintText: 'Search phrases…',
                      prefixIcon: Icon(Icons.search_rounded, color: _muted),
                      isDense: true,
                    ),
                  ),
                ),
                _GlassDropdown<String>(
                  value: category,
                  items: {
                    'All': 'All categories (${data.phrases.length})',
                    for (final name in categories)
                      name: '$name (${counts[name]})',
                  },
                  onChanged: (value) => setState(() => _category = value),
                ),
                Text(
                  '${visible.length} shown',
                  style: const TextStyle(color: _muted, fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (final phrase in visible)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _Surface(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            phrase.text,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _Tag(label: phrase.category),
                              _Tag(label: 'Intensity ${phrase.intensity}'),
                              _Tag(label: 'Level ${phrase.minimumLevel}+'),
                              if (phrase.showInBanner)
                                const _Tag(label: 'Banner'),
                              if (phrase.showInNotification)
                                const _Tag(label: 'Reminder'),
                              if (phrase.id == data.currentPhraseId)
                                const _Tag(label: 'Showing now'),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: phrase.enabled,
                      onChanged: (value) =>
                          replace(phrase.copyWith(enabled: value)),
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'Phrase actions',
                      onSelected: (action) {
                        if (action == 'edit') {
                          _showPhraseEditor(
                            context,
                            data,
                            onSave,
                            existing: phrase,
                          );
                        } else if (action == 'show') {
                          onSave(data.copyWith(currentPhraseId: phrase.id));
                        } else if (action == 'delete') {
                          onSave(
                            data.copyWith(
                              phrases: [
                                for (final item in data.phrases)
                                  if (item.id != phrase.id) item,
                              ],
                            ),
                          );
                          _showUndo('Phrase deleted.', data, onSave);
                        }
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(
                          value: 'show',
                          child: Text('Show in banner now'),
                        ),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _SessionsView extends StatelessWidget {
  const _SessionsView({
    required this.data,
    required this.onSave,
    required this.onNotify,
  });

  final LocalAppData data;
  final ValueChanged<LocalAppData> onSave;
  final ValueChanged<String> onNotify;

  @override
  Widget build(BuildContext context) {
    final active = data.activeSession;
    final finished = [
      for (final session in data.sessions.reversed)
        if (session.endedAt != null) session,
    ];
    // With the running session, like "Longest".
    final now = DateTime.now();
    final totalHours = data.sessions.fold<int>(
      0,
      (sum, s) => sum + (s.endedAt ?? now).difference(s.startedAt).inHours,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _PageIntro(
          eyebrow: 'MANUAL CHASTITY SESSION RECORDS',
          title: 'Chastity Session Log',
          description:
              'Start, track and end your own session records. The app keeps '
              'time and awards XP; it never controls a device or checks your '
              'physical state. You can end a session at any time.',
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: _glass,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: active == null
                  ? _glassBorder
                  : _accent.withValues(alpha: .5),
            ),
            boxShadow: active == null ? null : _glow(.18, 40),
          ),
          child: active == null
              ? _ResponsiveRow(
                  leading: Icon(
                    Icons.lock_open_rounded,
                    size: 40,
                    color: _pink,
                  ),
                  body: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Not locked',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Choose a mode, plug and outfit, then start.',
                        style: TextStyle(color: _muted),
                      ),
                    ],
                  ),
                  action: _Pulse(
                    child: FilledButton(
                      onPressed: () =>
                          _showStartSessionDialog(context, onSave, onNotify),
                      child: const Text('Start session'),
                    ),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ResponsiveRow(
                      leading: Icon(
                        Icons.lock_rounded,
                        size: 40,
                        color: _accent,
                      ),
                      body: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'LOCKED · ${active.mode.toUpperCase()}',
                            style: TextStyle(
                              color: _pink,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.6,
                            ),
                          ),
                          if (active.lock?.hideTimer ?? false)
                            Text(
                              'Locked',
                              style: TextStyle(
                                fontSize: 34,
                                fontWeight: FontWeight.w800,
                                color: _pink,
                              ),
                            )
                          else
                            _LiveDuration(since: active.startedAt),
                          Text(
                            'Since ${_formatDate(active.startedAt)}',
                            style: const TextStyle(color: _muted),
                          ),
                        ],
                      ),
                      action: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFFF6B81),
                        ),
                        onPressed: () =>
                            _endActiveSession(context, onSave, onNotify),
                        child: const Text('End session'),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (active.plug)
                          _Tag(
                            label: active.plugSize.isEmpty
                                ? 'Plug'
                                : 'Plug ${active.plugSize}',
                          ),
                        for (final item in active.outfit) _Tag(label: item),
                      ],
                    ),
                    if (active.lock != null)
                      _KeyholderPanel(
                        data: data,
                        onSave: onSave,
                        onNotify: onNotify,
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 14),
        _FillWrap(
          children: [
            _MetricCard(label: 'Sessions', value: '${finished.length}'),
            _MetricCard(label: 'Hours locked', value: '$totalHours h'),
            _MetricCard(
              label: 'Longest',
              value: '${_longestLockHours(data, DateTime.now())} h',
            ),
            _MetricCard(
              label: 'Session XP',
              value: '${finished.fold<int>(0, (sum, s) => sum + s.xpAwarded)}',
            ),
          ],
        ),
        const SizedBox(height: 14),
        const _Surface(
          child: Text(
            'XP rules: 10 XP per full hour (max 240) · +25 with a plug · '
            '+5 per outfit item (max 50) · +1 per 5 minutes away from home '
            '(max 60). XP is added when you end the session.',
            style: TextStyle(color: _muted),
          ),
        ),
        const SizedBox(height: 14),
        _Surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Session history',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              if (finished.isEmpty)
                const Text(
                  'Finished sessions will appear here.',
                  style: TextStyle(color: _muted),
                )
              else
                for (final session in finished.take(50))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 110,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: _Tag(label: session.mode),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _formatDuration(
                                  session.endedAt!.difference(
                                    session.startedAt,
                                  ),
                                ),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${_formatDate(session.startedAt)} → '
                                '${_formatDate(session.endedAt!)}'
                                '${session.outfit.isEmpty ? '' : ' · ${session.outfit.length} outfit item(s)'}'
                                '${session.awayMinutes == 0 ? '' : ' · ${session.awayMinutes} min away'}',
                                style: const TextStyle(
                                  color: _muted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          session.xpAwarded > 0
                              ? '+${session.xpAwarded} XP'
                              : '—',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Jump targets for the chips at the top of Settings (one Settings page
/// is on screen at a time, so shared keys are safe).
final _settingsAnchors = {
  for (final name in const [
    'appearance',
    'tasks',
    'timer',
    'windows',
    'sync',
    'privacy',
    'conditioning',
    'reminders',
    'devices',
    'sounds',
    'phrases',
    'academy',
    'data',
  ])
    name: GlobalKey(debugLabel: 'settings-$name'),
};

class _SettingsView extends StatelessWidget {
  const _SettingsView({
    required this.data,
    required this.onSave,
    required this.onNotify,
  });

  final LocalAppData data;
  final ValueChanged<LocalAppData> onSave;
  final ValueChanged<String> onNotify;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _PageIntro(
        eyebrow: 'SLUT APP PREFERENCES',
        title: 'Sissy Content & Progress Settings',
        description: 'Configure sissy task assignment, dirty phrase display, slut progress goals, and local app behavior.',
      ),
      const SizedBox(height: 14),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final (key, label) in [
            ('appearance', 'Appearance'),
            ('tasks', 'Tasks & goals'),
            ('timer', 'Timer'),
            if (_desktopWindow) ('windows', 'Windows'),
            ('sync', 'Sync'),
            ('privacy', 'Privacy & lock'),
            ('conditioning', 'Conditioning'),
            ('reminders', 'Reminders'),
            ('devices', 'Devices'),
            ('sounds', 'Sounds'),
            ('phrases', 'Phrases'),
            ('academy', 'Academy'),
            ('data', 'Local data'),
          ])
            ActionChip(
              label: Text(label),
              labelStyle: const TextStyle(fontSize: 12),
              labelPadding: const EdgeInsets.symmetric(horizontal: 2),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onPressed: () {
                final target = _settingsAnchors[key]!.currentContext;
                if (target == null) return;
                Scrollable.ensureVisible(
                  target,
                  duration: _ms(380),
                  curve: Curves.easeOutCubic,
                );
              },
            ),
        ],
      ),
      const SizedBox(height: 18),
      SizedBox(key: _settingsAnchors['appearance']),
      _Surface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Appearance', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            const Text(
              'Dark theme with one neon accent. The accent colours buttons, '
              'highlights, glows and progress bars across the app.',
              style: TextStyle(color: _muted),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                for (final entry in _accentChoices.entries)
                  _AccentSwatch(
                    name: entry.key,
                    color: entry.value,
                    selected: data.accentColor == entry.value.toARGB32(),
                    onTap: () => onSave(
                      data.copyWith(accentColor: entry.value.toARGB32()),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Text('Artwork', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            const Text(
              'Pictures on the dashboard cards. Files you add directly to '
              'assets/ui/ always take priority.',
              style: TextStyle(color: _muted),
            ),
            const SizedBox(height: 10),
            _PillTabs<String>(
              value: data.artSet,
              options: _artSets,
              onChanged: (value) => onSave(data.copyWith(artSet: value)),
            ),
            const SizedBox(height: 12),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Animations'),
                subtitle: const Text(
                  'Living background, card entrances and glowing buttons. '
                  'Also off when your system asks to reduce motion.',
                ),
                value: data.animations,
                onChanged: (value) => onSave(data.copyWith(animations: value)),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      SizedBox(key: _settingsAnchors['tasks']),
      _Surface(
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Pause sissy task assignment'),
                subtitle: const Text(
                  'Completed and skipped sissy tasks remain in the activity record.',
                ),
                value: data.globalPause,
                onChanged: (value) => onSave(data.copyWith(globalPause: value)),
              ),
              const Divider(height: 1),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Automatically start the next task'),
                subtitle: const Text(
                  'After a task ends, choose another after a random 5–15 minute interval while the app is running.',
                ),
                value: data.autoNextTask,
                onChanged: (value) =>
                    onSave(data.copyWith(autoNextTask: value)),
              ),
              const Divider(height: 1),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Neutral phrase display'),
                subtitle: const Text(
                  'Replace dirty phrase text with discreet wording on the dashboard.',
                ),
                value: data.neutralMode,
                onChanged: (value) => onSave(data.copyWith(neutralMode: value)),
              ),
              NeutralLauncherTile(onNotify: onNotify),
              const Divider(height: 1),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Extreme mode'),
                subtitle: const Text(
                  'Off is Hard: all intensities, and skipping costs XP. On adds '
                  'punishments for expired tasks and missed days, and a daily '
                  'goal of at least 3.',
                ),
                value: data.playProfile == _extremeProfile,
                onChanged: (value) => onSave(
                  _withPlayProfile(
                    data,
                    value ? _extremeProfile : _hardProfile,
                  ),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Maximum sissy task intensity'),
                subtitle: const Text(
                  'Tasks above this value will not be assigned.',
                ),
                trailing: _GlassDropdown<int>(
                  value: data.maximumIntensity,
                  items: {
                    for (var value = 1; value <= 5; value++)
                      value: '$value / 5',
                  },
                  onChanged: (value) =>
                      onSave(data.copyWith(maximumIntensity: value)),
                ),
              ),
              const Divider(height: 1),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Streak XP bonus'),
                subtitle: const Text(
                  'Add 10% per seven-day streak, capped at 50%.',
                ),
                value: data.streakBonusEnabled,
                onChanged: (value) =>
                    onSave(data.copyWith(streakBonusEnabled: value)),
              ),
              const Divider(height: 1),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Unlock milestone trophies automatically'),
                subtitle: const Text(
                  'Trophies marked AUTO unlock when you reach them: tasks, '
                  'streaks, levels, XP, chastity time and Academy progress.',
                ),
                value: data.autoTrophies,
                onChanged: (value) =>
                    onSave(data.copyWith(autoTrophies: value)),
              ),
              _SettingsChoice(
                title: 'Daily sissy task goal',
                subtitle: 'Completed sissy tasks required to maintain a daily streak.',
                value: data.dailyGoal,
                options: {
                  for (var value = 1; value <= 10; value++)
                    value: '$value task(s)',
                },
                onChanged: (value) => onSave(data.copyWith(dailyGoal: value)),
              ),
              _SettingsChoice(
                title: 'Weekly sissy task goal',
                subtitle: 'Completed sissy tasks to target each week.',
                value: data.weeklyGoal,
                options: {
                  for (final value in [1, 3, 5, 7, 10, 14, 21, 28, 35])
                    value: '$value task(s)',
                },
                onChanged: (value) => onSave(data.copyWith(weeklyGoal: value)),
              ),
              _SettingsChoice(
                title: 'Service-day rollover',
                subtitle: 'When the daily counters and goals reset.',
                value: data.serviceDayStartHour,
                options: const {
                  0: '12:00 AM',
                  3: '3:00 AM',
                  4: '4:00 AM',
                  6: '6:00 AM',
                },
                onChanged: (value) =>
                    onSave(data.copyWith(serviceDayStartHour: value)),
              ),
              _SettingsChoice(
                title: 'Week starts on',
                subtitle: 'Used to calculate weekly goal progress.',
                value: data.weekStartDay,
                options: const {
                  DateTime.monday: 'Monday',
                  DateTime.sunday: 'Sunday',
                },
                onChanged: (value) =>
                    onSave(data.copyWith(weekStartDay: value)),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),
      SizedBox(key: _settingsAnchors['timer']),
      _Surface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Manual sissy training timer',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 10),
            _SettingsChoice(
              title: 'Interval length',
              subtitle: 'Only completed intervals can earn XP.',
              value: data.timeTrackerIntervalMinutes,
              options: const {
                5: '5 minutes',
                15: '15 minutes',
                30: '30 minutes',
                45: '45 minutes',
                60: '60 minutes',
              },
              onChanged: (value) =>
                  onSave(data.copyWith(timeTrackerIntervalMinutes: value)),
            ),
            _SettingsChoice(
              title: 'XP per interval',
              subtitle: 'Awarded when you manually claim completed intervals.',
              value: data.timeTrackerXpPerInterval,
              options: const {
                5: '5 XP',
                10: '10 XP',
                20: '20 XP',
                25: '25 XP',
                50: '50 XP',
              },
              onChanged: (value) =>
                  onSave(data.copyWith(timeTrackerXpPerInterval: value)),
            ),
            _SettingsChoice(
              title: 'Daily tracker XP cap',
              subtitle: 'A value of unlimited removes the daily cap.',
              value: data.timeTrackerDailyXpCap,
              options: const {
                50: '50 XP',
                100: '100 XP',
                200: '200 XP',
                500: '500 XP',
                0: 'Unlimited',
              },
              onChanged: (value) =>
                  onSave(data.copyWith(timeTrackerDailyXpCap: value)),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      SizedBox(key: _settingsAnchors['windows']),
      if (_desktopWindow) ...[
        _Surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Windows desktop',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Material(
                type: MaterialType.transparency,
                child: Column(
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Keep running in the tray when closed'),
                      subtitle: const Text(
                        'Closing the window hides it; reminders and timers keep '
                        'working. Quit from the tray icon menu.',
                      ),
                      value: data.closeToTray,
                      onChanged: (value) =>
                          onSave(data.copyWith(closeToTray: value)),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Start with Windows'),
                      subtitle: const Text(
                        'Launch sagitt.puppy when you sign in. Re-enable after '
                        'moving or reinstalling the app.',
                      ),
                      value: data.launchAtSignIn,
                      onChanged: (value) async {
                        final ok = await _setLaunchAtSignIn(
                          value,
                          hidden: data.startHidden,
                        );
                        if (!ok && value) {
                          onNotify(
                            'Could not register sagitt.puppy to start with Windows.',
                          );
                          return;
                        }
                        onSave(_readData().copyWith(launchAtSignIn: value));
                      },
                    ),
                    if (data.launchAtSignIn)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Start hidden in the tray'),
                        subtitle: const Text(
                          'At sign-in sagitt.puppy only appears in the tray and '
                          'pops up for reminders.',
                        ),
                        value: data.startHidden,
                        onChanged: (value) async {
                          await _setLaunchAtSignIn(true, hidden: value);
                          onSave(_readData().copyWith(startHidden: value));
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
      ],
      SizedBox(key: _settingsAnchors['sync']),
      SyncSettingsPanel(
        service: _sync,
        appName: 'sagitt.puppy',
        hasLocalData: _hasLocalData,
        onNotify: onNotify,
      ),
      const SizedBox(height: 14),
      DomAccessPanel(service: _sync, pet: 'puppy', onNotify: onNotify),
      const SizedBox(height: 14),
      SizedBox(key: _settingsAnchors['privacy']),
      _PrivacySettings(data: data, onSave: onSave, onNotify: onNotify),
      const SizedBox(height: 14),
      SizedBox(key: _settingsAnchors['conditioning']),
      _ConditioningSettings(data: data, onSave: onSave),
      const SizedBox(height: 14),
      SizedBox(key: _settingsAnchors['reminders']),
      _RemindersSettings(data: data, onSave: onSave, onNotify: onNotify),
      const SizedBox(height: 14),
      SizedBox(key: _settingsAnchors['devices']),
      _DeviceSettings(data: data, onSave: onSave),
      const SizedBox(height: 14),
      SizedBox(key: _settingsAnchors['sounds']),
      _Surface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Completion sounds',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            const Text(
              'A random enabled sound plays when you complete a task. Add your '
              'own MP3, WAV, M4A, OGG or FLAC files; they stay on this device.',
              style: TextStyle(color: _muted),
            ),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Play completion sounds'),
                value: data.soundsEnabled,
                onChanged: (value) =>
                    onSave(data.copyWith(soundsEnabled: value)),
              ),
            ),
            for (final sound in data.completionSounds)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: _glassBox(
                    radius: const BorderRadius.all(Radius.circular(12)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.music_note_rounded, color: _pink, size: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          sound.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Preview',
                        onPressed: () =>
                            _playCompletionSound(data, only: sound),
                        icon: const Icon(Icons.play_arrow_rounded),
                      ),
                      Switch(
                        value: sound.enabled,
                        onChanged: (value) => onSave(
                          data.copyWith(
                            completionSounds: [
                              for (final item in data.completionSounds)
                                item.id == sound.id
                                    ? item.copyWith(enabled: value)
                                    : item,
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove',
                        onPressed: () => onSave(
                          data.copyWith(
                            completionSounds: [
                              for (final item in data.completionSounds)
                                if (item.id != sound.id) item,
                            ],
                          ),
                        ),
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                    ],
                  ),
                ),
              ),
            OutlinedButton(
              onPressed: () => _addCompletionSound(data, onSave, onNotify),
              child: const Text('Add sound file'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      SizedBox(key: _settingsAnchors['phrases']),
      _Surface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Phrase reminders',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            const Text(
              'Sends one of your eligible phrases as a notification while '
              'sagitt.puppy is running (also when minimised or in the tray). '
              'Neutral mode hides the text. On Android the system delivers '
              'them, even with the app closed.',
              style: TextStyle(color: _muted),
            ),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Send phrase reminders'),
                value: data.phraseNotifications,
                onChanged: (value) =>
                    onSave(data.copyWith(phraseNotifications: value)),
              ),
            ),
            Wrap(
              spacing: 16,
              runSpacing: 0,
              children: [
                SizedBox(
                  width: _fieldWidth(context, 260),
                  child: _SettingsChoice(
                    title: 'Active from',
                    subtitle: 'Reminders start at this hour.',
                    value: data.phraseActiveStartHour,
                    options: {
                      for (var h = 0; h < 24; h++)
                        h: '${h.toString().padLeft(2, '0')}:00',
                    },
                    onChanged: (value) =>
                        onSave(data.copyWith(phraseActiveStartHour: value)),
                  ),
                ),
                SizedBox(
                  width: _fieldWidth(context, 260),
                  child: _SettingsChoice(
                    title: 'Active until',
                    subtitle: 'Reminders stop at this hour.',
                    value: data.phraseActiveEndHour,
                    options: {
                      for (var h = 0; h < 24; h++)
                        h: '${h.toString().padLeft(2, '0')}:00',
                    },
                    onChanged: (value) =>
                        onSave(data.copyWith(phraseActiveEndHour: value)),
                  ),
                ),
                SizedBox(
                  width: _fieldWidth(context, 260),
                  child: _SettingsChoice(
                    title: 'Quiet hours from',
                    subtitle: 'Never remind during quiet hours.',
                    value: data.phraseQuietStartHour,
                    options: {
                      for (var h = 0; h < 24; h++)
                        h: '${h.toString().padLeft(2, '0')}:00',
                    },
                    onChanged: (value) =>
                        onSave(data.copyWith(phraseQuietStartHour: value)),
                  ),
                ),
                SizedBox(
                  width: _fieldWidth(context, 260),
                  child: _SettingsChoice(
                    title: 'Quiet hours until',
                    subtitle: 'Quiet hours end at this hour.',
                    value: data.phraseQuietEndHour,
                    options: {
                      for (var h = 0; h < 24; h++)
                        h: '${h.toString().padLeft(2, '0')}:00',
                    },
                    onChanged: (value) =>
                        onSave(data.copyWith(phraseQuietEndHour: value)),
                  ),
                ),
                SizedBox(
                  width: _fieldWidth(context, 260),
                  child: _SettingsChoice(
                    title: 'Maximum per hour',
                    subtitle: 'Counted over a rolling hour.',
                    value: data.phraseMaxPerHour,
                    options: const {1: '1', 2: '2', 3: '3', 4: '4', 6: '6'},
                    onChanged: (value) =>
                        onSave(data.copyWith(phraseMaxPerHour: value)),
                  ),
                ),
                SizedBox(
                  width: _fieldWidth(context, 260),
                  child: _SettingsChoice(
                    title: 'Minimum gap',
                    subtitle: 'Then a random moment after it.',
                    value: data.phraseMinIntervalMinutes,
                    options: const {
                      10: '10 minutes',
                      15: '15 minutes',
                      30: '30 minutes',
                      45: '45 minutes',
                      60: '1 hour',
                      120: '2 hours',
                    },
                    onChanged: (value) =>
                        onSave(data.copyWith(phraseMinIntervalMinutes: value)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () {
                final phrase = _pickPhrase(
                  _eligiblePhrases(data, DateTime.now(), forNotification: true),
                );
                if (phrase == null) {
                  onNotify('No phrase is eligible for reminders right now.');
                } else {
                  _deliverReminder(_phraseReminder(phrase, data.neutralMode));
                }
              },
              child: const Text('Send a test reminder'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      SizedBox(key: _settingsAnchors['academy']),
      _Surface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sissy Academy save',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              data.sissyAcademy == null
                  ? 'Import your own sissy-academy.com save file to show your '
                        'degrees, classes, credits and chastity lock here. '
                        'The save is only read; chat memories are never stored.'
                  : 'Last imported ${_formatDate(data.sissyAcademy!.importedAt)} · '
                        '${data.sissyAcademy!.completedClasses} classes completed · '
                        '${data.sissyAcademyXpClassIds.length * sissyAcademyXpPerClass} XP granted so far.',
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () =>
                  _importSissyAcademySave(context, data, onSave, onNotify),
              child: Text(
                data.sissyAcademy == null
                    ? 'Import Sissy Academy save'
                    : 'Import newer save',
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      SizedBox(key: _settingsAnchors['data']),
      _Surface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Local data', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            const Text(
              'Everything is stored on your devices only. A backup file '
              'contains all tasks, history, phrases, sessions, settings and '
              'your profile photo.',
              style: TextStyle(color: _muted),
            ),
            if (_storeLocation.isNotEmpty) ...[
              const SizedBox(height: 8),
              SelectableText(
                'Sagittarix database: $_storeLocation',
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton(
                  onPressed: () => _exportBackup(data, onNotify),
                  child: const Text('Export backup'),
                ),
                OutlinedButton(
                  onPressed: () =>
                      _restoreBackup(context, data, onSave, onNotify),
                  child: const Text('Restore backup'),
                ),
                OutlinedButton(
                  onPressed: () =>
                      _updateStarterPacks(context, onSave, onNotify),
                  child: const Text('Update starter texts'),
                ),
                OutlinedButton(
                  onPressed: () =>
                      _addStarterContent(context, onSave, onNotify),
                  child: const Text('Add starter content'),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFFF8FA0),
                    side: const BorderSide(color: Color(0x80FF6B81)),
                  ),
                  onPressed: () =>
                      _resetAllData(context, data, onSave, onNotify),
                  child: const Text('Reset all data'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _AutoBackupList(data: data, onSave: onSave, onNotify: onNotify),
          ],
        ),
      ),
      const SizedBox(height: 14),
      const _Surface(
        child: Text(
          'sagitt.puppy · Windows and Android. Your data never leaves your own '
          'devices: sync runs over your home network only.',
          style: TextStyle(color: _muted),
        ),
      ),
    ],
  );
}

/// [wide] on large screens, the whole row on a phone.
double _fieldWidth(BuildContext context, double wide) =>
    MediaQuery.sizeOf(context).width < 640 ? double.infinity : wide;

class _SettingsChoice extends StatelessWidget {
  const _SettingsChoice({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final int value;
  final Map<int, String> options;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        DropdownButtonFormField<int>(
          initialValue: options.containsKey(value) ? value : options.keys.first,
          isExpanded: true,
          dropdownColor: _menuColor,
          borderRadius: BorderRadius.circular(14),
          icon: const Icon(Icons.expand_more_rounded, color: _muted),
          items: options.entries
              .map(
                (entry) => DropdownMenuItem(
                  value: entry.key,
                  child: Text(entry.value),
                ),
              )
              .toList(),
          onChanged: (next) {
            if (next != null) onChanged(next);
          },
        ),
      ],
    ),
  );
}

class _AcademyView extends StatelessWidget {
  const _AcademyView({
    required this.data,
    required this.onSave,
    required this.onNotify,
  });

  final LocalAppData data;
  final ValueChanged<LocalAppData> onSave;
  final ValueChanged<String> onNotify;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _PageIntro(
        eyebrow: 'YOUR PERSONAL CURRICULUM',
        title: 'Sissy Academy',
        description:
            'Train with timed modes, play external academies, keep your '
            'imported Sissy Academy progress in view and build your own '
            'courses by hand or from a JSON list.',
        action: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(
              onPressed: () => _importCourses(context, onSave, onNotify),
              child: const Text('Import courses (JSON)'),
            ),
            OutlinedButton(
              onPressed: () =>
                  _showAcademyCourseEditor(context, data: data, onSave: onSave),
              child: const Text('Create course manually'),
            ),
            OutlinedButton(
              onPressed: () =>
                  _importSissyAcademySave(context, data, onSave, onNotify),
              child: Text(
                data.sissyAcademy == null
                    ? 'Import Sissy Academy save'
                    : 'Import newer save',
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      _TrainingSection(data: data, onSave: onSave, onNotify: onNotify),
      const SizedBox(height: 24),
      _ExternalSitesSection(onSave: onSave, onNotify: onNotify),
      const SizedBox(height: 18),
      if ((data.sissyAcademy?.goals ?? const <SaGoal>[]).isNotEmpty) ...[
        _GoalsCard(goals: data.sissyAcademy!.goals),
        const SizedBox(height: 18),
      ],
      if (data.sissyAcademy != null) ...[
        _SissyAcademyPanel(profile: data.sissyAcademy!),
        const SizedBox(height: 18),
      ],
      if (data.academyCourses.isEmpty)
        _Surface(
          child: _EmptyState(
            title: 'No courses yet',
            message:
                'Create a course by hand or import a JSON list of courses with '
                'their modules. No sample training content is included.',
            actionLabel: 'Create a course manually (optional)',
            onAction: () =>
                _showAcademyCourseEditor(context, data: data, onSave: onSave),
          ),
        )
      else
        _CourseGrid(
          courses: data.academyCourses,
          onSave: onSave,
          onNotify: onNotify,
        ),
    ],
  );
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    width: 200,
    padding: const EdgeInsets.all(16),
    decoration: _glassBox(radius: const BorderRadius.all(Radius.circular(16))),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: _muted, fontSize: 12),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            color: _ink,
            fontSize: 24,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    ),
  );
}

/// A wrap whose items share each row evenly, so stat tiles fill the full
/// width instead of leaving a gap at the end of the row.
/// Rows whose tiles share the height of the tallest tile in the row.
class _EqualRows extends StatelessWidget {
  const _EqualRows({
    required this.columns,
    required this.children,
    this.gap = 12,
  });

  final int columns;
  final double gap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var start = 0; start < children.length; start += columns) ...[
        if (start > 0) SizedBox(height: gap),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < columns; i++) ...[
                if (i > 0) SizedBox(width: gap),
                Expanded(
                  child: start + i < children.length
                      ? children[start + i]
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      ],
    ],
  );
}

/// A grid of identical tiles; [height] gets the width of one tile.
class _TileGrid extends StatelessWidget {
  const _TileGrid({
    required this.minItemWidth,
    required this.maxColumns,
    required this.height,
    required this.children,
  });

  static const gap = 16.0;

  final double minItemWidth;
  final int maxColumns;
  final double Function(double width) height;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final cols = ((constraints.maxWidth + gap) / (minItemWidth + gap))
          .floor()
          .clamp(1, maxColumns);
      final width = (constraints.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final child in children)
            // Alone in its row a tile is as tall as its content.
            SizedBox(
              width: width,
              height: cols == 1 ? null : height(width),
              child: cols == 1 ? IntrinsicHeight(child: child) : child,
            ),
        ],
      );
    },
  );
}

class _TrainingTile extends StatelessWidget {
  const _TrainingTile({
    required this.icon,
    required this.title,
    required this.description,
    required this.status,
    required this.action,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final String description;
  final Widget status;
  final String action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: _glassBox(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: _pink, size: 28),
        const SizedBox(height: 10),
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: Text(
            description,
            maxLines: 5,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _muted, height: 1.4),
          ),
        ),
        const SizedBox(height: 8),
        status,
        const SizedBox(height: 12),
        FilledButton(onPressed: onPressed, child: Text(action)),
      ],
    ),
  );
}

class _FillWrap extends StatelessWidget {
  const _FillWrap({
    required this.children,
    this.minItemWidth = 180,
    this.gap = 12,
  });

  final List<Widget> children;
  final double minItemWidth;
  final double gap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final perRow = ((constraints.maxWidth + gap) / (minItemWidth + gap))
          .floor()
          .clamp(1, max(1, children.length));
      // Balance rows: 5 items at 4 per row → 3 + 2, not 4 + 1.
      final rows = (children.length / perRow).ceil();
      final cols = (children.length / max(1, rows)).ceil();
      return _EqualRows(columns: cols, gap: gap, children: children);
    },
  );
}

/// Two panels side by side (equal height) on wide layouts, stacked otherwise.
class _PanelPair extends StatelessWidget {
  const _PanelPair({required this.left, required this.right});

  final Widget left;
  final Widget right;
  static const gap = 14.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 760) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            left,
            SizedBox(height: gap),
            right,
          ],
        );
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: left),
            SizedBox(width: gap),
            Expanded(child: right),
          ],
        ),
      );
    },
  );
}

class _PhraseBanner extends StatelessWidget {
  const _PhraseBanner({required this.text, this.onNext});
  final String text;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: [
          _accent.withValues(alpha: .18),
          _accent.withValues(alpha: .04),
        ],
      ),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _accent.withValues(alpha: .35)),
    ),
    child: Row(
      children: [
        Container(
          width: 4,
          height: 28,
          decoration: BoxDecoration(
            color: _accent,
            borderRadius: BorderRadius.circular(2),
            boxShadow: _glow(.7, 10),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: AnimatedSwitcher(
            duration: _ms(300),
            child: Text(
              text,
              key: ValueKey(text),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ),
        if (onNext != null)
          IconButton(
            tooltip: 'Another phrase',
            onPressed: onNext,
            icon: Icon(Icons.shuffle_rounded, color: _pink),
          ),
      ],
    ),
  );
}

/// The day [date] belongs to, as its midnight; the hours before [startHour]
/// belong to the day before.
DateTime _serviceDayStart(DateTime date, int startHour) =>
    _addDays(date, date.hour < startHour ? -1 : 0);

/// Midnight [days] later; not 24-hour steps, which slip when the clocks change.
DateTime _addDays(DateTime date, int days) =>
    DateTime(date.year, date.month, date.day + days);

/// The moment service day [day] begins.
DateTime _dayBegins(LocalAppData data, DateTime day) =>
    DateTime(day.year, day.month, day.day, data.serviceDayStartHour);

String _serviceDayKey(DateTime date, int startHour) {
  final day = _serviceDayStart(date, startHour);
  return '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
}

LocalAppData _normalizeForServiceDay(LocalAppData data, DateTime now) {
  final key = _serviceDayKey(now, data.serviceDayStartHour);
  if (data.counterServiceDay == key) return data;
  return data.copyWith(
    counterServiceDay: key,
    leakedCount: 0,
    cockMindCount: 0,
  );
}

/// [day] comes from [_serviceDayStart], never a moment such as now.
int _completedOnServiceDay(LocalAppData data, DateTime day) {
  final key = _dayStamp(day);
  return data.history
      .where(
        (record) =>
            record.outcome == TaskOutcome.completed &&
            _serviceDayKey(record.recordedAt, data.serviceDayStartHour) == key,
      )
      .length;
}

int _currentStreakDays(LocalAppData data, DateTime now) {
  final today = _serviceDayStart(now, data.serviceDayStartHour);
  final anchor = _completedOnServiceDay(data, today) >= data.dailyGoal
      ? today
      : _addDays(today, -1);
  var streak = 0;
  var day = anchor;
  while (_completedOnServiceDay(data, day) >= data.dailyGoal ||
      _dayFrozen(data, day)) {
    streak++;
    day = _addDays(day, -1);
  }
  return streak;
}

/// Every count that follows the service day, at a chosen moment.
@visibleForTesting
({
  int done,
  int streak,
  int trainingStreak,
  List<String>? frozen,
  ({String day, bool punish})? missed,
})
debugDayCounts(LocalAppData data, DateTime now) => (
  done: _completedOnServiceDay(
    data,
    _serviceDayStart(now, data.serviceDayStartHour),
  ),
  streak: _currentStreakDays(data, now),
  trainingStreak: _trainingStreak(data, now),
  frozen: _autoStreakFreeze(data, now)?.frozenDays,
  missed: _missedDayCheck(data, now),
);

@visibleForTesting
({int today, int netXp, Set<DateTime> active, int weeklyStreak}) debugPeriods(
  LocalAppData data,
  DateTime now,
) {
  final day = _serviceDayStart(now, data.serviceDayStartHour);
  final stats = _statsBetween(
    data,
    _dayBegins(data, day),
    _dayBegins(data, _addDays(day, 1)),
  );
  return (
    today:
        _challenges(data, now)
            .where((c) => c.id.endsWith(':tasks') && !c.weekly)
            .map((c) => c.progress)
            .firstOrNull ??
        stats.completed,
    netXp: stats.xp,
    active: _activityDays(data).toSet(),
    weeklyStreak: _currentWeeklyStreak(data, now),
  );
}

@visibleForTesting
TaskItem debugDuplicateTask(TaskItem task) => _duplicateTask(task);

@visibleForTesting
Future<bool> debugSave(LocalAppData Function(LocalAppData) change) =>
    _miniSave(change(_readData()));

@visibleForTesting
Future<void> debugEditTask(BuildContext context, String id) => _showTaskEditor(
  context,
  data: _readData(),
  onSave: _miniSave,
  existing: _readData().tasks.firstWhere((task) => task.id == id),
);

@visibleForTesting
Future<Directory?> debugBackupDirectory() => _backupDirectory();

@visibleForTesting
Future<void> debugAutoBackup(LocalAppData data) => _autoBackup(data);

@visibleForTesting
Future<List<String>> debugBackupLabels() async => [
  for (final file in await _listBackups()) _backupLabel(file),
];

int _currentWeekCompletions(LocalAppData data, DateTime now) {
  final start = _weekStart(now, data);
  final end = _addDays(start, DateTime.daysPerWeek);
  return data.history
      .where(
        (record) =>
            record.outcome == TaskOutcome.completed &&
            !_serviceDayStart(
              record.recordedAt,
              data.serviceDayStartHour,
            ).isBefore(start) &&
            _serviceDayStart(
              record.recordedAt,
              data.serviceDayStartHour,
            ).isBefore(end),
      )
      .length;
}

int _currentWeeklyStreak(LocalAppData data, DateTime now) {
  final thisWeek = _weekStart(now, data);
  final anchor = _completedInWeek(thisWeek, data).length >= data.weeklyGoal
      ? thisWeek
      : _addDays(thisWeek, -DateTime.daysPerWeek);
  var streak = 0;
  var week = anchor;
  while (_completedInWeek(week, data).length >= data.weeklyGoal) {
    streak++;
    week = _addDays(week, -DateTime.daysPerWeek);
  }
  return streak;
}

DateTime _weekStart(DateTime date, LocalAppData data) {
  final serviceDay = _serviceDayStart(date, data.serviceDayStartHour);
  final daysSinceWeekStart =
      (serviceDay.weekday - data.weekStartDay + DateTime.daysPerWeek) %
      DateTime.daysPerWeek;
  return _addDays(serviceDay, -daysSinceWeekStart);
}

List<TaskRecord> _completedInWeek(DateTime start, LocalAppData data) {
  final end = _addDays(start, DateTime.daysPerWeek);
  return data.history.where((record) {
    if (record.outcome != TaskOutcome.completed) return false;
    final serviceDay = _serviceDayStart(
      record.recordedAt,
      data.serviceDayStartHour,
    );
    return !serviceDay.isBefore(start) && serviceDay.isBefore(end);
  }).toList();
}

/// When the running task started, moved on by the time spent paused.
DateTime? _taskClockStart(LocalAppData data, DateTime now) {
  final started = data.taskStartedAt;
  final paused = data.pausedAt;
  if (started == null || paused == null) return started;
  final from = started.isAfter(paused) ? started : paused;
  return now.isAfter(from) ? started.add(now.difference(from)) : started;
}

/// Notes when a pause begins and, when it ends, gives the running task the
/// paused time back.
LocalAppData _followPause(LocalAppData data, DateTime now) {
  if (data.globalPause) {
    return data.pausedAt == null ? data.copyWith(pausedAt: now) : data;
  }
  if (data.pausedAt == null) return data;
  return data.copyWith(
    taskStartedAt: _taskClockStart(data, now),
    clearPausedAt: true,
  );
}

TaskItem? _assignedTask(LocalAppData data) => data.tasks
    .where((task) => task.id == data.assignedTaskId && task.enabled)
    .firstOrNull;

/// Play profiles. Hard is the default: every intensity is in the draw from
/// level 1 and skipping costs the task's XP penalty. Extreme adds punishments
/// for expired tasks and missed days and a daily goal of at least 3.
const _hardProfile = 'hard';
const _extremeProfile = 'extreme';

LocalAppData _withPlayProfile(LocalAppData data, String profile) {
  if (profile == data.playProfile) return data;
  final extreme = profile == _extremeProfile;
  final before = data.goalBeforeExtreme;
  return data.copyWith(
    goalBeforeExtreme: extreme ? data.dailyGoal : 0,
    playProfile: profile,
    punishExpired: extreme,
    punishMissedDay: extreme,
    dailyGoal: extreme
        ? math.max(data.dailyGoal, 3)
        // A goal changed during Extreme stays.
        : data.dailyGoal == math.max(before, 3)
        ? (before == 0 ? 1 : before)
        : data.dailyGoal,
  );
}

/// Never drawn: sexual content must not use childlike motifs. The profiles
/// open every intensity, which would otherwise surface this starter task.
bool _excludedFromDraw(TaskItem task) =>
    task.title.toLowerCase().contains('sucking your thumb');

TaskItem? _pickTask(LocalAppData data) {
  if (data.globalPause) return null;
  final now = DateTime.now();
  final today = _serviceDayStart(now, data.serviceDayStartHour);
  final eligible = data.tasks.where((task) {
    if (!task.enabled ||
        task.scheduled ||
        task.intensity > data.maximumIntensity ||
        _excludedFromDraw(task)) {
      return false;
    }
    final recordedToday = data.history
        .where(
          (record) =>
              record.taskId == task.id &&
              !_serviceDayStart(
                record.recordedAt,
                data.serviceDayStartHour,
              ).isBefore(today),
        )
        .length;
    if (task.dailyLimit > 0 && recordedToday >= task.dailyLimit) return false;
    final lastRecord = data.history
        .where((record) => record.taskId == task.id)
        .fold<TaskRecord?>(null, (latest, record) {
          if (latest == null || record.recordedAt.isAfter(latest.recordedAt)) {
            return record;
          }
          return latest;
        });
    if (lastRecord != null &&
        now.difference(lastRecord.recordedAt) <
            Duration(hours: task.cooldownHours)) {
      return false;
    }
    return true;
  }).toList();
  if (eligible.isEmpty) return null;
  final totalWeight = eligible.fold<double>(
    0,
    (total, task) => total + task.weight,
  );
  var roll = Random().nextDouble() * totalWeight;
  for (final task in eligible) {
    roll -= task.weight;
    if (roll < 0) return task;
  }
  return eligible.last;
}

Future<void> _recordTask(
  LocalAppData data,
  TaskItem task,
  TaskOutcome outcome,
  Future<bool> Function(LocalAppData) onSave,
  ValueChanged<String> onNotify, {
  bool chooseReward = false,
  String proofPath = '',
}) async {
  final before = data;
  final recordedAt = DateTime.now();
  if (outcome == TaskOutcome.completed &&
      data.taskStartedAt != null &&
      !recordedAt.isBefore(
        data.taskStartedAt!.add(Duration(minutes: task.durationMinutes)),
      )) {
    outcome = TaskOutcome.expired;
  }
  final history = [
    ...data.history,
    TaskRecord(
      taskId: task.id,
      title: task.title,
      category: task.category,
      outcome: outcome,
      recordedAt: recordedAt,
      xpAwarded: 0,
    ),
  ];
  final afterCompletion = data.copyWith(history: history);
  final bonusPercent =
      outcome == TaskOutcome.completed && data.streakBonusEnabled
      ? ((_currentStreakDays(afterCompletion, recordedAt) ~/ 7) * 10).clamp(
          0,
          50,
        )
      : 0;
  final reward = outcome == TaskOutcome.completed && !chooseReward
      ? task.xp + (task.xp * bonusPercent ~/ 100)
      : 0;
  final penalty =
      outcome == TaskOutcome.expired || outcome == TaskOutcome.skipped
      ? math.min(data.xp, task.penaltyXp)
      : 0;
  history[history.length - 1] = TaskRecord(
    taskId: task.id,
    title: task.title,
    category: task.category,
    outcome: outcome,
    recordedAt: recordedAt,
    xpAwarded: reward,
    reward: outcome == TaskOutcome.completed && chooseReward ? task.reward : '',
    penaltyXp: penalty,
    proofPath: proofPath,
  );
  // A chained task starts right after this one is completed.
  final chained = outcome == TaskOutcome.completed && task.nextTaskId.isNotEmpty
      ? data.tasks
            .where((item) => item.id == task.nextTaskId && item.enabled)
            .firstOrNull
      : null;
  data = _lockPenaltyForTask(data, outcome, task.title);
  if (outcome == TaskOutcome.completed) {
    data = data.copyWith(coins: data.coins + _taskCoins(task));
  }
  final saved = await onSave(
    chained != null
        ? data.copyWith(
            xp: data.xp + reward - penalty,
            assignedTaskId: chained.id,
            taskStartedAt: recordedAt,
            history: history,
            clearNextTaskAt: true,
          )
        : data.copyWith(
            xp: data.xp + reward - penalty,
            assignedTaskId: '',
            clearTaskStartedAt: true,
            history: history,
            nextTaskAt: data.autoNextTask ? _nextTaskTime(recordedAt) : null,
            clearNextTaskAt: !data.autoNextTask,
          ),
  );
  if (saved && chained != null) {
    onNotify('Next in the chain: ${chained.title}');
  }
  if (!saved) return;
  if (outcome == TaskOutcome.completed) {
    unawaited(_playCompletionSound(_readData()));
    unawaited(_rewardBuzz());
  }
  final message = outcome == TaskOutcome.completed
      ? chooseReward
            ? 'Task complete · reward: ${task.reward}'
            : 'Task complete · +$reward XP${bonusPercent > 0 ? ' (includes $bonusPercent% streak bonus)' : ''}'
      : outcome == TaskOutcome.skipped
      ? 'Task skipped · $penalty XP deducted'
      : 'Task expired · $penalty XP deducted';
  if (chained != null || outcome == TaskOutcome.expired) {
    // Undoing an expiry would only let the task expire again.
    onNotify(message);
  } else {
    // A misclick on Complete/Skip can be reverted for a few seconds.
    _showUndo(message, before, (restored) => onSave(restored));
  }
  await _autoDrawAfterTask(task, outcome, chooseReward, onSave);
}

DateTime _nextTaskTime(DateTime now) =>
    now.add(Duration(minutes: 5 + Random().nextInt(11)));

String _formatTaskCountdown(Duration remaining) {
  final seconds = math.max(0, remaining.inSeconds);
  final hours = seconds ~/ 3600;
  final minutes = (seconds % 3600) ~/ 60;
  final secs = seconds % 60;
  return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
}

int _idCounter = 0;
final _idRandom = Random();

/// Unique even when called many times within the same microsecond.
String _newId() =>
    '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
    '-${(_idCounter++).toRadixString(36)}'
    '-${_idRandom.nextInt(1 << 30).toRadixString(36)}';

String _formatWeight(double value) => value == value.roundToDouble()
    ? value.round().toString()
    : value.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');

/// Gives a fresh ID to every task whose ID repeats an earlier one
/// (older imports could create duplicates).
LocalAppData _dedupeTaskIds(LocalAppData data) {
  final seen = <String>{};
  var changed = false;
  final tasks = [
    for (final task in data.tasks)
      if (seen.add(task.id))
        task
      else
        () {
          changed = true;
          return task.copyWith(id: _newId());
        }(),
  ];
  return changed ? data.copyWith(tasks: tasks) : data;
}

String _formatDate(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')} '
    '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';

String _formatShortDate(DateTime date) =>
    '${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';

String _formatDuration(Duration duration) {
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  return '${hours}h ${minutes}m';
}

TaskItem _duplicateTask(TaskItem task) =>
    task.copyWith(id: _newId(), title: '${task.title} (copy)');

void _replaceTask(TaskItem task, ValueChanged<LocalAppData> onSave) {
  // Read now: the editor may have been open for a while.
  final data = _readData();
  onSave(
    data.copyWith(
      tasks: data.tasks
          .map((item) => item.id == task.id ? task : item)
          .toList(),
    ),
  );
}

void _replaceAcademyCourse(
  AcademyCourse course,
  ValueChanged<LocalAppData> onSave,
) {
  final data = _readData();
  onSave(
    data.copyWith(
      academyCourses: data.academyCourses
          .map((item) => item.id == course.id ? course : item)
          .toList(),
    ),
  );
}

Future<void> _showAcademyCourseEditor(
  BuildContext context, {
  required LocalAppData data,
  required ValueChanged<LocalAppData> onSave,
  AcademyCourse? existing,
}) async {
  final formKey = GlobalKey<FormState>();
  final title = TextEditingController(text: existing?.title ?? '');
  final description = TextEditingController(text: existing?.description ?? '');
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      title: Text(existing == null ? 'Create course' : 'Edit course'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _TextField(
                  controller: title,
                  label: 'Course title',
                  requiredField: true,
                ),
                _TextField(
                  controller: description,
                  label: 'Course description',
                  maxLines: 4,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!_checkForm(formKey)) return;
            final course = existing == null
                ? AcademyCourse(
                    id: _newId(),
                    title: title.text.trim(),
                    description: description.text.trim(),
                  )
                : existing.copyWith(
                    title: title.text.trim(),
                    description: description.text.trim(),
                  );
            if (existing == null) {
              final latest = _readData();
              onSave(
                latest.copyWith(
                  academyCourses: [...latest.academyCourses, course],
                ),
              );
            } else {
              _replaceAcademyCourse(course, onSave);
            }
            Navigator.pop(dialogContext);
          },
          child: const Text('Save course'),
        ),
      ],
    ),
  );
}

Future<void> _showAcademyModuleEditor(
  BuildContext context, {
  required LocalAppData data,
  required AcademyCourse course,
  required ValueChanged<LocalAppData> onSave,
  AcademyModule? existing,
}) async {
  final formKey = GlobalKey<FormState>();
  final title = TextEditingController(text: existing?.title ?? '');
  final description = TextEditingController(text: existing?.description ?? '');
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      title: Text(existing == null ? 'Add module' : 'Edit module'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _TextField(
                  controller: title,
                  label: 'Module title',
                  requiredField: true,
                ),
                _TextField(
                  controller: description,
                  label: 'Module description',
                  maxLines: 4,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!_checkForm(formKey)) return;
            final module = existing == null
                ? AcademyModule(
                    id: _newId(),
                    title: title.text.trim(),
                    description: description.text.trim(),
                  )
                : existing.copyWith(
                    title: title.text.trim(),
                    description: description.text.trim(),
                  );
            final modules = existing == null
                ? [...course.modules, module]
                : course.modules
                      .map((item) => item.id == module.id ? module : item)
                      .toList();
            _replaceAcademyCourse(course.copyWith(modules: modules), onSave);
            Navigator.pop(dialogContext);
          },
          child: const Text('Save module'),
        ),
      ],
    ),
  );
}

Future<bool> _confirmAcademyDeletion(
  BuildContext context, {
  required String title,
  required String message,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    ) ??
    false;

Future<void> _deleteAcademyCourse(
  BuildContext context, {
  required LocalAppData data,
  required AcademyCourse course,
  required ValueChanged<LocalAppData> onSave,
}) async {
  final confirmed = await _confirmAcademyDeletion(
    context,
    title: 'Delete course?',
    message:
        'Delete "${course.title}" and all ${course.modules.length} modules '
        'inside it?',
  );
  if (!confirmed) return;
  final latest = _readData();
  onSave(
    latest.copyWith(
      academyCourses: latest.academyCourses
          .where((item) => item.id != course.id)
          .toList(),
    ),
  );
}

Future<void> _deleteAcademyModule(
  BuildContext context, {
  required LocalAppData data,
  required AcademyCourse course,
  required AcademyModule module,
  required ValueChanged<LocalAppData> onSave,
}) async {
  final confirmed = await _confirmAcademyDeletion(
    context,
    title: 'Delete module?',
    message: 'Delete "${module.title}" from "${course.title}"?',
  );
  if (!confirmed) return;
  _replaceAcademyCourse(
    course.copyWith(
      modules: course.modules.where((item) => item.id != module.id).toList(),
    ),
    onSave,
  );
}

Future<void> _showTaskEditor(
  BuildContext context, {
  required LocalAppData data,
  required ValueChanged<LocalAppData> onSave,
  TaskItem? existing,
}) async {
  final formKey = GlobalKey<FormState>();
  final title = TextEditingController(text: existing?.title ?? '');
  final description = TextEditingController(text: existing?.description ?? '');
  final safety = TextEditingController(text: existing?.safety ?? '');
  final category = TextEditingController(text: existing?.category ?? 'General');
  final xp = TextEditingController(text: '${existing?.xp ?? 50}');
  final minLevel = TextEditingController(
    text: '${existing?.minimumLevel ?? 1}',
  );
  final weight = TextEditingController(
    text: _formatWeight(existing?.weight ?? 1),
  );
  final cooldown = TextEditingController(
    text: '${existing?.cooldownHours ?? 0}',
  );
  final dailyLimit = TextEditingController(
    text: '${existing?.dailyLimit ?? 0}',
  );
  final duration = TextEditingController(
    text: '${existing?.durationMinutes ?? 30}',
  );
  final penalty = TextEditingController(text: '${existing?.penaltyXp ?? 0}');
  final rewardText = TextEditingController(text: existing?.reward ?? '');
  var intensity = existing?.intensity ?? 1;
  final extras = _TaskExtras.from(existing);
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        scrollable: true,
        title: Text(existing == null ? 'Create sissy task' : 'Edit sissy task'),
        content: SizedBox(
          width: 480,
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _TextField(
                    controller: title,
                    label: 'Sissy task title',
                    requiredField: true,
                  ),
                  _TextField(
                    controller: description,
                    label: 'Sissy task description',
                    maxLines: 3,
                  ),
                  _TextField(
                    controller: safety,
                    label: 'Safety (shown separately)',
                    maxLines: 2,
                  ),
                  _TextField(controller: category, label: 'Category'),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    isExpanded: true,
                    initialValue: intensity,
                    decoration: const InputDecoration(
                      labelText: 'Intensity (1-5)',
                    ),
                    items: [
                      for (var value = 1; value <= 5; value++)
                        DropdownMenuItem(value: value, child: Text('$value')),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setDialogState(() => intensity = value);
                      }
                    },
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: _TextField(
                          controller: xp,
                          label: 'XP reward',
                          numeric: true,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _TextField(
                          controller: minLevel,
                          label: 'Minimum level',
                          numeric: true,
                          minimumValue: 1,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: _TextField(
                          controller: weight,
                          label: 'Selection weight',
                          numeric: true,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _TextField(
                          controller: cooldown,
                          label: 'Cooldown (hours)',
                          numeric: true,
                        ),
                      ),
                    ],
                  ),
                  _TextField(
                    controller: dailyLimit,
                    label: 'Daily limit (0 = unlimited)',
                    numeric: true,
                  ),
                  _TextField(
                    controller: duration,
                    label: 'Time limit (minutes)',
                    numeric: true,
                    minimumValue: 1,
                  ),
                  _TextField(
                    controller: penalty,
                    label: 'Expiry penalty (XP)',
                    numeric: true,
                  ),
                  _TextField(
                    controller: rewardText,
                    label: 'Alternative reward (optional)',
                  ),
                  _TaskExtrasEditor(
                    extras: extras,
                    tasks: data.tasks,
                    selfId: existing?.id,
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (!_checkForm(formKey)) return;
              final item = TaskItem(
                id: existing?.id ?? _newId(),
                title: title.text.trim(),
                description: description.text.trim(),
                safety: safety.text.trim(),
                category: category.text.trim().isEmpty
                    ? 'General'
                    : category.text.trim(),
                intensity: intensity,
                minimumLevel: int.parse(minLevel.text),
                xp: int.parse(xp.text),
                weight: double.parse(weight.text.replaceAll(',', '.')),
                cooldownHours: int.parse(cooldown.text),
                dailyLimit: int.parse(dailyLimit.text),
                enabled: existing?.enabled ?? true,
                durationMinutes: int.parse(duration.text),
                penaltyXp: int.parse(penalty.text),
                reward: rewardText.text.trim(),
                scheduleDays: (extras.days.toList()..sort()),
                scheduleTime: extras.days.isEmpty ? '' : extras.time,
                proof: extras.proof,
                proofMinutes: extras.proof == 'timer' ? extras.proofMinutes : 0,
                nextTaskId: extras.nextTaskId,
                toyPattern: extras.toyPattern,
                toyMinutes: extras.toyPattern.isEmpty ? 0 : extras.toyMinutes,
              );
              if (existing == null) {
                final latest = _readData();
                onSave(latest.copyWith(tasks: [...latest.tasks, item]));
              } else {
                _replaceTask(item, onSave);
              }
              Navigator.pop(dialogContext);
            },
            child: const Text('Save sissy task'),
          ),
        ],
      ),
    ),
  );
}

/// What is wrong with pasted or picked JSON, without the parser's own terms.
String _jsonProblem(FormatException error) => error.source == null
    ? error.message
    : 'This is not valid JSON. Check the commas, quotes and brackets.';

/// Whether every field is fine; otherwise scrolls to the first wrong one.
bool _checkForm(GlobalKey<FormState> form) {
  final wrong = form.currentState!.validateGranularly();
  if (wrong.isEmpty) return true;
  Scrollable.ensureVisible(wrong.first.context, alignment: .5);
  return false;
}

class _TextField extends StatelessWidget {
  const _TextField({
    required this.controller,
    required this.label,
    this.requiredField = false,
    this.numeric = false,
    this.minimumValue,
    this.maxLines = 1,
  });

  final TextEditingController controller;
  final String label;
  final bool requiredField;
  final bool numeric;
  final int? minimumValue;
  final int maxLines;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: TextFormField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: numeric ? TextInputType.number : TextInputType.text,
      decoration: InputDecoration(labelText: label),
      validator: (value) {
        if (requiredField && (value == null || value.trim().isEmpty)) {
          return 'Required';
        }
        if (label == 'Selection weight') {
          final parsed = double.tryParse((value ?? '').replaceAll(',', '.'));
          if (parsed == null || parsed <= 0) {
            return 'Enter a number greater than zero (e.g. 1 or 0.8)';
          }
          return null;
        }
        if (numeric) {
          final parsed = int.tryParse(value ?? '');
          if (parsed == null || parsed < 0) {
            return 'Enter a whole number (0 or more)';
          }
          if (minimumValue != null && parsed < minimumValue!) {
            return 'Must be at least $minimumValue';
          }
        }
        return null;
      },
    ),
  );
}

Future<void> _showImportDialog(
  BuildContext context,
  LocalAppData data,
  ValueChanged<LocalAppData> onSave,
  ValueChanged<String> onNotify,
) async {
  final controller = TextEditingController();
  var updateExisting = true;
  String? error;
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        // Scrolls in short windows, where the form would not fit.
        scrollable: true,
        title: const Text('Import sissy tasks from JSON'),
        content: SizedBox(
          width: 540,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Paste a JSON array of sissy tasks or choose a file. Each object needs a title. IDs in the file are ignored.',
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () async {
                  try {
                    final file = await FilePicker.pickFile(
                      type: FileType.custom,
                      allowedExtensions: const ['json', 'txt'],
                    );
                    if (file == null) return;
                    final bytes = await file.readAsBytes();
                    controller.text = utf8.decode(bytes, allowMalformed: true);
                  } on PlatformException catch (error) {
                    onNotify('Could not open the file picker: $error');
                  }
                },
                child: const Text('Choose JSON file…'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                minLines: 6,
                maxLines: 12,
                decoration: InputDecoration(
                  hintText: '[{"title":"Example","xp":50}]',
                  alignLabelWithHint: true,
                  errorText: error,
                  errorMaxLines: 4,
                ),
              ),
              const SizedBox(height: 6),
              Material(
                type: MaterialType.transparency,
                child: CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: updateExisting,
                  onChanged: (value) =>
                      setDialogState(() => updateExisting = value ?? true),
                  title: const Text('Update tasks that already exist'),
                  subtitle: const Text(
                    'Same title = same task: its description, numbers and '
                    'category are refreshed; on/off state and history are kept.',
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              try {
                final decoded = jsonDecode(controller.text);
                if (decoded is! List) {
                  throw const FormatException('Expected a JSON array.');
                }
                final current = _readData();
                final imported = <TaskItem>[];
                final existing = {
                  for (final task in current.tasks)
                    task.title.trim().toLowerCase(): task,
                };
                final seen = <String>{};
                final updates = <String, TaskItem>{};
                var skipped = 0;
                for (final value in decoded) {
                  if (value is! Map ||
                      value['title'] is! String ||
                      (value['title'] as String).trim().isEmpty) {
                    throw const FormatException(
                      'Every task must be an object with a non-empty title.',
                    );
                  }
                  final json = Map<String, dynamic>.from(value);
                  json['id'] = _newId();
                  final task = TaskItem.fromJson(json);
                  if (task.xp < 0 ||
                      task.weight <= 0 ||
                      task.intensity < 1 ||
                      task.intensity > 5 ||
                      task.minimumLevel < 1 ||
                      task.cooldownHours < 0 ||
                      task.dailyLimit < 0 ||
                      task.durationMinutes < 1 ||
                      task.penaltyXp < 0) {
                    throw const FormatException(
                      'Task numbers are outside the allowed range.',
                    );
                  }
                  final key = task.title.trim().toLowerCase();
                  if (!seen.add(key)) continue;
                  final old = existing[key];
                  if (old == null) {
                    imported.add(task);
                  } else if (updateExisting) {
                    updates[old.id] = TaskItem.fromJson({
                      ...task.toJson(),
                      'id': old.id,
                      'enabled': old.enabled,
                    });
                  } else {
                    skipped++;
                  }
                }
                onSave(
                  current.copyWith(
                    tasks: [
                      for (final task in current.tasks)
                        updates[task.id] ?? task,
                      ...imported,
                    ],
                  ),
                );
                Navigator.pop(dialogContext);
                onNotify(
                  [
                    '${imported.length} task(s) added',
                    if (updates.isNotEmpty) '${updates.length} updated',
                    if (skipped > 0) '$skipped already in your library skipped',
                  ].join(' · '),
                );
              } on FormatException catch (e) {
                setDialogState(() => error = _jsonProblem(e));
              } on TypeError catch (e) {
                setDialogState(() => error = 'Invalid field type ($e).');
              }
            },
            child: const Text('Import'),
          ),
        ],
      ),
    ),
  );
}

Future<void> _confirmDeleteTask(
  BuildContext context,
  LocalAppData data,
  TaskItem task,
  ValueChanged<LocalAppData> onSave,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Delete this sissy task?'),
      content: Text('“${task.title}” will be removed from your task library.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (confirmed == true) {
    final latest = _readData();
    onSave(
      latest.copyWith(
        tasks: latest.tasks.where((item) => item.id != task.id).toList(),
      ),
    );
  }
}

Future<void> _showPhraseEditor(
  BuildContext context,
  LocalAppData data,
  ValueChanged<LocalAppData> onSave, {
  UserPhrase? existing,
}) async {
  final controller = TextEditingController(text: existing?.text ?? '');
  final levelController = TextEditingController(
    text: '${existing?.minimumLevel ?? 1}',
  );
  final categoryController = TextEditingController(
    text: existing?.category ?? 'General',
  );
  var intensity = existing?.intensity ?? 1;
  var banner = existing?.showInBanner ?? true;
  var reminder = existing?.showInNotification ?? true;
  final formKey = GlobalKey<FormState>();
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        scrollable: true,
        title: Text(
          existing == null ? 'Write a dirty phrase' : 'Edit dirty phrase',
        ),
        content: SizedBox(
          width: 460,
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _TextField(
                    controller: controller,
                    label: 'Dirty phrase',
                    requiredField: true,
                  ),
                  _TextField(controller: categoryController, label: 'Category'),
                  Row(
                    children: [
                      Expanded(
                        child: _TextField(
                          controller: levelController,
                          label: 'Minimum level',
                          numeric: true,
                          minimumValue: 1,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: DropdownButtonFormField<int>(
                            isExpanded: true,
                            initialValue: intensity,
                            dropdownColor: _menuColor,
                            decoration: const InputDecoration(
                              labelText: 'Intensity (1-5)',
                            ),
                            items: [
                              for (var value = 1; value <= 5; value++)
                                DropdownMenuItem(
                                  value: value,
                                  child: Text('$value'),
                                ),
                            ],
                            onChanged: (value) =>
                                setDialogState(() => intensity = value ?? 1),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Material(
                    type: MaterialType.transparency,
                    child: Column(
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Show in dashboard banner'),
                          value: banner,
                          onChanged: (value) =>
                              setDialogState(() => banner = value),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Use for reminders'),
                          value: reminder,
                          onChanged: (value) =>
                              setDialogState(() => reminder = value),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (!_checkForm(formKey)) return;
              final phrase = UserPhrase(
                id: existing?.id ?? _newId(),
                text: controller.text.trim(),
                enabled: existing?.enabled ?? true,
                minimumLevel: int.parse(levelController.text),
                category: categoryController.text.trim().isEmpty
                    ? 'General'
                    : categoryController.text.trim(),
                intensity: intensity,
                weight: existing?.weight ?? 1,
                windowStartMinute: existing?.windowStartMinute,
                windowEndMinute: existing?.windowEndMinute,
                showInBanner: banner,
                showInNotification: reminder,
              );
              final current = _readData();
              onSave(
                current.copyWith(
                  phrases: existing == null
                      ? [...current.phrases, phrase]
                      : [
                          for (final item in current.phrases)
                            item.id == phrase.id ? phrase : item,
                        ],
                ),
              );
              Navigator.pop(dialogContext);
            },
            child: Text(
              existing == null ? 'Save dirty phrase' : 'Update dirty phrase',
            ),
          ),
        ],
      ),
    ),
  );
}

Future<void> _showPhraseJsonDialog(
  BuildContext context,
  LocalAppData data,
  ValueChanged<LocalAppData> onSave,
  ValueChanged<String> onNotify,
) async {
  final controller = TextEditingController();
  String? error;
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        scrollable: true,
        title: const Text('Import dirty phrases from JSON'),
        content: SizedBox(
          width: 540,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Paste a JSON array of dirty phrases with non-empty text. Input IDs are ignored; existing phrases are kept.',
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () async {
                  try {
                    final file = await FilePicker.pickFile(
                      type: FileType.custom,
                      allowedExtensions: const ['json', 'txt'],
                    );
                    if (file == null) return;
                    controller.text = utf8.decode(
                      await file.readAsBytes(),
                      allowMalformed: true,
                    );
                  } on PlatformException catch (error) {
                    onNotify('Could not open the file picker: $error');
                  }
                },
                child: const Text('Choose JSON file…'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                minLines: 6,
                maxLines: 12,
                decoration: InputDecoration(
                  errorText: error,
                  errorMaxLines: 4,
                  hintText: '[{"text":"Your own phrase","minimum_level":1}]',
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              try {
                final decoded = jsonDecode(controller.text);
                if (decoded is! List) {
                  throw const FormatException('Expected a JSON array.');
                }
                final current = _readData();
                final imported = <UserPhrase>[];
                final known = {
                  for (final item in current.phrases)
                    item.text.trim().toLowerCase(),
                };
                var skipped = 0;
                for (final value in decoded) {
                  if (value is! Map ||
                      value['text'] is! String ||
                      (value['text'] as String).trim().isEmpty) {
                    throw const FormatException(
                      'Every phrase must have non-empty text.',
                    );
                  }
                  final json = Map<String, dynamic>.from(value);
                  json['id'] = _newId();
                  final phrase = UserPhrase.fromJson(json);
                  if (phrase.minimumLevel < 1) {
                    throw const FormatException(
                      'Minimum level must be at least one.',
                    );
                  }
                  if (!known.add(phrase.text.trim().toLowerCase())) {
                    skipped++;
                    continue;
                  }
                  imported.add(phrase);
                }
                onSave(
                  current.copyWith(phrases: [...current.phrases, ...imported]),
                );
                Navigator.pop(dialogContext);
                onNotify(
                  '${imported.length} phrase(s) imported'
                  '${skipped == 0 ? '' : ' · $skipped duplicate(s) skipped'}.',
                );
              } on FormatException catch (e) {
                setDialogState(() => error = _jsonProblem(e));
              } on TypeError catch (e) {
                setDialogState(() => error = 'Invalid field type ($e).');
              }
            },
            child: const Text('Import'),
          ),
        ],
      ),
    ),
  );
}

Future<void> _showPhraseExportDialog(
  BuildContext context,
  LocalAppData data,
  ValueChanged<String> onNotify,
) async {
  final controller = TextEditingController(
    text: const JsonEncoder.withIndent('  ')
        .convert(data.phrases.map((phrase) => phrase.toJson()).toList()),
  );
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      title: const Text('Export your dirty phrases'),
      content: SizedBox(
        width: 540,
        child: TextField(
          controller: controller,
          readOnly: true,
          minLines: 8,
          maxLines: 14,
          decoration: const InputDecoration(
            alignLabelWithHint: true,
            helperText: 'Copy this JSON to save or transfer your phrases.',
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Close'),
        ),
        FilledButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: controller.text));
            if (!dialogContext.mounted) return;
            Navigator.pop(dialogContext);
            onNotify('Phrase JSON copied to the clipboard.');
          },
          child: const Text('Copy JSON'),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// Sissy Academy save import (read-only; see sissy_academy_import.dart).

LocalAppData _applySissyAcademyImport(
  LocalAppData data,
  SissyAcademyProfile profile,
) {
  final newXpIds = [
    for (final item in profile.classes)
      if (item.completed && !data.sissyAcademyXpClassIds.contains(item.id))
        item.id,
  ];
  var sessions = data.sessions;
  final lockedSince = profile.lockedSince;
  if (lockedSince != null &&
      data.activeSession == null &&
      !sessions.any((s) => s.startedAt.isAtSameMomentAs(lockedSince))) {
    sessions = [...sessions, ManualSession(startedAt: lockedSince)];
  }
  return data.copyWith(
    sissyAcademy: profile,
    sissyAcademyXpClassIds: [...data.sissyAcademyXpClassIds, ...newXpIds],
    xp: data.xp + newXpIds.length * sissyAcademyXpPerClass,
    sessions: sessions,
    profileName: data.profileName.isEmpty && profile.playerName.isNotEmpty
        ? profile.playerName
        : null,
  );
}

Future<void> _importSissyAcademySave(
  BuildContext context,
  LocalAppData data,
  ValueChanged<LocalAppData> onSave,
  ValueChanged<String> onNotify,
) async {
  final controller = TextEditingController();
  final raw = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      title: const Text('Import Sissy Academy save'),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Choose the exported save file (game_save_*.json) or paste its '
              'contents. Only your progress is kept: degrees, classes, '
              'credits, check-ins, chastity lock and your own goals. Chat '
              'memories, notifications and account data are ignored.',
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () async {
                try {
                  final file = await FilePicker.pickFile(
                    type: FileType.custom,
                    allowedExtensions: const ['json', 'txt'],
                  );
                  if (file == null) return;
                  final bytes = await file.readAsBytes();
                  if (bytes.length > 10 * 1024 * 1024) {
                    onNotify('The save file is larger than 10 MB.');
                    return;
                  }
                  controller.text = utf8.decode(bytes, allowMalformed: true);
                } on PlatformException catch (error) {
                  onNotify('Could not open the file picker: $error');
                }
              },
              child: const Text('Choose save file…'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              minLines: 5,
              maxLines: 10,
              decoration: const InputDecoration(
                hintText: '…or paste the save JSON here',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, controller.text),
          child: const Text('Preview import'),
        ),
      ],
    ),
  );
  if (raw == null || raw.trim().isEmpty || !context.mounted) return;
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException catch (error) {
    onNotify('Import failed: ${_jsonProblem(error)}');
    return;
  }
  await _previewSissyAcademyImport(context, decoded, onSave, onNotify);
}

/// Shows what a Sissy Academy save contains and applies it after confirmation.
Future<void> _previewSissyAcademyImport(
  BuildContext context,
  Object? decoded,
  ValueChanged<LocalAppData> onSave,
  ValueChanged<String> onNotify,
) async {
  final data = _readData();
  final SissyAcademyProfile profile;
  try {
    profile = parseSissyAcademySave(decoded, DateTime.now());
  } on FormatException catch (error) {
    onNotify('Import failed: ${_jsonProblem(error)}');
    return;
  } on TypeError catch (error) {
    onNotify('Import failed: unexpected save format ($error).');
    return;
  }

  final newXpClasses = profile.classes
      .where(
        (item) =>
            item.completed && !data.sissyAcademyXpClassIds.contains(item.id),
      )
      .length;
  final lockedSince = profile.lockedSince;
  final active = data.activeSession;
  final sessionLine = lockedSince == null
      ? 'No chastity lock found in the save.'
      : active == null
      ? 'Start a chastity session from ${_formatDate(lockedSince)}.'
      : 'Keep your current session (started ${_formatDate(active.startedAt)}); '
            'the save lock from ${_formatDate(lockedSince)} is only shown.';

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(
        profile.playerName.isEmpty
            ? 'Save found'
            : 'Save found · ${profile.playerName}',
      ),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${profile.degrees.length} degrees · ${profile.courses.length} courses · '
              '${profile.completedClasses}/${profile.classes.length} classes completed',
            ),
            Text(
              '${_formatCredits(profile.credits)} credits · '
              '${profile.checkInStreak}-day check-in streak · '
              '${profile.goals.length} goals',
            ),
            const SizedBox(height: 12),
            Text(
              newXpClasses == 0
                  ? 'No new completed classes · no XP added.'
                  : '+${newXpClasses * sissyAcademyXpPerClass} XP for '
                        '$newXpClasses newly completed class(es).',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(sessionLine),
            if (data.profileName.isEmpty && profile.playerName.isNotEmpty)
              Text('Profile name will be set to ${profile.playerName}.'),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Import'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  onSave(_applySissyAcademyImport(_readData(), profile));
  onNotify(
    newXpClasses == 0
        ? 'Sissy Academy save imported.'
        : 'Sissy Academy save imported · +${newXpClasses * sissyAcademyXpPerClass} XP',
  );
}

String _formatCredits(double value) => value == value.roundToDouble()
    ? '${value.round()}'
    : value.toStringAsFixed(1);

class _SissyAcademyPanel extends StatelessWidget {
  const _SissyAcademyPanel({required this.profile});

  final SissyAcademyProfile profile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final classes = [...profile.classes]
      ..sort((a, b) {
        if (a.completed != b.completed) return a.completed ? 1 : -1;
        return prettySaId(a.id).compareTo(prettySaId(b.id));
      });
    return _Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Sissy Academy progress', style: theme.titleLarge),
              const _Tag(label: 'IMPORTED'),
              if (profile.gameVersion.isNotEmpty)
                _Tag(label: 'GAME v${profile.gameVersion}'),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Read-only copy of your save · imported ${_formatDate(profile.importedAt)}',
            style: theme.bodySmall,
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _MetricCard(label: 'Degrees', value: '${profile.degrees.length}'),
              _MetricCard(
                label: 'Classes completed',
                value:
                    '${profile.completedClasses} / ${profile.classes.length}',
              ),
              _MetricCard(
                label: 'Courses joined',
                value: '${profile.courses.length}',
              ),
              _MetricCard(
                label: 'Credits',
                value: _formatCredits(profile.credits),
              ),
              _MetricCard(
                label: 'Check-in streak',
                value: '${profile.checkInStreak} days',
              ),
              _MetricCard(
                label: 'Tasks done',
                value: '${profile.tasksCompleted}',
              ),
              if (profile.locktoberDays > 0)
                _MetricCard(
                  label: 'Locktober',
                  value:
                      'Day ${profile.locktoberCheckIns} / ${profile.locktoberDays}',
                ),
            ],
          ),
          const SizedBox(height: 18),
          Text('Classes', style: theme.titleMedium),
          const SizedBox(height: 6),
          for (final item in classes)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          prettySaId(item.id),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          'Attended ${item.timesAttended}×'
                          '${item.lastAttendedAt == null ? '' : ' · last ${_formatDate(item.lastAttendedAt!.toLocal())}'}',
                          style: theme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  _Tag(label: item.completed ? 'COMPLETED' : 'IN PROGRESS'),
                ],
              ),
            ),
          const SizedBox(height: 14),
          Text('Degrees', style: theme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final id in profile.degrees) _Tag(label: prettySaId(id)),
            ],
          ),
          if (profile.clubs.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text('Clubs', style: theme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final id in profile.clubs) _Tag(label: prettySaId(id)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Dark-glass hub components.

/// UI art files found in assets/ui/ (loaded once at start-up).
Set<String> _uiAssets = const {};

/// Built-in artwork sets (folders under assets/ui/).
const _artSets = <String, String>{
  'places': 'Places',
  'objects': 'Objects',
  'sluts': 'Sluts',
};

/// Current artwork set; set by the shell from the saved settings.
String _artSet = 'places';

/// Whether decorative motion is on (setting + OS reduce-motion); set by the shell.
bool get _motion => sagittarixMotion;
set _motion(bool value) => sagittarixMotion = value;

/// Reads the shell's latest data (for flows that await dialogs or pages).
LocalAppData Function() _readData = () => const LocalAppData();

Duration _ms(int milliseconds) => sagittarixMs(milliseconds);

/// A custom file in assets/ui/ wins over the selected built-in set.
String? _uiAsset(String name) {
  for (final dir in ['assets/ui', 'assets/ui/$_artSet']) {
    for (final ext in const ['webp', 'png', 'jpg', 'jpeg']) {
      final path = '$dir/$name.$ext';
      if (_uiAssets.contains(path)) return path;
    }
  }
  return null;
}

String _formatLock(Duration duration) {
  final days = duration.inDays;
  final hours = duration.inHours.remainder(24).toString().padLeft(2, '0');
  final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
  return days > 0 ? '${days}d ${hours}h' : '${hours}h ${minutes}m';
}

/// An image slot: shows `assets/ui/<name>.(webp|png|jpg)` when present,
/// otherwise a striped placeholder naming the expected file.
class _ArtSlot extends StatelessWidget {
  const _ArtSlot({
    required this.name,
    required this.aspectRatio,
    this.radius = 16,
    this.fallback,
  });

  /// Used when [name] has no file yet.
  final String? fallback;
  final String name;
  final double aspectRatio;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final asset =
        _uiAsset(name) ?? (fallback == null ? null : _uiAsset(fallback!));
    return AspectRatio(
      aspectRatio: aspectRatio,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: asset != null
            ? Image.asset(asset, fit: BoxFit.cover)
            : CustomPaint(
                painter: const _StripePainter(),
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: const Color(0x2EFFFFFF)),
                    borderRadius: BorderRadius.circular(radius),
                  ),
                  alignment: Alignment.bottomLeft,
                  padding: const EdgeInsets.all(10),
                  child: Text(
                    'assets/ui/$name.png',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF8C88A0),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _LevelRing extends StatelessWidget {
  const _LevelRing({required this.level, required this.progress});

  final int level;
  final double progress;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 108,
    height: 108,
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: progress.clamp(0, 1).toDouble()),
      duration: _ms(1200),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) =>
          CustomPaint(painter: _RingPainter(v, _accent), child: child),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Lv $level',
              style: const TextStyle(
                color: _ink,
                fontSize: 24,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              '${(progress * 500).round()} / 500',
              style: const TextStyle(color: _muted, fontSize: 11),
            ),
          ],
        ),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.value, this.color);

  final double value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(8);
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..color = const Color(0x14FFFFFF),
    );
    if (value <= 0) return;
    final sweep = math.pi * 2 * value;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12
        ..strokeCap = StrokeCap.round
        ..color = color.withValues(alpha: .45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawArc(
      rect,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.value != value || oldDelegate.color != color;
}

class _HubHero extends StatelessWidget {
  const _HubHero({
    required this.data,
    required this.current,
    required this.phrase,
    required this.saving,
    required this.onSave,
    required this.onNavigate,
    required this.onNotify,
  });

  final LocalAppData data;
  final TaskItem? current;
  final UserPhrase? phrase;
  final bool saving;
  final Future<bool> Function(LocalAppData) onSave;
  final ValueChanged<AppSection> onNavigate;
  final ValueChanged<String> onNotify;

  Future<void> _spin(BuildContext context) async {
    final task = _domQueuedTask(data) ?? _pickTask(data);
    if (task == null) {
      onNotify('No eligible tasks are available.');
      return;
    }
    await _showSpinDialog(context, data, task);
    onSave(
      _readData().copyWith(
        assignedTaskId: task.id,
        taskStartedAt: DateTime.now(),
        clearNextTaskAt: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final task = current;
    final eyebrow = task == null
        ? "TODAY'S MAIN EVENT"
        : 'ACTIVE TASK · ${task.category.toUpperCase()} · INTENSITY ${task.intensity}/5';
    final headline =
        task?.title ??
        (data.globalPause
            ? 'Tasks are paused'
            : data.tasks.isEmpty
            ? 'Your task list is empty'
            : 'Ready for your next task, darling?');
    final message = data.globalPause
        ? 'Resume task assignment in Slut Settings when you are ready.'
        : data.tasks.isEmpty
        ? 'Create your own tasks or import a task list as JSON.'
        : data.nextTaskAt != null
        ? 'Next task arrives at ${_formatDate(data.nextTaskAt!)}. Or spin now.'
        : 'Spin the wheel to roll a task from your own library. Beat the timer for XP; let it expire and you lose some.';

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            _LevelRing(level: data.level, progress: data.xpInLevel / 500),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    eyebrow,
                    style: TextStyle(
                      color: _pink,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    headline,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 26,
                      height: 1.15,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (task != null) ...[
          if (data.taskStartedAt != null)
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(
                  _formatTaskCountdown(
                    _taskClockStart(data, DateTime.now())!
                        .add(Duration(minutes: task.durationMinutes))
                        .difference(DateTime.now()),
                  ),
                  style: TextStyle(
                    fontFamily: _mono,
                    fontSize: 32,
                    fontWeight: FontWeight.w700,
                    color: _accent,
                    shadows: [
                      Shadow(
                        color: _accent.withValues(alpha: .6),
                        blurRadius: 18,
                      ),
                    ],
                  ),
                ),
                Text(
                  '+${task.xp} XP · lose up to ${task.penaltyXp} XP on skip or expiry',
                  style: const TextStyle(color: _muted),
                ),
                if (data.globalPause)
                  const Text(
                    'Tasks are paused, the clock is stopped.',
                    style: TextStyle(color: _muted),
                  ),
              ],
            ),
          if (task.description.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(task.description, style: const TextStyle(color: _muted)),
          ],
          if (task.safety.isNotEmpty) ...[
            const SizedBox(height: 6),
            _SafetyNote(task.safety),
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed:
                    data.globalPause || saving || _proofWait(data, task) != null
                    ? null
                    : () => _completeWithProof(
                        context,
                        data,
                        task,
                        onSave,
                        onNotify,
                      ),
                child: Text(
                  _proofWait(data, task) ??
                      (task.proof == 'photo'
                          ? 'Complete with photo'
                          : task.reward.isEmpty
                          ? 'Complete task'
                          : 'Complete for XP'),
                ),
              ),
              if (task.reward.isNotEmpty)
                OutlinedButton(
                  onPressed:
                      data.globalPause ||
                          saving ||
                          _proofWait(data, task) != null
                      ? null
                      : () => _completeWithProof(
                          context,
                          data,
                          task,
                          onSave,
                          onNotify,
                          chooseReward: true,
                        ),
                  child: Text('Complete for ${task.reward}'),
                ),
              if (task.toyPattern.isNotEmpty && data.devicesEnabled)
                OutlinedButton.icon(
                  onPressed: () => _openToyControl(
                    context,
                    pattern: task.toyPattern,
                    minutes: task.toyMinutes,
                  ),
                  icon: const Icon(Icons.vibration_rounded, size: 18),
                  label: Text(
                    'Toy: ${_ToyPattern.values.where((p) => p.name == task.toyPattern).firstOrNull?.title ?? task.toyPattern}'
                    '${task.toyMinutes > 0 ? ' · ${task.toyMinutes} min' : ''}',
                  ),
                ),
              OutlinedButton(
                onPressed: saving
                    ? null
                    : () => _recordTask(
                        data,
                        task,
                        TaskOutcome.skipped,
                        onSave,
                        onNotify,
                      ),
                child: const Text('Skip sissy task'),
              ),
              TextButton(
                onPressed: () => onNavigate(AppSection.tasks),
                child: const Text('Choose another'),
              ),
            ],
          ),
        ] else ...[
          Text(message, style: const TextStyle(color: _muted, height: 1.5)),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              _Pulse(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 26,
                      vertical: 18,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  onPressed: data.globalPause
                      ? null
                      : data.tasks.isEmpty
                      ? () => onNavigate(AppSection.tasks)
                      : () => _spin(context),
                  child: Text(
                    data.tasks.isEmpty ? 'Open tasks' : 'Spin the task wheel',
                  ),
                ),
              ),
              if (phrase != null)
                OutlinedButton(
                  onPressed: () => onNotify(
                    data.neutralMode
                        ? 'A new reminder is ready.'
                        : phrase!.text,
                  ),
                  child: const Text("Today's phrase"),
                ),
            ],
          ),
        ],
      ],
    );

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _glass,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: _glassBorder),
        boxShadow: _glow(.14, 48),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          const art = _ArtSlot(name: 'hero', aspectRatio: 16 / 9, radius: 18);
          if (constraints.maxWidth < 760) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [art, const SizedBox(height: 20), content],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Expanded(flex: 5, child: art),
              const SizedBox(width: 26),
              Expanded(flex: 6, child: content),
            ],
          );
        },
      ),
    );
  }
}

class _HubStat extends StatelessWidget {
  const _HubStat({
    required this.label,
    required this.value,
    required this.sub,
    required this.icon,
    this.child,
  });

  final IconData icon;
  final String label;
  final String value;
  final String sub;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: _glassBox(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: _accent.withValues(alpha: .15),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _accent.withValues(alpha: .4)),
            boxShadow: _glow(.25, 16),
          ),
          child: Icon(icon, size: 18, color: _pink),
        ),
        const SizedBox(height: 12),
        Text(label, style: const TextStyle(color: _muted, fontSize: 13)),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: _ink,
            fontSize: 26,
            fontWeight: FontWeight.w800,
            letterSpacing: -.4,
          ),
        ),
        Text(
          sub,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: _muted, fontSize: 12),
        ),
        if (child != null) ...[const SizedBox(height: 12), child!],
      ],
    ),
  );
}

class _WeekDots extends StatelessWidget {
  const _WeekDots({required this.met});

  final List<bool> met;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < met.length; i++) ...[
        if (i > 0) const SizedBox(width: 5),
        Expanded(
          child: Container(
            height: 8,
            decoration: BoxDecoration(
              color: met[i] ? _accent : const Color(0x14FFFFFF),
              borderRadius: BorderRadius.circular(4),
              boxShadow: met[i] ? _glow(.5, 8) : null,
            ),
          ),
        ),
      ],
    ],
  );
}

class _GameCard extends StatefulWidget {
  const _GameCard({
    required this.art,
    required this.title,
    required this.tag,
    required this.description,
    required this.onTap,
  });

  final String art;
  final String title;
  final String tag;
  final String description;
  final VoidCallback onTap;

  @override
  State<_GameCard> createState() => _GameCardState();
}

class _GameCardState extends State<_GameCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hover = true),
    onExit: (_) => setState(() => _hover = false),
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(22),
        child: AnimatedContainer(
          duration: _ms(180),
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(
            0,
            _hover && _motion ? -5 : 0,
            0,
          ),
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 18),
          decoration: BoxDecoration(
            color: _glass,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: _hover ? _accent.withValues(alpha: .55) : _glassBorder,
            ),
            boxShadow: _hover ? _glow(.28, 28) : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ArtSlot(
                name: widget.art,
                aspectRatio: 16 / 10,
                radius: 14,
                fallback: const {
                  'card_library': 'hero',
                  'card_training': 'card_progress',
                }[widget.art],
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _Tag(label: widget.tag),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: SizedBox(
                  height: 42,
                  child: Text(
                    widget.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 14,
                      height: 1.45,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _HubCard extends StatelessWidget {
  const _HubCard({required this.title, required this.child, this.trailing});

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: _glassBox(radius: const BorderRadius.all(Radius.circular(22))),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            ?trailing,
          ],
        ),
        const SizedBox(height: 14),
        child,
      ],
    ),
  );
}

class _QuestRow extends StatelessWidget {
  const _QuestRow({
    required this.label,
    required this.value,
    required this.trailing,
  });

  final String label;
  final double value;
  final String trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14),
              ),
            ),
            Text(trailing, style: const TextStyle(color: _muted, fontSize: 13)),
          ],
        ),
        const SizedBox(height: 6),
        _SegBar(value: value, height: 6),
      ],
    ),
  );
}

class _CounterRow extends StatelessWidget {
  const _CounterRow({
    required this.label,
    required this.value,
    required this.onIncrement,
  });

  final String label;
  final int value;
  final VoidCallback onIncrement;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(color: _muted, fontSize: 13)),
              Text(
                '$value today',
                style: const TextStyle(
                  color: _ink,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
        OutlinedButton(onPressed: onIncrement, child: const Text('Add 1')),
      ],
    ),
  );
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            color: _ink,
            fontSize: 22,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(label, style: const TextStyle(color: _muted, fontSize: 12)),
      ],
    ),
  );
}

class _AccentSwatch extends StatelessWidget {
  const _AccentSwatch({
    required this.name,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: name,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? Colors.white : const Color(0x33FFFFFF),
                width: selected ? 3 : 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: selected ? .7 : .35),
                  blurRadius: selected ? 22 : 12,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          name,
          style: TextStyle(
            color: selected ? _ink : _muted,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// Motion helpers.

// ---------------------------------------------------------------------------
// Backup, restore and reset.

const _backupFormat = 'good-boy-backup';

Future<void> _exportBackup(
  LocalAppData data,
  ValueChanged<String> onNotify,
) async {
  final now = DateTime.now();
  final stamp =
      '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  final json = const JsonEncoder.withIndent(' ').convert({
    'format': _backupFormat,
    'version': 1,
    'exported_at': now.toIso8601String(),
    'data': data.toJson(),
  });
  try {
    final saved = await FilePicker.saveFile(
      fileName: 'good_boy_backup_$stamp.json',
      bytes: Uint8List.fromList(utf8.encode(json)),
      mimeType: 'application/json',
      dialogTitle: 'Save sagitt.puppy backup',
    );
    if (saved != null) onNotify('Backup saved.');
  } on PlatformException catch (error) {
    onNotify('Could not save the backup: $error');
  }
}

Future<void> _restoreBackup(
  BuildContext context,
  LocalAppData data,
  ValueChanged<LocalAppData> onSave,
  ValueChanged<String> onNotify,
) async {
  final LocalAppData restored;
  try {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (file == null) return;
    final decoded = jsonDecode(utf8.decode(await file.readAsBytes()));
    if (decoded is! Map || decoded['format'] != _backupFormat) {
      throw const FormatException('This is not a sagitt.puppy backup file.');
    }
    restored = _dedupeTaskIds(
      LocalAppData.fromJson(Map<String, dynamic>.from(decoded['data'] as Map)),
    );
  } on PlatformException catch (error) {
    onNotify('Could not open the file picker: $error');
    return;
  } on FormatException catch (error) {
    onNotify('Restore failed: ${_jsonProblem(error)}');
    return;
  } on TypeError catch (error) {
    onNotify('Restore failed: the backup is damaged ($error).');
    return;
  }
  if (!context.mounted) return;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Restore this backup?'),
      content: Text(
        'The backup has ${restored.tasks.length} tasks, '
        '${restored.history.length} history records, '
        '${restored.phrases.length} phrases and ${restored.xp} XP.\n\n'
        'Everything currently in the app will be replaced.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Replace with backup'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  _sync.forgetBases();
  onSave(restored);
  onNotify('Backup restored.');
}

Future<void> _resetAllData(
  BuildContext context,
  LocalAppData data,
  ValueChanged<LocalAppData> onSave,
  ValueChanged<String> onNotify,
) async {
  final controller = TextEditingController();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        scrollable: true,
        title: const Text('Reset all data?'),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'This permanently deletes ${data.tasks.length} tasks, '
                '${data.history.length} history records, '
                '${data.phrases.length} phrases, ${data.sessions.length} '
                'sessions, all XP, trophies, Academy data and your profile. '
                'Appearance settings are kept.\n\n'
                'Export a backup first if you might want it back.',
              ),
              const SizedBox(height: 14),
              TextField(
                controller: controller,
                autofocus: true,
                onChanged: (_) => setDialogState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Type RESET to confirm',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFF6B81),
            ),
            onPressed: controller.text.trim() == 'RESET'
                ? () => Navigator.pop(dialogContext, true)
                : null,
            child: const Text('Delete everything'),
          ),
        ],
      ),
    ),
  );
  if (confirmed != true) return;
  _sync.forgetBases();
  for (final source in data.libraryFolders) {
    unawaited(setWebDavLogin(source, null));
  }
  onSave(
    LocalAppData(
      accentColor: data.accentColor,
      artSet: data.artSet,
      animations: data.animations,
      autoNextTask: data.autoNextTask,
    ),
  );
  onNotify('All data was reset.');
}

// ---------------------------------------------------------------------------
// Selectors.

// ---------------------------------------------------------------------------
// Borderless window chrome (Windows desktop).

/// Lets the user drag the window by this area; double-click maximizes.
class _WindowDragArea extends StatelessWidget {
  const _WindowDragArea({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => _desktopWindow
      ? DragToMoveArea(
          child: SizedBox(
            height: 56,
            child: Align(alignment: Alignment.centerLeft, child: child),
          ),
        )
      : child;
}

class _WindowControls extends StatefulWidget {
  const _WindowControls();

  @override
  State<_WindowControls> createState() => _WindowControlsState();
}

class _WindowControlsState extends State<_WindowControls> with WindowListener {
  bool _maximized = true;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    windowManager.isMaximized().then((value) {
      if (mounted) setState(() => _maximized = value);
    });
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void onWindowMaximize() => setState(() => _maximized = true);

  @override
  void onWindowUnmaximize() => setState(() => _maximized = false);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: _glass,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: _glassBorder),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _WindowButton(
          tooltip: 'Mini panel',
          icon: Icons.picture_in_picture_alt_rounded,
          iconSize: 15,
          onPressed: _enterMini,
        ),
        _WindowButton(
          tooltip: 'Minimize',
          icon: Icons.remove_rounded,
          onPressed: windowManager.minimize,
        ),
        _WindowButton(
          tooltip: _maximized ? 'Restore' : 'Maximize',
          icon: _maximized
              ? Icons.filter_none_rounded
              : Icons.crop_square_rounded,
          iconSize: _maximized ? 14 : 16,
          onPressed: () async {
            if (await windowManager.isMaximized()) {
              await windowManager.unmaximize();
            } else {
              await windowManager.maximize();
            }
          },
        ),
        _WindowButton(
          tooltip: 'Full screen (F11)',
          icon: Icons.fullscreen_rounded,
          onPressed: _toggleFullScreen,
        ),
        _WindowButton(
          tooltip: 'Close',
          icon: Icons.close_rounded,
          danger: true,
          onPressed: windowManager.close,
        ),
      ],
    ),
  );
}

class _WindowButton extends StatefulWidget {
  const _WindowButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.iconSize = 16,
    this.danger = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final double iconSize;
  final bool danger;

  @override
  State<_WindowButton> createState() => _WindowButtonState();
}

class _WindowButtonState extends State<_WindowButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final hoverColor = widget.danger
        ? const Color(0xFFE5484D)
        : const Color(0x1FFFFFFF);
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: _ms(120),
            width: 40,
            height: 32,
            decoration: BoxDecoration(
              color: _hover ? hoverColor : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(
              widget.icon,
              size: widget.iconSize,
              color: _hover && widget.danger ? Colors.white : _ink,
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// External sites (embedded on Windows via WebView2, browser elsewhere).

class _ExternalSite {
  const _ExternalSite({
    required this.name,
    required this.url,
    required this.tag,
    required this.description,
    required this.icon,
    this.logo,
    this.canSyncSave = false,
  });

  final String name;
  final String url;
  final String tag;
  final String description;

  /// Fallback when [logo] is missing or fails to load.
  final IconData icon;

  /// The site's own icon, bundled in `assets/sites/` (taken from the site's
  /// apple-touch-icon, so the app never fetches it at runtime).
  final String? logo;
  final bool canSyncSave;
}

const _externalSites = [
  _ExternalSite(
    name: 'Sissy Academy',
    url: 'https://sissy-academy.com/',
    tag: 'ACADEMY',
    description: 'Courses and degrees, with progress sync.',
    icon: Icons.school_rounded,
    logo: 'assets/sites/sissy_academy.png',
    canSyncSave: true,
  ),
  _ExternalSite(
    name: 'HypnoTube',
    url: 'https://hypnotube.com/',
    tag: 'VIDEO',
    description: 'Hypnosis and conditioning videos.',
    icon: Icons.ondemand_video_rounded,
    logo: 'assets/sites/hypnotube.png',
  ),
  _ExternalSite(
    name: 'BambiCloud',
    url: 'https://bambicloud.com/',
    tag: 'AUDIO',
    description: 'Hypnosis audio files and playlists.',
    icon: Icons.headphones_rounded,
    logo: 'assets/sites/bambicloud.png',
  ),
];

Future<void> _openInBrowser(String url, ValueChanged<String> onNotify) async {
  final ok = await launchUrl(
    Uri.parse(url),
    mode: LaunchMode.externalApplication,
  );
  if (!ok) onNotify('Could not open $url');
}

class _ExternalSitesSection extends StatelessWidget {
  const _ExternalSitesSection({required this.onSave, required this.onNotify});

  final ValueChanged<LocalAppData> onSave;
  final ValueChanged<String> onNotify;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'External academies & audio',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 4),
      Text(
        _desktopWindow
            ? 'Open a site inside sagitt.puppy or in your browser. Logins inside '
                  'sagitt.puppy are remembered separately from your browser.'
            : 'These open in your browser.',
        style: const TextStyle(color: _muted),
      ),
      const SizedBox(height: 14),
      _TileGrid(
        minItemWidth: 280,
        maxColumns: 3,
        height: (_) => 292,
        children: [
          for (final site in _externalSites)
            _ExternalSiteCard(
              site: site,
              onOpenHere: _desktopWindow
                  ? () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => Theme(
                          data: _buildTheme(_accent),
                          child: _WebBrowserPage(
                            site: site,
                            onSave: onSave,
                            onNotify: onNotify,
                          ),
                        ),
                      ),
                    )
                  : null,
              onOpenBrowser: () => _openInBrowser(site.url, onNotify),
            ),
        ],
      ),
    ],
  );
}

class _ExternalSiteCard extends StatelessWidget {
  const _ExternalSiteCard({
    required this.site,
    required this.onOpenHere,
    required this.onOpenBrowser,
  });

  final _ExternalSite site;
  final VoidCallback? onOpenHere;
  final VoidCallback onOpenBrowser;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: _glassBox(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: _accent.withValues(alpha: .15),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _accent.withValues(alpha: .45)),
                boxShadow: _glow(.25, 16),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: site.logo == null
                    ? Icon(site.icon, color: _pink, size: 24)
                    : Image.asset(
                        site.logo!,
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.medium,
                        semanticLabel: '${site.name} logo',
                        errorBuilder: (_, _, _) =>
                            Icon(site.icon, color: _pink, size: 24),
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    site.name,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    Uri.parse(site.url).host,
                    style: const TextStyle(color: _muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            _Tag(label: site.tag),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: Text(
            site.description,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _muted, height: 1.45),
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (onOpenHere != null)
              FilledButton(
                onPressed: onOpenHere,
                child: const Text('Open here'),
              ),
            OutlinedButton(
              onPressed: onOpenBrowser,
              child: const Text('Open in browser'),
            ),
          ],
        ),
      ],
    ),
  );
}

bool _webviewEnvironmentReady = false;

class _WebBrowserPage extends StatefulWidget {
  const _WebBrowserPage({
    required this.site,
    required this.onSave,
    required this.onNotify,
  });

  final _ExternalSite site;
  final ValueChanged<LocalAppData> onSave;
  final ValueChanged<String> onNotify;

  @override
  State<_WebBrowserPage> createState() => _WebBrowserPageState();
}

class _WebBrowserPageState extends State<_WebBrowserPage> {
  final _controller = WebviewController();
  final _subscriptions = <StreamSubscription<Object?>>[];
  late String _url = widget.site.url;
  bool _ready = false;
  bool _loading = true;
  bool _canGoBack = false;
  bool _canGoForward = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      if (await WebviewController.getWebViewVersion() == null) {
        setState(
          () => _error =
              'Microsoft Edge WebView2 Runtime is not installed. Use '
              '"Open in browser" or install the runtime from Microsoft.',
        );
        return;
      }
      if (!_webviewEnvironmentReady) {
        final base = Platform.environment['LOCALAPPDATA'];
        await WebviewController.initializeEnvironment(
          userDataPath: base == null ? null : '$base\\GoodBoy\\WebView2',
        );
        _webviewEnvironmentReady = true;
      }
      await _controller.initialize();
      _subscriptions
        ..add(_controller.url.listen((url) => setState(() => _url = url)))
        ..add(
          _controller.loadingState.listen(
            (state) => setState(() => _loading = state == LoadingState.loading),
          ),
        )
        ..add(
          _controller.historyChanged.listen(
            (history) => setState(() {
              _canGoBack = history.canGoBack;
              _canGoForward = history.canGoForward;
            }),
          ),
        );
      await _controller.setPopupWindowPolicy(
        WebviewPopupWindowPolicy.sameWindow,
      );
      await _controller.loadUrl(widget.site.url);
      if (mounted) setState(() => _ready = true);
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() => _error = error.message ?? error.toString());
      }
    }
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _controller.dispose();
    super.dispose();
  }

  Future<void> _syncSave() async {
    Object? raw;
    try {
      raw = await _controller.executeScript(
        'window.localStorage.getItem("persist:root")',
      );
    } on PlatformException catch (error) {
      widget.onNotify('Could not read the save: ${error.message}');
      return;
    }
    if (raw is String && raw.trim().startsWith('"')) {
      raw = jsonDecode(raw);
    }
    if (raw is! String || raw.isEmpty || raw == 'null') {
      widget.onNotify(
        'No save found yet. Open the game on this page (and log in if you '
        'use cloud saves), then try again.',
      );
      return;
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      widget.onNotify('The save on this page could not be read.');
      return;
    }
    if (!mounted) return;
    await _previewSissyAcademyImport(
      context,
      decoded,
      widget.onSave,
      widget.onNotify,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _bg,
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: _glassBox(
                radius: const BorderRadius.all(Radius.circular(16)),
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back to sagitt.puppy',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: 'Previous page',
                    onPressed: _canGoBack ? _controller.goBack : null,
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  IconButton(
                    tooltip: 'Next page',
                    onPressed: _canGoForward ? _controller.goForward : null,
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                  IconButton(
                    tooltip: 'Reload',
                    onPressed: _ready ? _controller.reload : null,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _WindowDragArea(
                      child: Text(
                        _url,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: _muted, fontSize: 13),
                      ),
                    ),
                  ),
                  if (widget.site.canSyncSave) ...[
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _ready ? _syncSave : null,
                      child: const Text('Sync save'),
                    ),
                  ],
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () => _openInBrowser(_url, widget.onNotify),
                    child: const Text('Open in browser'),
                  ),
                  if (_desktopWindow) ...[
                    const SizedBox(width: 8),
                    const _WindowControls(),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: _card,
                    border: Border.all(color: _glassBorder),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: _error != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: _muted),
                            ),
                          ),
                        )
                      : !_ready
                      ? const Center(child: CircularProgressIndicator())
                      : Stack(
                          children: [
                            Positioned.fill(child: Webview(_controller)),
                            if (_loading)
                              const Positioned(
                                left: 0,
                                right: 0,
                                top: 0,
                                child: LinearProgressIndicator(minHeight: 2),
                              ),
                          ],
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Task library: search, filters, bulk actions, paging.

class _TaskLibraryList extends StatefulWidget {
  const _TaskLibraryList({
    required this.data,
    required this.onSave,
    required this.itemBuilder,
  });

  final LocalAppData data;
  final ValueChanged<LocalAppData> onSave;
  final Widget Function(TaskItem task) itemBuilder;

  @override
  State<_TaskLibraryList> createState() => _TaskLibraryListState();
}

class _TaskLibraryListState extends State<_TaskLibraryList> {
  static const _page = 50;
  String _query = '';
  String _category = 'All';
  String _status = 'all';
  int _limit = _page;

  @override
  Widget build(BuildContext context) {
    final tasks = widget.data.tasks;
    final counts = <String, int>{};
    for (final task in tasks) {
      counts[task.category] = (counts[task.category] ?? 0) + 1;
    }
    final categories = counts.keys.toList()..sort();
    final category = categories.contains(_category) ? _category : 'All';
    final query = _query.trim().toLowerCase();
    final visible = tasks.where((task) {
      if (category != 'All' && task.category != category) return false;
      if (_status == 'enabled' && !task.enabled) return false;
      if (_status == 'disabled' && task.enabled) return false;
      if (query.isNotEmpty &&
          !task.title.toLowerCase().contains(query) &&
          !task.description.toLowerCase().contains(query)) {
        return false;
      }
      return true;
    }).toList();
    final ids = {for (final task in visible) task.id};

    void setEnabled(bool enabled) {
      final before = widget.data;
      widget.onSave(
        widget.data.copyWith(
          tasks: [
            for (final task in tasks)
              ids.contains(task.id) ? task.copyWith(enabled: enabled) : task,
          ],
        ),
      );
      _showUndo(
        '${ids.length} ${ids.length == 1 ? 'task' : 'tasks'} '
        '${enabled ? 'enabled' : 'disabled'}.',
        before,
        widget.onSave,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: _glassBox(),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: _fieldWidth(context, 280),
                child: TextField(
                  onChanged: (value) => setState(() {
                    _query = value;
                    _limit = _page;
                  }),
                  decoration: const InputDecoration(
                    hintText: 'Search tasks…',
                    prefixIcon: Icon(Icons.search_rounded, color: _muted),
                    isDense: true,
                  ),
                ),
              ),
              _PillTabs<String>(
                value: _status,
                options: const {
                  'all': 'All',
                  'enabled': 'Enabled',
                  'disabled': 'Disabled',
                },
                onChanged: (value) => setState(() {
                  _status = value;
                  _limit = _page;
                }),
              ),
              _GlassDropdown<String>(
                value: category,
                items: {
                  'All': 'All categories (${tasks.length})',
                  for (final name in categories)
                    name: '$name (${counts[name]})',
                },
                onChanged: (value) => setState(() {
                  _category = value;
                  _limit = _page;
                }),
              ),
              Text(
                '${visible.length} shown',
                style: const TextStyle(color: _muted, fontSize: 13),
              ),
              if (visible.isNotEmpty) ...[
                TextButton(
                  onPressed: () => setEnabled(true),
                  child: const Text('Enable shown'),
                ),
                TextButton(
                  onPressed: () => setEnabled(false),
                  child: const Text('Disable shown'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (visible.isEmpty)
          const _Surface(
            child: Text(
              'No tasks match these filters.',
              style: TextStyle(color: _muted),
            ),
          )
        else ...[
          for (final task in visible.take(_limit)) widget.itemBuilder(task),
          if (visible.length > _limit)
            Center(
              child: OutlinedButton(
                onPressed: () => setState(() => _limit += _page),
                child: Text('Show more (${visible.length - _limit} left)'),
              ),
            ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Milestone trophies.

int _longestLockHours(LocalAppData data, DateTime now) {
  var longest = Duration.zero;
  for (final session in data.sessions) {
    final length = (session.endedAt ?? now).difference(session.startedAt);
    if (length > longest) longest = length;
  }
  return longest.inHours;
}

bool _milestoneMet(String id, LocalAppData data, DateTime now) {
  switch (id) {
    case 'first_task':
      return data.completedTasks >= 1;
    case 'ten_tasks':
      return data.completedTasks >= 10;
    case 'fifty_tasks':
      return data.completedTasks >= 50;
    case 'hundred_tasks':
      return data.completedTasks >= 100;
    case 'seven_day_streak':
      return _currentStreakDays(data, now) >= 7;
    case 'thirty_day_streak':
      return _currentStreakDays(data, now) >= 30;
    case 'level_five':
      return data.level >= 5;
    case 'level_ten':
      return data.level >= 10;
    case 'thousand_xp':
      return data.xp >= 1000;
    case 'five_thousand_xp':
      return data.xp >= 5000;
    case 'locked_day':
      return _longestLockHours(data, now) >= 24;
    case 'locked_week':
      return _longestLockHours(data, now) >= 24 * 7;
    case 'academy_student':
      return data.sissyAcademy != null;
    case 'academy_ten_classes':
      return (data.sissyAcademy?.completedClasses ?? 0) >= 10;
  }
  return false;
}

/// Tracked trophies that are now earned but not yet marked unlocked.
List<AchievementDefinition> _newMilestones(LocalAppData data, DateTime now) {
  if (!data.autoTrophies) return const [];
  final unlocked = data.unlockedAchievementIds.toSet();
  return [
    for (final item in trackedAchievements)
      if (!unlocked.contains(item.id) && _milestoneMet(item.id, data, now))
        item,
  ];
}

// ---------------------------------------------------------------------------
// Phrases: eligibility, rotation and scheduled reminders.

List<UserPhrase> _eligiblePhrases(
  LocalAppData data,
  DateTime now, {
  bool forNotification = false,
}) => [
  for (final phrase in data.phrases)
    if (phrase.enabled &&
        phrase.minimumLevel <= data.level &&
        phrase.intensity <= data.maximumIntensity &&
        phrase.activeAt(now) &&
        (forNotification ? phrase.showInNotification : phrase.showInBanner))
      phrase,
];

UserPhrase? _pickPhrase(List<UserPhrase> phrases, {String? avoidId}) =>
    pickWeighted(
      phrases,
      (phrase) => phrase.weight,
      avoid: avoidId == null ? null : (phrase) => phrase.id == avoidId,
    );

/// What SagittWidgets shows of this app (see sagittarix_core widget_bridge).
WidgetSnapshot buildWidgetSnapshot(
  LocalAppData data,
  DateTime now,
  int lastRequestId,
) {
  WidgetPhrase toWidget(UserPhrase p) =>
      WidgetPhrase(id: p.id, text: p.text, weight: p.weight);
  final current = _currentPhrase(data, now);
  return WidgetSnapshot(
    app: _sagittarixId,
    exe: kIsWeb ? '' : Platform.resolvedExecutable,
    accent: data.accentColor,
    neutral: data.neutralMode,
    status: _domStatus(),
    phrase: current == null ? null : toWidget(current),
    phrases: [for (final p in _eligiblePhrases(data, now)) toWidget(p)],
    lastRequestId: lastRequestId,
    at: now,
  );
}

/// Applies a widget's reroll: the phrase the widget chose, or another one
/// when that phrase no longer qualifies.
LocalAppData applyWidgetReroll(
  LocalAppData data,
  String? phraseId,
  DateTime now,
) {
  final eligible = _eligiblePhrases(data, now);
  final chosen =
      eligible.where((p) => p.id == phraseId).firstOrNull ??
      _pickPhrase(eligible, avoidId: data.currentPhraseId);
  return chosen == null ? data : data.copyWith(currentPhraseId: chosen.id);
}

/// The phrase shown in the dashboard banner.
UserPhrase? _currentPhrase(LocalAppData data, DateTime now) {
  final eligible = _eligiblePhrases(data, now);
  if (eligible.isEmpty) return null;
  return eligible
          .where((item) => item.id == data.currentPhraseId)
          .firstOrNull ??
      eligible.first;
}

bool _hourInRange(int hour, int start, int end) => start == end
    ? false
    : start < end
    ? hour >= start && hour < end
    : hour >= start || hour < end;

/// A phrase to send as a reminder now, or null if the schedule says wait.
UserPhrase? _duePhrase(LocalAppData data, DateTime now) {
  if (!data.phraseNotifications) return null;
  if (!_hourInRange(
        now.hour,
        data.phraseActiveStartHour,
        data.phraseActiveEndHour,
      ) ||
      _hourInRange(
        now.hour,
        data.phraseQuietStartHour,
        data.phraseQuietEndHour,
      )) {
    return null;
  }
  final lastHour = data.phraseNotifiedAt
      .where((time) => now.difference(time) < const Duration(hours: 1))
      .length;
  if (lastHour >= data.phraseMaxPerHour) return null;
  if (data.phraseNotifiedAt.isNotEmpty) {
    final last = data.phraseNotifiedAt.reduce((a, b) => a.isAfter(b) ? a : b);
    if (now.difference(last).inMinutes < data.phraseMinIntervalMinutes) {
      return null;
    }
    // After the minimum gap, fire at a random moment (checks run every 30 s).
    if (Random().nextDouble() > 30 / (data.phraseMinIntervalMinutes * 60)) {
      return null;
    }
  }
  return _pickPhrase(
    _eligiblePhrases(data, now, forNotification: true),
    avoidId: data.currentPhraseId,
  );
}

bool _notifierReady = false;

Future<void> _showPlainNotification(String body) async {
  if (!_desktopWindow) return;
  try {
    if (!_notifierReady) {
      await localNotifier.setup(appName: 'sagitt.puppy');
      _notifierReady = true;
    }
    await LocalNotification(title: 'sagitt.puppy', body: body).show();
  } catch (_) {}
}

/// Adds or removes the app from the current user's Windows sign-in apps.
/// Also clears the entry left by builds named "Good Boy".
Future<bool> _setLaunchAtSignIn(bool enable, {bool hidden = true}) async {
  if (!_desktopWindow) return false;
  const key = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
  try {
    await Process.run('reg', ['delete', key, '/v', 'GoodBoy', '/f']);
    final result = enable
        ? await Process.run('reg', [
            'add',
            key,
            '/v',
            'SagittPuppy',
            '/t',
            'REG_SZ',
            '/d',
            '"${Platform.resolvedExecutable}"${hidden ? ' --background' : ''}',
            '/f',
          ])
        : await Process.run('reg', ['delete', key, '/v', 'SagittPuppy', '/f']);
    return result.exitCode == 0 || !enable;
  } catch (_) {
    return false;
  }
}

// ---------------------------------------------------------------------------
// Task flow celebrations: spin, level up, completion sounds.

Future<void> _showSpinDialog(
  BuildContext context,
  LocalAppData data,
  TaskItem picked,
) async {
  if (!_motion) return;
  final pool = [
    for (final task in data.tasks)
      if (task.enabled &&
          task.intensity <= data.maximumIntensity &&
          !_excludedFromDraw(task))
        task.title,
  ]..shuffle();
  if (pool.length < 3) return;
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: const Color(0xCC07060C),
    pageBuilder: (context, _, _) =>
        _SpinDialog(titles: pool.take(24).toList(), picked: picked.title),
  );
}

class _SpinDialog extends StatefulWidget {
  const _SpinDialog({required this.titles, required this.picked});

  final List<String> titles;
  final String picked;

  @override
  State<_SpinDialog> createState() => _SpinDialogState();
}

class _SpinDialogState extends State<_SpinDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..forward();
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        setState(() => _done = true);
        Future<void>.delayed(const Duration(milliseconds: 900), () {
          if (mounted) Navigator.of(context).pop();
        });
      }
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
    child: Material(
      type: MaterialType.transparency,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = Curves.easeOutQuart.transform(_c.value);
          final steps = 34;
          final index = (t * steps).floor();
          final title = _done || index >= steps
              ? widget.picked
              : widget.titles[index % widget.titles.length];
          return Container(
            width: 520,
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: _menuColor,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: _accent.withValues(alpha: .6)),
              boxShadow: _glow(_done ? .6 : .3, _done ? 60 : 30),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Transform.rotate(
                  angle: t * math.pi * 12,
                  child: Icon(Icons.casino_rounded, size: 56, color: _accent),
                ),
                const SizedBox(height: 18),
                Text(
                  _done ? 'YOUR TASK' : 'SPINNING…',
                  style: TextStyle(
                    color: _pink,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 70,
                  child: Center(
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _done ? _ink : _muted,
                        fontSize: _done ? 22 : 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

void _celebrateLevelUp(BuildContext context, int level) {
  showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Level up',
    barrierColor: const Color(0x9907060C),
    transitionDuration: _ms(420),
    transitionBuilder: (context, animation, _, child) => ScaleTransition(
      scale: CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
      child: FadeTransition(opacity: animation, child: child),
    ),
    pageBuilder: (dialogContext, _, _) {
      Future<void>.delayed(const Duration(milliseconds: 2400), () {
        if (dialogContext.mounted &&
            (ModalRoute.of(dialogContext)?.isCurrent ?? false)) {
          Navigator.of(dialogContext).pop();
        }
      });
      return Center(
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 34),
            decoration: BoxDecoration(
              color: _menuColor,
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: _accent),
              boxShadow: _glow(.7, 70),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.military_tech_rounded, size: 64, color: _accent),
                const SizedBox(height: 10),
                Text(
                  'LEVEL UP',
                  style: TextStyle(
                    color: _pink,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 3,
                  ),
                ),
                Text(
                  'Level $level',
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 44,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Text(
                  'Good boy. Keep going.',
                  style: TextStyle(color: _muted),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

final _soundPlayer = AudioPlayer();

Future<void> _playCompletionSound(
  LocalAppData data, {
  CompletionSound? only,
}) async {
  if (only == null && !data.soundsEnabled) return;
  final pool = only != null
      ? [only]
      : [
          for (final sound in data.completionSounds)
            if (sound.enabled && File(sound.path).existsSync()) sound,
        ];
  if (pool.isEmpty) return;
  final sound = pool[Random().nextInt(pool.length)];
  try {
    await _soundPlayer.stop();
    await _soundPlayer.play(DeviceFileSource(sound.path));
  } catch (_) {
    // Missing codec or file: stay silent.
  }
}

Future<void> _addCompletionSound(
  LocalAppData data,
  ValueChanged<LocalAppData> onSave,
  ValueChanged<String> onNotify,
) async {
  try {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['mp3', 'wav', 'm4a', 'ogg', 'flac'],
    );
    final path = file?.path;
    if (file == null || path == null) return;
    final current = _readData();
    onSave(
      current.copyWith(
        completionSounds: [
          ...current.completionSounds,
          CompletionSound(id: _newId(), name: file.name, path: path),
        ],
      ),
    );
    onNotify('Sound added: ${file.name}');
  } on PlatformException catch (error) {
    onNotify('Could not open the file picker: $error');
  }
}

// ---------------------------------------------------------------------------
// Progress: period comparisons and filtered history.

class _PeriodStats {
  int completed = 0;
  int skipped = 0;
  int expired = 0;
  int xp = 0;

  int get finished => completed + skipped + expired;
  double get effectiveness => finished == 0 ? 0 : completed / finished;
}

_PeriodStats _statsBetween(LocalAppData data, DateTime from, DateTime to) {
  final stats = _PeriodStats();
  for (final record in data.history) {
    if (record.recordedAt.isBefore(from) || !record.recordedAt.isBefore(to)) {
      continue;
    }
    switch (record.outcome) {
      case TaskOutcome.completed:
        stats.completed++;
        stats.xp += record.xpAwarded;
      case TaskOutcome.skipped:
        stats.skipped++;
        stats.xp -= record.penaltyXp;
      case TaskOutcome.expired:
        stats.expired++;
        stats.xp -= record.penaltyXp;
    }
  }
  return stats;
}

class _TrendsCard extends StatelessWidget {
  const _TrendsCard({required this.data});

  final LocalAppData data;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = _serviceDayStart(now, data.serviceDayStartHour);
    final week = _weekStart(now, data);
    final thisWeek = _dayBegins(data, week);
    final lastWeek = _dayBegins(data, _addDays(week, -7));
    final thisMonth = _dayBegins(data, DateTime(today.year, today.month));
    final lastMonth = _dayBegins(data, DateTime(today.year, today.month - 1));
    final rows = [
      (
        'This week vs last week',
        _statsBetween(data, thisWeek, now.add(const Duration(seconds: 1))),
        _statsBetween(data, lastWeek, thisWeek),
      ),
      (
        'This month vs last month',
        _statsBetween(data, thisMonth, now.add(const Duration(seconds: 1))),
        _statsBetween(data, lastMonth, thisMonth),
      ),
    ];
    return _Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Trends', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          const Text(
            'Effectiveness = completed ÷ (completed + skipped + expired).',
            style: TextStyle(color: _muted, fontSize: 12),
          ),
          const SizedBox(height: 14),
          for (final (label, now_, before) in rows) ...[
            Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            _FillWrap(
              minItemWidth: 140,
              children: [
                _TrendTile(
                  label: 'Completed',
                  value: '${now_.completed}',
                  delta: now_.completed - before.completed,
                  previous: '${before.completed}',
                ),
                _TrendTile(
                  label: 'Net XP',
                  value: '${now_.xp}',
                  delta: now_.xp - before.xp,
                  previous: '${before.xp}',
                ),
                _TrendTile(
                  label: 'Effectiveness',
                  value: '${(now_.effectiveness * 100).round()}%',
                  delta: ((now_.effectiveness - before.effectiveness) * 100)
                      .round(),
                  previous: '${(before.effectiveness * 100).round()}%',
                  suffix: ' pts',
                ),
                _TrendTile(
                  label: 'Skipped / expired',
                  value: '${now_.skipped} / ${now_.expired}',
                  delta:
                      -((now_.skipped + now_.expired) -
                          (before.skipped + before.expired)),
                  previous: '${before.skipped} / ${before.expired}',
                ),
              ],
            ),
            const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }
}

class _TrendTile extends StatelessWidget {
  const _TrendTile({
    required this.label,
    required this.value,
    required this.delta,
    required this.previous,
    this.suffix = '',
  });

  final String label;
  final String value;

  /// Positive = better than the previous period.
  final int delta;
  final String previous;
  final String suffix;

  @override
  Widget build(BuildContext context) {
    final color = delta > 0
        ? const Color(0xFF6EE7A8)
        : delta < 0
        ? const Color(0xFFFF8FA0)
        : _muted;
    return Container(
      width: 200,
      padding: const EdgeInsets.all(14),
      decoration: _glassBox(
        radius: const BorderRadius.all(Radius.circular(16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: _muted, fontSize: 12)),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Icon(
                delta > 0
                    ? Icons.trending_up_rounded
                    : delta < 0
                    ? Icons.trending_down_rounded
                    : Icons.trending_flat_rounded,
                size: 16,
                color: color,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  'before: $previous',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: color, fontSize: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HistoryCard extends StatefulWidget {
  const _HistoryCard({required this.data});

  final LocalAppData data;

  @override
  State<_HistoryCard> createState() => _HistoryCardState();
}

class _HistoryCardState extends State<_HistoryCard> {
  String _filter = 'all';
  int _limit = 60;

  @override
  Widget build(BuildContext context) {
    final records = [
      for (final record in widget.data.history.reversed)
        if (_filter == 'all' || record.outcome.name == _filter) record,
    ];
    return _Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Task history',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              _PillTabs<String>(
                value: _filter,
                options: const {
                  'all': 'All',
                  'completed': 'Completed',
                  'skipped': 'Skipped',
                  'expired': 'Expired',
                },
                onChanged: (value) => setState(() {
                  _filter = value;
                  _limit = 60;
                }),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (records.isEmpty)
            const Text('Nothing here yet.', style: TextStyle(color: _muted))
          else ...[
            for (final record in records.take(_limit))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    SizedBox(
                      width: 104,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: _Tag(label: record.outcome.label),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            record.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            '${record.category} · ${_formatDate(record.recordedAt)}',
                            style: const TextStyle(color: _muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    if (record.proofPath.isNotEmpty)
                      IconButton(
                        tooltip: 'Proof photo',
                        onPressed: () => _showProof(context, record.proofPath),
                        icon: Icon(Icons.photo_camera_rounded, color: _pink),
                      ),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 110),
                      child: Text(
                        record.penaltyXp > 0
                            ? '−${record.penaltyXp} XP'
                            : record.reward.isNotEmpty
                            ? record.reward
                            : record.xpAwarded > 0
                            ? '+${record.xpAwarded} XP'
                            : '—',
                        style: TextStyle(
                          color: record.penaltyXp > 0
                              ? const Color(0xFFFF8FA0)
                              : _ink,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ],
                ),
              ),
            if (records.length > _limit)
              TextButton(
                onPressed: () => setState(() => _limit += 60),
                child: Text('Show more (${records.length - _limit} left)'),
              ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Chastity sessions: start/end flows and XP rules.

const _sessionModes = ['Cage', 'Belt', 'Cage + plug', 'Plug only'];
const _plugSizes = ['S', 'M', 'L', 'XL'];

/// Documented session XP: see the rules text in the Chastity view.
int _sessionXp(ManualSession session, DateTime end, int awayMinutes) {
  final hours = end.difference(session.startedAt).inHours;
  final time = math.min(hours * 10, 240);
  final plug = session.plug ? 25 : 0;
  final outfit = math.min(session.outfit.length * 5, 50);
  final away = math.min(awayMinutes ~/ 5, 60);
  return time + plug + outfit + away;
}

class _LiveDuration extends StatefulWidget {
  const _LiveDuration({required this.since});

  final DateTime since;

  @override
  State<_LiveDuration> createState() => _LiveDurationState();
}

class _LiveDurationState extends State<_LiveDuration> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = DateTime.now().difference(widget.since);
    final text =
        '${d.inDays}d ${d.inHours.remainder(24).toString().padLeft(2, '0')}:'
        '${d.inMinutes.remainder(60).toString().padLeft(2, '0')}:'
        '${d.inSeconds.remainder(60).toString().padLeft(2, '0')}';
    return Text(
      text,
      style: TextStyle(
        fontFamily: _mono,
        fontSize: 34,
        fontWeight: FontWeight.w700,
        color: _ink,
        shadows: [Shadow(color: _accent.withValues(alpha: .6), blurRadius: 16)],
      ),
    );
  }
}

Future<void> _showStartSessionDialog(
  BuildContext context,
  ValueChanged<LocalAppData> onSave,
  ValueChanged<String> onNotify,
) async {
  var mode = _sessionModes.first;
  var plug = false;
  var plugSize = 'M';
  final outfit = <String>[];
  final itemController = TextEditingController();
  final presetController = TextEditingController();
  final lockSetup = _LockSetup();
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) {
        final presets = _readData().outfitPresets;
        final hasPlug = plug || mode.contains('lug');
        void addItem() {
          final item = itemController.text.trim();
          if (item.isEmpty || outfit.contains(item)) return;
          setDialogState(() {
            outfit.add(item);
            itemController.clear();
          });
        }

        return AlertDialog(
          scrollable: true,
          title: const Text('Start a chastity session'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Mode', style: TextStyle(color: _muted)),
                  const SizedBox(height: 6),
                  _PillTabs<String>(
                    value: mode,
                    options: {for (final m in _sessionModes) m: m},
                    onChanged: (value) => setDialogState(() {
                      mode = value;
                      if (value.contains('lug')) plug = true;
                    }),
                  ),
                  Material(
                    type: MaterialType.transparency,
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Wearing a plug'),
                      value: hasPlug,
                      onChanged: mode.contains('lug')
                          ? null
                          : (value) => setDialogState(() => plug = value),
                    ),
                  ),
                  if (hasPlug) ...[
                    _PillTabs<String>(
                      value: plugSize,
                      options: {for (final s in _plugSizes) s: 'Size $s'},
                      onChanged: (value) =>
                          setDialogState(() => plugSize = value),
                    ),
                    const SizedBox(height: 12),
                  ],
                  const Text('Outfit', style: TextStyle(color: _muted)),
                  const SizedBox(height: 6),
                  if (presets.isNotEmpty)
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final preset in presets)
                          ActionChip(
                            label: Text(preset.name),
                            onPressed: () => setDialogState(() {
                              outfit
                                ..clear()
                                ..addAll(preset.items);
                            }),
                          ),
                      ],
                    ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final item in outfit)
                        InputChip(
                          label: Text(item),
                          onDeleted: () =>
                              setDialogState(() => outfit.remove(item)),
                        ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: itemController,
                          onSubmitted: (_) => addItem(),
                          decoration: const InputDecoration(
                            hintText: 'Add item (panties, heels, collar…)',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: addItem,
                        child: const Text('Add'),
                      ),
                    ],
                  ),
                  if (outfit.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: presetController,
                            decoration: const InputDecoration(
                              hintText: 'Preset name',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () {
                            final name = presetController.text.trim();
                            if (name.isEmpty) return;
                            final current = _readData();
                            onSave(
                              current.copyWith(
                                outfitPresets: [
                                  for (final p in current.outfitPresets)
                                    if (p.name != name) p,
                                  OutfitPreset(name: name, items: [...outfit]),
                                ],
                              ),
                            );
                            presetController.clear();
                            onNotify('Outfit preset "$name" saved.');
                            setDialogState(() {});
                          },
                          child: const Text('Save as preset'),
                        ),
                      ],
                    ),
                  ],
                  _LockSetupEditor(setup: lockSetup),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final current = _readData();
                if (current.activeSession != null) {
                  Navigator.pop(dialogContext);
                  return;
                }
                onSave(
                  current.copyWith(
                    sessions: [
                      ...current.sessions,
                      ManualSession(
                        startedAt: DateTime.now(),
                        mode: mode,
                        plug: hasPlug,
                        plugSize: hasPlug ? plugSize : '',
                        outfit: [...outfit],
                        lock: lockSetup.build(DateTime.now()),
                      ),
                    ],
                  ),
                );
                Navigator.pop(dialogContext);
                onNotify('Session started. Good boy.');
              },
              child: const Text('Lock up'),
            ),
          ],
        );
      },
    ),
  );
}

Future<void> _endActiveSession(
  BuildContext context,
  ValueChanged<LocalAppData> onSave,
  ValueChanged<String> onNotify,
) async {
  final active = _readData().activeSession;
  if (active == null) return;
  if (active.lock != null) {
    await _endKeyholderSession(context, onSave, onNotify);
    return;
  }
  final awayController = TextEditingController(text: '0');
  final confirmed = await showDialog<int>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) {
        final now = DateTime.now();
        final away = int.tryParse(awayController.text.trim()) ?? 0;
        final xp = _sessionXp(active, now, away < 0 ? 0 : away);
        return AlertDialog(
          scrollable: true,
          title: const Text('End this session?'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Locked for ${_formatDuration(now.difference(active.startedAt))} '
                  '(${active.mode}).',
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: awayController,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setDialogState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Minutes spent away from home (optional)',
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  '+$xp XP',
                  style: TextStyle(
                    color: _accent,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Text(
                  'Time, plug, outfit and away time per the XP rules.',
                  style: TextStyle(color: _muted, fontSize: 12),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Keep going'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, away < 0 ? 0 : away),
              child: const Text('End & claim XP'),
            ),
          ],
        );
      },
    ),
  );
  if (confirmed == null) return;
  final current = _readData();
  final session = current.activeSession;
  if (session == null) return;
  final end = DateTime.now();
  final xp = _sessionXp(session, end, confirmed);
  onSave(
    current.copyWith(
      xp: current.xp + xp,
      sessions: [
        for (final item in current.sessions)
          identical(item, session) ? item.finish(end, confirmed, xp) : item,
      ],
    ),
  );
  onNotify('Session ended · +$xp XP');
}

// ---------------------------------------------------------------------------
// Training: trainer modes, runs, personal bests, daily streak.

class TrainingRun {
  const TrainingRun({
    required this.mode,
    required this.at,
    required this.seconds,
    required this.count,
    required this.targetReached,
    required this.xp,
  });

  final String mode;
  final DateTime at;
  final int seconds;
  final int count;
  final bool targetReached;
  final int xp;

  factory TrainingRun.fromJson(Map<String, dynamic> json) => TrainingRun(
    mode: json['mode'] as String,
    at: DateTime.parse(json['at'] as String),
    seconds: (json['seconds'] as num?)?.toInt() ?? 0,
    count: (json['count'] as num?)?.toInt() ?? 0,
    targetReached: json['target_reached'] as bool? ?? false,
    xp: (json['xp'] as num?)?.toInt() ?? 0,
  );

  Map<String, Object?> toJson() => {
    'mode': mode,
    'at': at.toIso8601String(),
    'seconds': seconds,
    'count': count,
    'target_reached': targetReached,
    'xp': xp,
  };
}

enum _TrainerMode {
  beat(
    'Keep the Beat',
    'Move to a steady metronome pulse for the whole time.',
    Icons.graphic_eq_rounded,
  ),
  hold(
    'Hold Challenge',
    'Hold your position or toy in place until the timer hits the target.',
    Icons.timer_rounded,
  ),
  count(
    'Reach the Count',
    'Tap (or press Space) for every rep until you reach the target.',
    Icons.exposure_plus_1_rounded,
  ),
  edge(
    'Edging',
    'Log every edge, then rest through the cool-down before the next one.',
    Icons.waves_rounded,
  );

  const _TrainerMode(this.title, this.description, this.icon);
  final String title;
  final String description;
  final IconData icon;
}

/// XP for a confirmed run: 1 per 30 s (max 40) + 10 for reaching the target.
int _trainingXp(int seconds, bool targetReached) =>
    math.min(seconds ~/ 30, 40) + (targetReached ? 10 : 0);

int _trainingStreak(LocalAppData data, DateTime now) {
  final days = {
    for (final run in data.trainingRuns)
      _serviceDayKey(run.at, data.serviceDayStartHour),
  };
  var day = _serviceDayStart(now, data.serviceDayStartHour);
  if (!days.contains(_serviceDayKey(day, 0))) {
    day = _addDays(day, -1);
  }
  var streak = 0;
  while (days.contains(_serviceDayKey(day, 0))) {
    streak++;
    day = _addDays(day, -1);
  }
  return streak;
}

String _personalBest(LocalAppData data, _TrainerMode mode) {
  final runs = data.trainingRuns.where((run) => run.mode == mode.name);
  if (runs.isEmpty) return 'No runs yet';
  return switch (mode) {
    _TrainerMode.count ||
    _TrainerMode.edge => 'Best: ${runs.map((r) => r.count).reduce(math.max)}',
    _ => 'Best: ${_formatClock(runs.map((r) => r.seconds).reduce(math.max))}',
  };
}

String _formatClock(int seconds) =>
    '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';

class _TrainingSection extends StatelessWidget {
  const _TrainingSection({
    required this.data,
    required this.onSave,
    required this.onNotify,
  });

  final LocalAppData data;
  final ValueChanged<LocalAppData> onSave;
  final ValueChanged<String> onNotify;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = data.trainingRuns
        .where(
          (run) =>
              _serviceDayKey(run.at, data.serviceDayStartHour) ==
              _serviceDayKey(now, data.serviceDayStartHour),
        )
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Training', style: Theme.of(context).textTheme.titleLarge),
            _Tag(label: '${_trainingStreak(data, now)}-day training streak'),
            _Tag(label: '$today run(s) today'),
          ],
        ),
        const SizedBox(height: 4),
        const Text(
          'Pick a mode, set a target and go. XP is added only when you confirm '
          'the run: 1 XP per 30 s (max 40) + 10 for reaching the target.',
          style: TextStyle(color: _muted),
        ),
        const SizedBox(height: 14),
        _TileGrid(
          minItemWidth: 260,
          maxColumns: 4,
          height: (_) => 292,
          children: [
            for (final mode in _TrainerMode.values)
              _TrainingTile(
                icon: mode.icon,
                title: mode.title,
                description: mode.description,
                status: Text(
                  _personalBest(data, mode),
                  style: TextStyle(color: _pink, fontSize: 12),
                ),
                action: 'Start',
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => Theme(
                      data: _buildTheme(_accent),
                      child: _TrainerPage(
                        mode: mode,
                        onSave: onSave,
                        onNotify: onNotify,
                      ),
                    ),
                  ),
                ),
              ),
            _TrainingTile(
              icon: Icons.keyboard_rounded,
              title: 'Mantra',
              description:
                  'Type a phrase again and again until it sticks. '
                  'Optional voice reads it with you.',
              status: Text(
                '${data.trainingRuns.where((r) => r.mode == 'mantra').length} mantra run(s)',
                style: TextStyle(color: _pink, fontSize: 12),
              ),
              action: 'Start',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => Theme(
                    data: _buildTheme(_accent),
                    child: _MantraPage(onSave: onSave, onNotify: onNotify),
                  ),
                ),
              ),
            ),
            _TrainingTile(
              icon: Icons.blur_on_rounded,
              title: 'Trance',
              description:
                  'Go under: a slow spiral, your mantras poured into your empty '
                  'head, your toy breathing along. Type one back when you surface.',
              status: Text(
                '${data.trainingRuns.where((r) => r.mode == 'trance').length} trance(s)',
                style: TextStyle(color: _pink, fontSize: 12),
              ),
              action: 'Start',
              onPressed: () => _startTrance(context, onSave, onNotify),
            ),
            if (data.devicesEnabled)
              _TrainingTile(
                icon: Icons.vibration_rounded,
                title: 'Toy control',
                description:
                    'Drive your toy directly: steady, pulse, wave, '
                    'heartbeat, escalate or tease, with a timer.',
                status: AnimatedBuilder(
                  animation: _toys,
                  builder: (context, _) => Text(
                    _toys.connected
                        ? '${_toys.label} · ${_toys.toys.length} toy(s)'
                        : 'Not connected',
                    style: TextStyle(color: _pink, fontSize: 12),
                  ),
                ),
                action: 'Open',
                onPressed: () => _openToyControl(context),
              ),
          ],
        ),
      ],
    );
  }
}

class _TrainerPage extends StatefulWidget {
  const _TrainerPage({
    required this.mode,
    required this.onSave,
    required this.onNotify,
  });

  final _TrainerMode mode;
  final ValueChanged<LocalAppData> onSave;
  final ValueChanged<String> onNotify;

  @override
  State<_TrainerPage> createState() => _TrainerPageState();
}

class _TrainerPageState extends State<_TrainerPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  );
  final _focus = FocusNode();
  Timer? _ticker;
  bool _running = false;
  int _seconds = 0;
  int _count = 0;
  int _bpm = 90;
  int _targetSeconds = 120;
  int _targetCount = 50;
  int _cooldownLeft = 0;
  bool _immersive = false;
  List<MediaItem> _media = const [];
  int _mediaIndex = 0;
  Timer? _mediaTimer;

  Future<void> _setImmersive(bool value) async {
    setState(() => _immersive = value);
    _mediaTimer?.cancel();
    if (!value) return;
    final items = [...await loadLibrary(_readData().libraryFolders)]..shuffle();
    if (!mounted || !_immersive) return;
    setState(() {
      _media = items;
      _mediaIndex = 0;
    });
    _mediaTimer = Timer.periodic(const Duration(seconds: 12), (_) {
      if (mounted && _media.isNotEmpty) {
        setState(() => _mediaIndex = (_mediaIndex + 1) % _media.length);
      }
    });
  }

  Widget _backdrop(Widget content) {
    if (!_immersive || _media.isEmpty) {
      return _WorkspaceBackground(child: content);
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedSwitcher(
          duration: _ms(900),
          child: KeyedSubtree(
            key: ValueKey(_mediaIndex),
            child: FeedTile(
              item: _media[_mediaIndex],
              active: true,
              paused: false,
              muted: true,
            ),
          ),
        ),
        const ColoredBox(color: Color(0xA6000000)),
        content,
      ],
    );
  }

  late _TrainerToyLink _toyLink = _savedTrainerToyLink(widget.mode.name);
  late double _toyPower = _readData().trainerToyPower / 100;
  final _toyClock = Stopwatch();
  final _toyRandom = Random();
  Timer? _toyTimer;
  DateTime _toyEventAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _rampSeconds = 0;
  double _teaseLevel = 0;
  double _teaseUntil = 0;

  double get _toyProgress =>
      (_usesCount ? _count / _targetCount : _seconds / _targetSeconds).clamp(
        0.0,
        1.0,
      );

  double _toyShape() {
    final sinceEvent = DateTime.now().difference(_toyEventAt).inMilliseconds;
    final t = _toyClock.elapsedMilliseconds / 1000;
    final beat = widget.mode == _TrainerMode.beat;
    final hit = sinceEvent < (beat ? math.min(180, 30000 ~/ _bpm) : 160);
    if (widget.mode == _TrainerMode.edge && _cooldownLeft > 0) return 0;
    switch (_toyLink) {
      case _TrainerToyLink.off:
        return 0;
      case _TrainerToyLink.pulse:
        return hit ? 1 : 0;
      case _TrainerToyLink.accent:
        return hit ? (_count % 4 == 1 ? 1 : .45) : 0;
      case _TrainerToyLink.build:
        final level = .2 + .8 * _toyProgress;
        return beat ? (hit ? level : 0) : level;
      case _TrainerToyLink.steady:
        return 1;
      case _TrainerToyLink.wave:
        return .5 - .5 * math.cos(t * 2 * math.pi / 6);
      case _TrainerToyLink.tease:
        if (t >= _teaseUntil) {
          _teaseUntil = t + 1 + _toyRandom.nextDouble() * 3;
          _teaseLevel = _toyRandom.nextBool()
              ? .3 + _toyRandom.nextDouble() * .7
              : 0;
        }
        return _teaseLevel;
      case _TrainerToyLink.ramp:
        return math.min(1, .25 + .75 * _rampSeconds / 60);
      case _TrainerToyLink.milestone:
        return _count > 0 && _count % 10 == 0 && sinceEvent < 700 ? 1 : 0;
      case _TrainerToyLink.cue:
        return sinceEvent < 300 ? .35 : 0;
    }
  }

  void _driveToy() {
    final cap = _deviceCap();
    if (cap <= 0 || _toyLink == _TrainerToyLink.off) return;
    _toys.vibrate(cap * _toyPower * _toyShape());
  }

  void _toyEvent() {
    _toyEventAt = DateTime.now();
    _driveToy();
  }

  void _saveToyPower(double value) => widget.onSave(
    _readData().copyWith(trainerToyPower: (value * 100).round()),
  );

  void _startToyDrive() {
    _toyClock.start();
    _toyTimer?.cancel();
    _toyTimer = Timer.periodic(
      const Duration(milliseconds: 100),
      (_) => _driveToy(),
    );
    _driveToy();
  }

  void _stopToyDrive() {
    _toyTimer?.cancel();
    _toyTimer = null;
    _toyClock.stop();
  }

  bool get _usesCount =>
      widget.mode == _TrainerMode.count || widget.mode == _TrainerMode.edge;

  bool get _targetReached =>
      _usesCount ? _count >= _targetCount : _seconds >= _targetSeconds;

  @override
  void initState() {
    super.initState();
    if (widget.mode == _TrainerMode.edge) _targetCount = 5;
    _safeStopSignal.addListener(_onSafeStop);
  }

  void _onSafeStop() {
    _mediaTimer?.cancel();
    if (_running) _pause();
  }

  @override
  void dispose() {
    _safeStopSignal.removeListener(_onSafeStop);
    _stopToyDrive();
    _ticker?.cancel();
    _mediaTimer?.cancel();
    if (_toys.connected) _toys.stopAll();
    if (_running) keepScreenOn(false);
    _pulse.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _start() {
    setState(() => _running = true);
    keepScreenOn(true);
    _focus.requestFocus();
    _ticker?.cancel();
    _startToyDrive();
    if (widget.mode == _TrainerMode.beat) {
      final interval = Duration(milliseconds: 60000 ~/ _bpm);
      var elapsedMs = 0;
      _ticker = Timer.periodic(interval, (_) {
        elapsedMs += interval.inMilliseconds;
        _pulse.forward(from: 0);
        setState(() {
          _count++;
          _seconds = elapsedMs ~/ 1000;
        });
        _toyEvent();
        if (_seconds >= _targetSeconds) _pause();
      });
    } else {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        setState(() {
          _seconds++;
          if (_cooldownLeft > 0) _cooldownLeft--;
        });
        if (widget.mode == _TrainerMode.edge && _cooldownLeft == 0) {
          _rampSeconds++;
        }
        if (widget.mode == _TrainerMode.hold && _seconds >= _targetSeconds) {
          _pause();
        }
      });
    }
  }

  void _pause() {
    _ticker?.cancel();
    _stopToyDrive();
    if (_toys.connected) _toys.stopAll();
    keepScreenOn(false);
    setState(() => _running = false);
  }

  void _tap() {
    if (!_running) return;
    if (widget.mode == _TrainerMode.edge && _cooldownLeft > 0) return;
    _pulse.forward(from: 0);
    setState(() {
      _count++;
      if (widget.mode == _TrainerMode.edge) {
        _cooldownLeft = 30;
        _rampSeconds = 0;
      }
    });
    _toyEvent();
    if (widget.mode == _TrainerMode.count && _count >= _targetCount) _pause();
  }

  void _finish() {
    _pause();
    final xp = _trainingXp(_seconds, _targetReached);
    final current = _readData();
    widget.onSave(
      current.copyWith(
        xp: current.xp + xp,
        trainingRuns: [
          ...current.trainingRuns,
          TrainingRun(
            mode: widget.mode.name,
            at: DateTime.now(),
            seconds: _seconds,
            count: _count,
            targetReached: _targetReached,
            xp: xp,
          ),
        ],
      ),
    );
    if (xp > 0) unawaited(_playCompletionSound(current));
    widget.onNotify('${widget.mode.title} logged · +$xp XP');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final mode = widget.mode;
    final progress = _usesCount
        ? _count / _targetCount
        : _seconds / _targetSeconds;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): _tap,
        const SingleActivator(LogicalKeyboardKey.enter): _tap,
      },
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        child: Scaffold(
          backgroundColor: _bg,
          body: _backdrop(
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'Back (run is not saved)',
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                        const SizedBox(width: 8),
                        Icon(mode.icon, color: _pink),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _WindowDragArea(
                            child: Text(
                              mode.title,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                        AnimatedBuilder(
                          animation: _toys,
                          builder: (context, _) =>
                              _toys.connected && _readData().devicesEnabled
                              ? Padding(
                                  padding: const EdgeInsets.only(right: 10),
                                  child: FilledButton(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: const Color(0xFFFF6B81),
                                    ),
                                    onPressed: () {
                                      _pause();
                                      _toys.stopAll();
                                    },
                                    child: Text(
                                      'STOP · ${_toys.toys.length} device(s)',
                                    ),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                        if (_desktopWindow) const _WindowControls(),
                      ],
                    ),
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                mode.description,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: _muted),
                              ),
                              const SizedBox(height: 18),
                              if (!_running && _seconds == 0) ..._setup(),
                              const SizedBox(height: 18),
                              _ring(progress),
                              const SizedBox(height: 22),
                              _controls(),
                              if (_running &&
                                  _toys.connected &&
                                  _toyLink != _TrainerToyLink.off)
                                SizedBox(
                                  width: 420,
                                  child: _TrainerToyPower(
                                    power: _toyPower,
                                    onChanged: (value) =>
                                        setState(() => _toyPower = value),
                                    onChangeEnd: _saveToyPower,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _setup() => [
    _TrainerToySetup(
      mode: widget.mode.name,
      link: _toyLink,
      power: _toyPower,
      onLink: (link) {
        setState(() => _toyLink = link);
        widget.onSave(_withTrainerToyLink(widget.mode.name, link));
      },
      onPower: (value) => setState(() => _toyPower = value),
      onPowerEnd: _saveToyPower,
    ),
    if (_readData().libraryFolders.isNotEmpty) ...[
      SizedBox(
        width: 380,
        child: Material(
          type: MaterialType.transparency,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Immersive background from your Library'),
            subtitle: const Text('Shuffled videos and pictures, muted.'),
            value: _immersive,
            onChanged: _setImmersive,
          ),
        ),
      ),
      const SizedBox(height: 10),
    ],
    if (widget.mode == _TrainerMode.beat)
      _PillTabs<int>(
        value: _bpm,
        options: const {
          60: '60 bpm',
          90: '90 bpm',
          120: '120 bpm',
          150: '150 bpm',
        },
        onChanged: (value) => setState(() => _bpm = value),
      ),
    if (widget.mode == _TrainerMode.beat) const SizedBox(height: 10),
    if (_usesCount)
      _PillTabs<int>(
        value: _targetCount,
        options: widget.mode == _TrainerMode.edge
            ? const {3: '3 edges', 5: '5 edges', 8: '8 edges', 12: '12 edges'}
            : const {
                20: '20 reps',
                50: '50 reps',
                100: '100 reps',
                200: '200 reps',
              },
        onChanged: (value) => setState(() => _targetCount = value),
      )
    else
      _PillTabs<int>(
        value: _targetSeconds,
        options: const {60: '1 min', 120: '2 min', 300: '5 min', 600: '10 min'},
        onChanged: (value) => setState(() => _targetSeconds = value),
      ),
  ];

  Widget _ring(double progress) => AnimatedBuilder(
    animation: _pulse,
    builder: (context, _) {
      final beat = 1 - Curves.easeOut.transform(_pulse.value);
      return GestureDetector(
        onTap: _usesCount ? _tap : null,
        child: Container(
          width: 280,
          height: 280,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: _accent.withValues(alpha: .15 + .45 * beat),
                blurRadius: 30 + 50 * beat,
                spreadRadius: 4 * beat,
              ),
            ],
          ),
          child: CustomPaint(
            painter: _RingPainter(progress.clamp(0, 1).toDouble(), _accent),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _usesCount ? '$_count' : _formatClock(_seconds),
                    style: const TextStyle(
                      fontFamily: _mono,
                      fontSize: 56,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    _usesCount
                        ? 'of $_targetCount · ${_formatClock(_seconds)}'
                        : widget.mode == _TrainerMode.beat
                        ? '$_count beats · target ${_formatClock(_targetSeconds)}'
                        : 'target ${_formatClock(_targetSeconds)}',
                    style: const TextStyle(color: _muted),
                  ),
                  if (_cooldownLeft > 0)
                    Text(
                      'Cool down · $_cooldownLeft s',
                      style: TextStyle(
                        color: _pink,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  if (_targetReached)
                    Text(
                      'TARGET REACHED',
                      style: TextStyle(
                        color: _pink,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.6,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _controls() => Wrap(
    spacing: 10,
    runSpacing: 10,
    alignment: WrapAlignment.center,
    children: [
      if (!_running)
        FilledButton(
          onPressed: _start,
          child: Text(_seconds == 0 ? 'Start' : 'Resume'),
        )
      else
        OutlinedButton(onPressed: _pause, child: const Text('Pause')),
      if (_running && _usesCount)
        FilledButton(
          onPressed: widget.mode == _TrainerMode.edge && _cooldownLeft > 0
              ? null
              : _tap,
          child: Text(widget.mode == _TrainerMode.edge ? 'Edge!' : '+1 rep'),
        ),
      if (_seconds > 0 || _count > 0)
        FilledButton(
          onPressed: _finish,
          child: Text(
            'Finish & claim +${_trainingXp(_seconds, _targetReached)} XP',
          ),
        ),
    ],
  );
}

class _GoalsCard extends StatelessWidget {
  const _GoalsCard({required this.goals});

  final List<SaGoal> goals;

  @override
  Widget build(BuildContext context) => _Surface(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Your goals', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        const Text(
          'Imported from your Sissy Academy save.',
          style: TextStyle(color: _muted, fontSize: 12),
        ),
        const SizedBox(height: 10),
        for (final goal in goals)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.flag_rounded, color: _pink, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        goal.title,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      if (goal.description.isNotEmpty)
                        Text(
                          goal.description,
                          style: const TextStyle(color: _muted),
                        ),
                    ],
                  ),
                ),
                _Tag(
                  label: goal.status == 'in_progress'
                      ? 'In progress'
                      : goal.status.isEmpty
                      ? 'Goal'
                      : goal.status,
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// Course import: [{"title", "description", "modules": [{"title", "description"}]}]

Future<void> _importCourses(
  BuildContext context,
  ValueChanged<LocalAppData> onSave,
  ValueChanged<String> onNotify,
) async {
  try {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (file == null) return;
    final decoded = jsonDecode(utf8.decode(await file.readAsBytes()));
    final list = decoded is Map ? decoded['courses'] : decoded;
    if (list is! List) {
      throw const FormatException('Expected a JSON array of courses.');
    }
    final current = _readData();
    final known = {
      for (final course in current.academyCourses)
        course.title.trim().toLowerCase(),
    };
    final added = <AcademyCourse>[];
    for (final raw in list) {
      if (raw is! Map || raw['title'] is! String) {
        throw const FormatException('Every course needs a title.');
      }
      final title = (raw['title'] as String).trim();
      if (title.isEmpty || !known.add(title.toLowerCase())) continue;
      final modules = <AcademyModule>[];
      for (final module in (raw['modules'] as List?) ?? const []) {
        if (module is Map && module['title'] is String) {
          modules.add(
            AcademyModule(
              id: _newId(),
              title: (module['title'] as String).trim(),
              description: (module['description'] as String? ?? '').trim(),
              xp: ((module['xp'] as num?)?.toInt() ?? 0).clamp(0, 500),
            ),
          );
        }
      }
      final id = _newId();
      added.add(
        AcademyCourse(
          id: id,
          title: title,
          description: (raw['description'] as String? ?? '').trim(),
          modules: modules,
          image: await _importCourseImage(raw['image'], file.path, id),
        ),
      );
    }
    onSave(
      current.copyWith(academyCourses: [...current.academyCourses, ...added]),
    );
    onNotify('${added.length} course(s) imported.');
  } on PlatformException catch (error) {
    onNotify('Could not open the file picker: $error');
  } on FormatException catch (error) {
    onNotify('Import failed: ${_jsonProblem(error)}');
  } on TypeError catch (error) {
    onNotify('Import failed: invalid field type ($error).');
  }
}

// ---------------------------------------------------------------------------
// Section banners: the active artwork set on every section page.

const _sectionArt = <AppSection, List<String>>{
  AppSection.tasks: ['card_tasks'],
  AppSection.progress: ['card_progress'],
  AppSection.achievements: ['card_trophies'],
  AppSection.academy: ['card_academy'],
  AppSection.library: ['card_library', 'hero'],
  AppSection.lockedUp: ['card_chastity'],
  AppSection.settings: ['card_settings', 'sidebar_mascot'],
};

class _SectionBanner extends StatelessWidget {
  const _SectionBanner({required this.section});

  final AppSection section;

  @override
  Widget build(BuildContext context) {
    final names = _sectionArt[section] ?? const <String>[];
    final asset = names.map(_uiAsset).whereType<String>().firstOrNull;
    if (asset == null) return const SizedBox.shrink();
    final compact = MediaQuery.sizeOf(context).width < 700;
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: _Reveal(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: SizedBox(
            height: compact ? 130 : 190,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(asset, fit: BoxFit.cover),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        _bg.withValues(alpha: .92),
                        _bg.withValues(alpha: .35),
                        _bg.withValues(alpha: .05),
                      ],
                      stops: const [0, .45, 1],
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: _glassBorder),
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: _accent.withValues(alpha: .18),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: _accent.withValues(alpha: .55),
                          ),
                          boxShadow: _glow(.35, 20),
                        ),
                        child: Icon(section.icon, color: _pink, size: 26),
                      ),
                      const SizedBox(width: 16),
                      Flexible(
                        child: Text(
                          section.label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: _ink,
                            fontSize: compact ? 22 : 30,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Library: the feed itself is LibraryView in sagittarix_core (library.dart);
// this app lends it its settings, theme, artwork, toys and window chrome.

LibrarySettings _librarySettings(LocalAppData data) => LibrarySettings(
  libraryFolders: data.libraryFolders,
  libraryFavorites: data.libraryFavorites,
  libraryMuted: data.libraryMuted,
  libraryKind: data.libraryKind,
  libraryMinVideos: data.libraryMinVideos,
  libraryAutoSeconds: data.libraryAutoSeconds,
  funscriptSync: data.funscriptSync,
);

LocalAppData _withLibrarySettings(LocalAppData data, LibrarySettings library) =>
    data.copyWith(
      libraryFolders: library.libraryFolders,
      libraryFavorites: library.libraryFavorites,
      libraryMuted: library.libraryMuted,
      libraryKind: library.libraryKind,
      libraryMinVideos: library.libraryMinVideos,
      libraryAutoSeconds: library.libraryAutoSeconds,
      funscriptSync: library.funscriptSync,
    );

class _AppLibraryHost implements LibraryHost {
  const _AppLibraryHost();

  @override
  LibrarySettings get settings => _librarySettings(_readData());

  @override
  ThemeData theme() => _buildTheme(_accent);

  @override
  String? art(String name) => _uiAsset(name);

  @override
  ToyHub get toys => _toys;

  @override
  double toyCap() => _deviceCap();

  @override
  bool get desktop => _desktopWindow;

  @override
  Widget windowControls() => const _WindowControls();

  @override
  Widget dragArea({required Widget child}) => _WindowDragArea(child: child);
}

// ---------------------------------------------------------------------------
// Trophy artwork (assets/ui/trophies/<category>.webp).

const _trophyArtByCategory = {
  'Training': 'training',
  'Progress': 'progress',
  'Chastity': 'chastity',
  'Academy': 'academy',
  'Anal & Stretching': 'anal',
  'Prostate & Squirt': 'prostate',
  'Public Humiliation': 'public',
  'Oral & Throat': 'oral',
  'Cuckold & Humiliation': 'cuckold',
  'Pegging & Femdom': 'pegging',
  'Collection': 'collection',
  'Style & Confidence': 'style',
  'Extreme': 'extreme',
};

/// The active artwork set may bring its own trophies
/// (`assets/ui/<set>/trophies/`); the shared ones fill the gaps.
String? _trophyAsset(String category) {
  final name = _trophyArtByCategory[category] ?? 'default';
  for (final candidate in [name, 'default']) {
    for (final dir in ['assets/ui/$_artSet/trophies', 'assets/ui/trophies']) {
      final path = '$dir/$candidate.webp';
      if (_uiAssets.contains(path)) return path;
    }
  }
  return null;
}

class _TrophyArt extends StatelessWidget {
  const _TrophyArt({
    required this.category,
    required this.unlocked,
    required this.icon,
  });

  final String category;
  final bool unlocked;
  final IconData icon;

  static const _grey = ColorFilter.matrix([
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0, 0, 0, 1, 0, //
  ]);

  @override
  Widget build(BuildContext context) {
    final asset = _trophyAsset(category);
    Widget art = asset == null
        ? Icon(icon, color: _pink)
        : Image.asset(asset, fit: BoxFit.cover, width: 56, height: 56);
    if (!unlocked && asset != null) {
      art = Opacity(
        opacity: .45,
        child: ColorFiltered(colorFilter: _grey, child: art),
      );
    }
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: unlocked ? _accent.withValues(alpha: .7) : _glassBorder,
        ),
        boxShadow: unlocked ? _glow(.35, 14) : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: Stack(
          fit: StackFit.expand,
          children: [
            art,
            if (!unlocked)
              const Align(
                alignment: Alignment.bottomRight,
                child: Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.lock_rounded, size: 14, color: _muted),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Devices via Intiface Central; the backend itself is in sagittarix_core.

final _intiface = IntifaceHub(_toyHost);

/// Power cap (0–1) when device control is on and connected, otherwise 0.
double _deviceCap() {
  final data = _readData();
  if (!data.devicesEnabled || !_toys.connected) return 0;
  return data.deviceMaxPower / 100;
}

class _DeviceSettings extends StatefulWidget {
  const _DeviceSettings({required this.data, required this.onSave});

  final LocalAppData data;
  final ValueChanged<LocalAppData> onSave;

  @override
  State<_DeviceSettings> createState() => _DeviceSettingsState();
}

class _DeviceSettingsState extends State<_DeviceSettings> {
  late final _url = TextEditingController(text: widget.data.deviceUrl);
  late final _lovenseAddress = TextEditingController(
    text: widget.data.lovenseAddress,
  );

  @override
  void dispose() {
    _url.dispose();
    _lovenseAddress.dispose();
    super.dispose();
  }

  bool get _isLovense => widget.data.deviceBackend == 'lovense';

  void _connect() {
    if (_isLovense) {
      final address = _lovenseAddress.text.trim();
      widget.onSave(_readData().copyWith(lovenseAddress: address));
      _lovense.connect(address);
    } else {
      final url = _url.text.trim();
      widget.onSave(_readData().copyWith(deviceUrl: url));
      _intiface.connect(url);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final hub = _isLovense ? _lovense : _intiface;
    return _Surface(
      child: AnimatedBuilder(
        animation: hub,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Devices', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            const Text(
              'Optional. Control your toys from sagitt.puppy: the Toy control '
              'panel, trainer modes (Keep the Beat pulses on every beat, '
              'Edging vibrates until you log an edge) and an optional reward '
              'buzz for completed tasks. STOP, pause, finish or leaving a '
              'screen always stops everything.',
              style: TextStyle(color: _muted),
            ),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Use toys'),
                value: data.devicesEnabled,
                onChanged: (value) {
                  if (!value) {
                    _intiface.disconnect();
                    _lovense.disconnect();
                  }
                  widget.onSave(_readData().copyWith(devicesEnabled: value));
                },
              ),
            ),
            if (data.devicesEnabled) ...[
              const Text(
                'Connect through',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              _PillTabs<String>(
                value: data.deviceBackend,
                options: const {
                  'lovense': 'Lovense Remote',
                  'intiface': 'Intiface Central',
                },
                onChanged: (value) {
                  if (value == data.deviceBackend) return;
                  (_isLovense ? _lovense : _intiface).disconnect();
                  widget.onSave(_readData().copyWith(deviceBackend: value));
                },
              ),
              const SizedBox(height: 10),
              Text(
                _isLovense
                    ? 'In the Lovense Remote app (phone or PC) open Discover → '
                          'Game Mode and turn on "Enable LAN". Enter the Local '
                          'IP it shows (for Lovense Remote on this PC keep '
                          '127.0.0.1). Both devices must be on the same Wi-Fi.'
                    : 'Install Intiface Central, press Start Server and '
                          'connect here. Works with Lovense, We-Vibe, Kiiroo, '
                          'Satisfyer and many more over Bluetooth.',
                style: const TextStyle(color: _muted, fontSize: 13),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 300,
                    child: TextField(
                      key: ValueKey(data.deviceBackend),
                      controller: _isLovense ? _lovenseAddress : _url,
                      decoration: InputDecoration(
                        labelText: _isLovense
                            ? 'Local IP from Game Mode (e.g. 192.168.1.23)'
                            : 'Intiface server address',
                        isDense: true,
                      ),
                      onSubmitted: (_) => _connect(),
                    ),
                  ),
                  if (hub.connected)
                    OutlinedButton(
                      onPressed: hub.disconnect,
                      child: const Text('Disconnect'),
                    )
                  else
                    FilledButton(
                      onPressed: _connect,
                      child: const Text('Connect'),
                    ),
                  if (hub.connected)
                    OutlinedButton(
                      onPressed: hub.scanning ? null : hub.scan,
                      child: Text(
                        hub.scanning
                            ? 'Scanning…'
                            : _isLovense
                            ? 'Refresh toys'
                            : 'Scan for devices',
                      ),
                    ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFFF6B81),
                    ),
                    onPressed: hub.stopAll,
                    child: const Text('STOP ALL'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                hub.status,
                style: TextStyle(
                  color: hub.connected ? _pink : _muted,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (hub.error != null)
                Text(
                  hub.error!,
                  style: const TextStyle(color: Color(0xFFFF8FA0)),
                ),
              const SizedBox(height: 8),
              if (_isLovense)
                LovenseToysPanel(
                  hub: _lovense,
                  store: _AppToyStore(widget.onSave),
                )
              else
                IntifaceMotorsPanel(
                  hub: _intiface,
                  store: _AppToyStore(widget.onSave),
                ),
              if (!_isLovense)
                for (final toy in hub.toys)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        Icon(Icons.vibration_rounded, color: _pink, size: 20),
                        const SizedBox(width: 10),
                        Expanded(child: Text(toy.name)),
                        Flexible(
                          child: Text(
                            toy.detail,
                            textAlign: TextAlign.right,
                            style: const TextStyle(color: _muted, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
              if (hub.connected && hub.toys.isEmpty)
                Text(
                  _isLovense
                      ? 'No toys yet: connect them in Lovense Remote first.'
                      : 'No toys yet: press Scan with your toy switched on.',
                  style: const TextStyle(color: _muted),
                ),
              const SizedBox(height: 10),
              Text(
                'Maximum power: ${data.deviceMaxPower}%',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              Slider(
                value: data.deviceMaxPower.toDouble(),
                min: 10,
                max: 100,
                divisions: 9,
                label: '${data.deviceMaxPower}%',
                onChanged: (value) => widget.onSave(
                  _readData().copyWith(deviceMaxPower: value.round()),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Reward buzz for completed tasks'),
                  subtitle: const Text('Three short pulses at your limit.'),
                  value: data.deviceRewardBuzz,
                  onChanged: (value) => widget.onSave(
                    _readData().copyWith(deviceRewardBuzz: value),
                  ),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Sync toys with Library videos'),
                  subtitle: const Text(
                    'When "video.funscript" sits next to "video.mp4", the '
                    'toy follows the video while it plays.',
                  ),
                  value: data.funscriptSync,
                  onChanged: (value) =>
                      widget.onSave(_readData().copyWith(funscriptSync: value)),
                ),
              ),
              const SizedBox(height: 10),
              ToyPatternsPanel(store: _AppToyStore(widget.onSave)),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: () => _openToyControl(context),
                    icon: const Icon(Icons.tune_rounded),
                    label: const Text('Open toy control'),
                  ),
                  OutlinedButton(
                    onPressed: hub.connected && hub.toys.isNotEmpty
                        ? () {
                            hub.vibrate(data.deviceMaxPower / 100);
                            Future<void>.delayed(
                              const Duration(seconds: 2),
                              hub.stopAll,
                            );
                          }
                        : null,
                    child: const Text('Test for 2 seconds'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

void _openToyControl(
  BuildContext context, {
  String pattern = '',
  int minutes = 0,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => Theme(
      data: _buildTheme(_accent),
      child: _ToyControlPage(pattern: pattern, minutes: minutes),
    ),
  ),
);

// ---------------------------------------------------------------------------
// Background reminders.
//
// Android / iOS: the next few days of reminders are planned up front and
// handed to the OS scheduler, so they arrive even when the app is closed.
// Windows: the app keeps running in the tray and shows a small corner popup
// (the main window shrinks into a borderless always-on-top card), a Windows
// notification, or both. While the app is open and focused the same card
// slides in over the app instead.

// The reminder model is Reminder in sagittarix_core (reminders.dart); this
// app chooses the words and which section a reminder opens.
typedef _Reminder = Reminder;
typedef _ReminderKind = ReminderKind;

Reminder _phraseReminder(UserPhrase phrase, bool neutral) => Reminder(
  ReminderKind.phrase,
  neutral ? 'sagitt.puppy' : 'sagitt.puppy · reminder',
  neutral ? 'A new reminder is ready.' : phrase.text,
  phraseId: phrase.id,
);

Reminder _taskEndingReminder(TaskItem task, bool neutral) => Reminder(
  ReminderKind.taskEnding,
  'Task ends in 5 minutes',
  neutral ? 'Your current item is almost due.' : task.title,
);

Reminder _newTaskReminder(TaskItem? task, bool neutral) => Reminder(
  ReminderKind.newTask,
  'New task',
  neutral || task == null ? 'A new task is waiting for you.' : task.title,
);

Reminder _dailyReminder(bool neutral) => Reminder(
  ReminderKind.daily,
  'Daily check-in',
  neutral
      ? 'Open sagitt.puppy to keep your streak.'
      : 'Nothing done today yet. Finish a task or a training to keep '
            'your streak, good boy.',
);

extension on Reminder {
  /// Section to open when the reminder is tapped.
  AppSection get section => switch (kind) {
    ReminderKind.taskEnding || ReminderKind.newTask => AppSection.tasks,
    _ => AppSection.home,
  };
}

/// Plans reminders from [from] for the next [days] days, sorted by time.
List<(DateTime, _Reminder)> _planReminders(
  LocalAppData data,
  DateTime from, {
  int days = 3,
  int limit = 120,
  Random? random,
}) {
  final rnd = random ?? Random();
  final end = from.add(Duration(days: days));
  final neutral = data.neutralMode;
  final plan = <(DateTime, _Reminder)>[];

  // Phrases, following the same schedule rules as the desktop timer.
  bool allowed(DateTime t) =>
      _hourInRange(
        t.hour,
        data.phraseActiveStartHour,
        data.phraseActiveEndHour,
      ) &&
      !_hourInRange(t.hour, data.phraseQuietStartHour, data.phraseQuietEndHour);
  if (data.phraseNotifications && !data.globalPause) {
    final gap = math.max(
      data.phraseMinIntervalMinutes,
      (60 / math.max(1, data.phraseMaxPerHour)).ceil(),
    );
    var t = from;
    if (data.phraseNotifiedAt.isNotEmpty) {
      final last = data.phraseNotifiedAt.reduce((a, b) => a.isAfter(b) ? a : b);
      final next = last.add(Duration(minutes: gap));
      if (next.isAfter(t)) t = next;
    }
    String? lastId = data.currentPhraseId;
    var guard = 0;
    while (t.isBefore(end) && guard++ < 2000) {
      t = t.add(Duration(minutes: gap + rnd.nextInt(gap + 1)));
      if (!allowed(t)) {
        // Jump to the start of the next allowed hour, then a random minute.
        var hours = 0;
        var probe = DateTime(t.year, t.month, t.day, t.hour);
        while (!allowed(probe) && hours++ < 48) {
          probe = probe.add(const Duration(hours: 1));
        }
        if (hours >= 48) break;
        t = probe.add(Duration(minutes: rnd.nextInt(math.min(gap, 50) + 1)));
        if (!allowed(t)) continue;
      }
      if (!t.isBefore(end)) break;
      final phrase = _pickPhrase(
        _eligiblePhrases(data, t, forNotification: true),
        avoidId: lastId,
      );
      if (phrase == null) continue;
      lastId = phrase.id;
      plan.add((t, _phraseReminder(phrase, neutral)));
    }
  }

  if (data.taskReminders && !data.globalPause) {
    final task = _assignedTask(data);
    if (task != null &&
        data.taskStartedAt != null &&
        task.durationMinutes >= 10) {
      final at = data.taskStartedAt!.add(
        Duration(minutes: task.durationMinutes - 5),
      );
      if (at.isAfter(from)) plan.add((at, _taskEndingReminder(task, neutral)));
    }
    if (data.autoNextTask &&
        data.nextTaskAt != null &&
        data.nextTaskAt!.isAfter(from)) {
      plan.add((data.nextTaskAt!, _newTaskReminder(null, neutral)));
    }
    for (final task in data.tasks) {
      if (!task.enabled || !task.scheduled) continue;
      for (var d = 0; d <= days; d++) {
        final at = _scheduledAt(
          task,
          DateTime(from.year, from.month, from.day + d),
        );
        if (at != null && at.isAfter(from) && at.isBefore(end)) {
          plan.add((at, _newTaskReminder(task, neutral)));
        }
      }
    }
  }

  final lock = data.activeSession?.lock;
  if (lock != null &&
      !lock.hideTimer &&
      lock.plannedEnd.isAfter(from) &&
      lock.plannedEnd.isBefore(end)) {
    plan.add((
      lock.plannedEnd,
      const _Reminder(
        _ReminderKind.daily,
        'Release time',
        'Your lock time is up. You may unlock now.',
      ),
    ));
  }

  if (data.dailyReminder) {
    final doneToday =
        _completedOnServiceDay(
          data,
          _serviceDayStart(from, data.serviceDayStartHour),
        ) >
        0;
    for (var d = 0; d <= days; d++) {
      final day = DateTime(from.year, from.month, from.day + d);
      final at = DateTime(day.year, day.month, day.day, data.dailyReminderHour);
      if (!at.isAfter(from) || !at.isBefore(end)) continue;
      if (d == 0 && doneToday) continue;
      plan.add((at, _dailyReminder(neutral)));
    }
  }

  plan.sort((a, b) => a.$1.compareTo(b.$1));
  return plan.take(limit).toList();
}

// ---- Android / iOS: OS-scheduled notifications ----------------------------

bool get _scheduledReminders => ReminderScheduler.supported;

/// Set when a reminder notification or popup asks to open a section.
final _openSectionRequest = ValueNotifier<AppSection?>(null);

final _reminderScheduler = ReminderScheduler(
  androidIcon: '@drawable/ic_stat_goodboy',
  payloadOf: (reminder) => reminder.section.name,
  onOpen: (payload) => _openSectionRequest.value = AppSection.values
      .where((item) => item.name == payload)
      .firstOrNull,
);

/// Reminders currently handed to the OS (for the settings screen).
ValueNotifier<int> get _scheduledCount => _reminderScheduler.scheduledCount;

Future<bool> _initLocalNotifications() => _reminderScheduler.init();

/// Asks the OS for permission to show notifications. Returns the result.
Future<bool> _requestNotificationPermission() =>
    _reminderScheduler.requestPermission();

/// Fingerprint of everything that changes the plan, to skip no-op reschedules.
String _planKey(LocalAppData data, DateTime now) => jsonEncode([
  data.phraseNotifications,
  data.phraseActiveStartHour,
  data.phraseActiveEndHour,
  data.phraseQuietStartHour,
  data.phraseQuietEndHour,
  data.phraseMaxPerHour,
  data.phraseMinIntervalMinutes,
  data.phrases.length,
  data.maximumIntensity,
  data.neutralMode,
  data.globalPause,
  data.taskReminders,
  data.assignedTaskId,
  data.taskStartedAt?.toIso8601String(),
  data.autoNextTask,
  data.nextTaskAt?.toIso8601String(),
  data.dailyReminder,
  data.dailyReminderHour,
  _completedOnServiceDay(data, _serviceDayStart(now, data.serviceDayStartHour)),
  // Re-plan at least every 6 hours so the horizon keeps moving.
  now.millisecondsSinceEpoch ~/ const Duration(hours: 6).inMilliseconds,
]);

void _scheduleReminders(LocalAppData data, {bool force = false}) =>
    _reminderScheduler.schedule(
      key: (now) => _planKey(data, now),
      plan: (from, limit) => _planReminders(data, from, limit: limit),
      force: force,
    );

// ---- Windows: corner popup / in-app card ----------------------------------

typedef _PopupState = PopupState;

final _popup = ValueNotifier<_PopupState?>(null);

/// Shows [reminder] the best way for the platform and window state. Set by
/// the shell; a no-op until it starts.
Future<void> Function(_Reminder reminder) _deliverReminder = (_) async {};

/// Wraps the whole app so the reminder card can sit above every route.
class _ReminderLayer extends StatelessWidget {
  const _ReminderLayer({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<_PopupState?>(
    valueListenable: _popup,
    builder: (context, state, _) {
      if (state != null && state.window) {
        // The window is the popup: keep the app alive but off screen at a
        // normal size, so nothing re-lays out at popup size.
        return Stack(
          children: [
            Offstage(
              child: TickerMode(
                enabled: false,
                child: OverflowBox(
                  minWidth: 1280,
                  maxWidth: 1280,
                  minHeight: 800,
                  maxHeight: 800,
                  child: child,
                ),
              ),
            ),
            Positioned.fill(
              child: Theme(
                data: _buildTheme(_accent),
                child: state.mini
                    ? const _MiniPanel()
                    : state.flash
                    ? _FlashCard(text: state.reminder.body)
                    : _reminderCard(state),
              ),
            ),
          ],
        );
      }
      return Stack(
        children: [
          child,
          if (state != null)
            Positioned(
              top: 52,
              right: 16,
              width: math.min(400, MediaQuery.sizeOf(context).width - 32),
              child: Theme(
                data: _buildTheme(_accent),
                child: _reminderCard(state),
              ),
            ),
        ],
      );
    },
  );
}

/// Popup actions, wired by the shell.
class _ReminderActions {
  void Function(_Reminder reminder) open = (_) {};
  void Function() another = () {};
  void Function() dismiss = () {};
}

final _reminderActions = _ReminderActions();

Widget _reminderCard(PopupState state) => ReminderCard(
  key: ValueKey(state.reminder),
  state: state,
  seconds: _readData().popupSeconds,
  onOpen: (reminder) => _reminderActions.open(reminder),
  onAnother: () => _reminderActions.another(),
  onDismiss: () => _reminderActions.dismiss(),
);

/// Shrinks the hidden main window into a borderless corner popup.
Future<bool> _enterPopupWindow() =>
    enterPopupWindow(setSkipTaskbar: _setSkipTaskbar);

/// Turns the popup back into the normal app window, hidden or opened.
Future<void> _leavePopupWindow({required bool open}) =>
    leavePopupWindow(open: open, setSkipTaskbar: _setSkipTaskbar);

class _RemindersSettings extends StatefulWidget {
  const _RemindersSettings({
    required this.data,
    required this.onSave,
    required this.onNotify,
  });

  final LocalAppData data;
  final ValueChanged<LocalAppData> onSave;
  final ValueChanged<String> onNotify;

  @override
  State<_RemindersSettings> createState() => _RemindersSettingsState();
}

class _RemindersSettingsState extends State<_RemindersSettings> {
  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final onSave = widget.onSave;
    final plan = _planReminders(data, DateTime.now(), days: 1, limit: 3);
    return _Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Reminders', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(
            _desktopWindow
                ? 'sagitt.puppy keeps running in the tray and pops up in the '
                      'corner of the screen. Phrase timing follows the '
                      'schedule above.'
                : _scheduledReminders
                ? 'Reminders for the next 3 days are handed to your phone, '
                      'so they arrive even when sagitt.puppy is closed. Opening '
                      'the app refreshes them.'
                : 'Reminders are not available on this platform.',
            style: const TextStyle(color: _muted),
          ),
          Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Task reminders'),
                  subtitle: const Text(
                    '5 minutes before a task ends, and when a new one is ready.',
                  ),
                  value: data.taskReminders,
                  onChanged: (value) =>
                      onSave(data.copyWith(taskReminders: value)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Daily check-in'),
                  subtitle: const Text(
                    'One nudge a day if nothing is done yet.',
                  ),
                  value: data.dailyReminder,
                  onChanged: (value) =>
                      onSave(data.copyWith(dailyReminder: value)),
                ),
              ],
            ),
          ),
          Wrap(
            spacing: 16,
            children: [
              if (data.dailyReminder)
                SizedBox(
                  width: _fieldWidth(context, 260),
                  child: _SettingsChoice(
                    title: 'Check-in time',
                    subtitle: 'Skipped once you finish something.',
                    value: data.dailyReminderHour,
                    options: {
                      for (var h = 6; h < 24; h++)
                        h: '${h.toString().padLeft(2, '0')}:00',
                    },
                    onChanged: (value) =>
                        onSave(data.copyWith(dailyReminderHour: value)),
                  ),
                ),
              if (_desktopWindow)
                SizedBox(
                  width: _fieldWidth(context, 260),
                  child: _SettingsChoice(
                    title: 'Popup stays for',
                    subtitle: 'Hovering keeps it open.',
                    value: data.popupSeconds,
                    options: const {
                      6: '6 seconds',
                      12: '12 seconds',
                      20: '20 seconds',
                      30: '30 seconds',
                      60: '1 minute',
                    },
                    onChanged: (value) =>
                        onSave(data.copyWith(popupSeconds: value)),
                  ),
                ),
            ],
          ),
          if (_desktopWindow) ...[
            const SizedBox(height: 10),
            const Text(
              'When sagitt.puppy is in the tray, show',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            _PillTabs<String>(
              value: data.reminderStyle,
              options: const {
                'popup': 'Corner popup',
                'toast': 'Windows notification',
                'both': 'Both',
              },
              onChanged: (value) => onSave(data.copyWith(reminderStyle: value)),
            ),
          ],
          if (_scheduledReminders) ...[
            const SizedBox(height: 12),
            ValueListenableBuilder<int>(
              valueListenable: _scheduledCount,
              builder: (context, count, _) => Text(
                '$count reminder(s) scheduled for the next 3 days.',
                style: TextStyle(color: _pink, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Some phones stop background alarms to save battery. If '
              'reminders do not arrive, set sagitt.puppy to "Unrestricted" in '
              'the battery settings.',
              style: TextStyle(color: _muted, fontSize: 12),
            ),
          ],
          if (plan.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text(
              'Coming up',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            for (final (time, reminder) in plan)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Icon(reminder.icon, size: 16, color: _pink),
                    const SizedBox(width: 8),
                    Text(
                      '${time.hour.toString().padLeft(2, '0')}:'
                      '${time.minute.toString().padLeft(2, '0')}',
                      style: const TextStyle(fontFamily: _mono),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        reminder.kind == _ReminderKind.phrase
                            ? 'Phrase (picked when it fires)'
                            : reminder.title,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: _muted),
                      ),
                    ),
                  ],
                ),
              ),
            if (_desktopWindow)
              const Text(
                'Phrase times on Windows are approximate: a random moment '
                'after the minimum gap.',
                style: TextStyle(color: _muted, fontSize: 12),
              ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (_scheduledReminders)
                FilledButton(
                  onPressed: () async {
                    final ok = await _requestNotificationPermission();
                    _scheduleReminders(_readData(), force: true);
                    widget.onNotify(
                      ok
                          ? 'Notifications allowed. Reminders scheduled.'
                          : 'Notifications are blocked. Allow them in the '
                                'system settings.',
                    );
                  },
                  child: const Text('Allow notifications'),
                ),
              OutlinedButton(
                onPressed: () async {
                  if (_scheduledReminders) {
                    if (!await _requestNotificationPermission()) {
                      widget.onNotify(
                        'Notifications are blocked. Allow them in the '
                        'system settings.',
                      );
                      return;
                    }
                    await _reminderScheduler.showNow(
                      title: 'sagitt.puppy',
                      body: 'Test reminder. This is how reminders look.',
                    );
                  } else {
                    if (_desktopWindow) {
                      widget.onNotify(
                        'Hide the window (close it to the tray) to see the '
                        'corner popup.',
                      );
                    }
                    await _deliverReminder(
                      const _Reminder(
                        _ReminderKind.test,
                        'Test reminder',
                        'This is how reminders look. Hover to keep it open.',
                      ),
                    );
                  }
                },
                child: const Text('Send a test reminder'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Sync between devices.
//
// Model: a "remote" is a dumb versioned store with two calls, pull() and
// push(state, ifVersion). The client does all merging (three-way, against
// the last state both sides agreed on), so the same code works for:
//   * a Windows computer on the local network (hub mode, implemented here),
//   * a future cloud account server (implement SyncRemote for it and add a
//     'cloud' kind in SyncRemoteInfo.remote; nothing else changes).
// LAN traffic is encrypted with AES-GCM. Pairing derives a temporary key
// from a one-time code shown on the hub; the hub then hands out a random
// 256-bit key used for every later request.

const _syncPrefsKey = 'sync';
const _syncPort = 47123;
const _syncDiscoveryPort = 47124;

/// Settings that belong to one device (paths, hardware, window behaviour).
const _syncLocalOnlyKeys = {
  'funscript_sync',
  'overlay_phrases',
  'overlay_interval_minutes',
  'tts_phrases',
  'auto_backups',
  'lock_pin_hash',
  'lock_pin_salt',
  'lock_after_minutes',
  'lock_biometric',
  'panic_key',
  'onboarded',
  'library_folders',
  'library_favorites',
  'library_muted',
  'library_shuffle',
  'library_kind',
  'library_min_videos',
  'library_auto_seconds',
  'devices_enabled',
  'device_url',
  'device_max_power',
  'device_backend',
  'lovense_address',
  'device_reward_buzz',
  'lovense_auto_connect',
  'trainer_toy_links',
  'trainer_toy_power',
  'lovense_toy_prefs',
  'custom_toy_patterns',
  'close_to_tray',
  'launch_at_sign_in',
  'start_hidden',
  'reminder_style',
  'popup_seconds',
  'sounds_enabled',
  'completion_sounds',
  'phrase_notified_at',
  'animations',
};

/// Identity of a record inside each synced list.
final _syncListIds = <String, String Function(Map<String, dynamic>)>{
  'tasks': (e) => '${e['id']}',
  'phrases': (e) => '${e['id']}',
  'academy_courses': (e) => '${e['id']}',
  'outfit_presets': (e) => '${e['name']}',
  'history': (e) => '${e['recorded_at']}|${e['task_id']}|${e['outcome']}',
  'sessions': (e) => '${e['started_at']}',
  'time_awards': (e) => '${e['awarded_at']}',
  'training_runs': (e) => '${e['at']}|${e['mode']}',
  'shop_items': (e) => '${e['id']}',
  'reward_items': (e) => '${e['id']}',
  'reward_draws': (e) => '${e['at']}|${e['item_id']}',
  'purchases': (e) => '${e['at']}|${e['name']}',
};

/// Lists sorted by this field after merging.
const _syncListTimeField = {
  'history': 'recorded_at',
  'sessions': 'started_at',
  'time_awards': 'awarded_at',
  'training_runs': 'at',
  'reward_draws': 'at',
};

/// String lists merged as sets (never shrink).
const _syncSetKeys = {
  'unlocked_achievement_ids',
  'sissy_academy_xp_class_ids',
  'claimed_challenges',
  'frozen_days',
};

/// Fields that only make sense together.
const _syncGroups = [
  [
    'assigned_task_id',
    'task_started_at',
    'next_task_at',
    'global_pause',
    'paused_at',
  ],
  ['time_tracker_started_at', 'time_tracker_last_claim_at'],
];

Map<String, dynamic> _syncedPart(LocalAppData data) {
  final json = jsonDecode(jsonEncode(data.toJson())) as Map<String, dynamic>;
  json.removeWhere((key, _) => _syncLocalOnlyKeys.contains(key));
  return json;
}

LocalAppData _withSyncedPart(LocalAppData local, Map<String, dynamic> synced) {
  final json = jsonDecode(jsonEncode(local.toJson())) as Map<String, dynamic>;
  final merged = <String, dynamic>{
    for (final entry in synced.entries)
      if (!_syncLocalOnlyKeys.contains(entry.key)) entry.key: entry.value,
    for (final entry in json.entries)
      if (_syncLocalOnlyKeys.contains(entry.key)) entry.key: entry.value,
  };
  return _dedupeTaskIds(LocalAppData.fromJson(merged));
}

final _syncRules = SyncRules(
  localOnlyKeys: _syncLocalOnlyKeys,
  listIds: _syncListIds,
  listTimeFields: _syncListTimeField,
  setKeys: _syncSetKeys,
  groups: _syncGroups,
  counterDayKey: 'counter_service_day',
  dailyCounters: const ['leaked_count', 'cock_mind_count'],
  additiveKeys: const ['xp', 'coins', 'streak_freezes'],
);

/// Merging, encryption, pairing and the LAN remote are in
/// package:sagittarix_core/lan_sync.dart; the hub service and its UI follow.

// ---- Service --------------------------------------------------------------
// The client and desktop hub are SyncService in sagittarix_core.

final _sync = SyncService(
  rules: _syncRules,
  prefsKey: _syncPrefsKey,
  port: _syncPort,
  discoveryPort: _syncDiscoveryPort,
  // Neutral on the network (P1-6); older hubs still answer to GOODBOY.
  discoveryTag: 'LSYNC-A',
  legacyDiscoveryTags: const ['GOODBOY'],
  appId: 'lan-sync',
  canHost: _desktopWindow,
  readState: () => _syncedPart(_readData()),
);

// ---------------------------------------------------------------------------
// Sagitt.Dom: what a paired Dom sees of this puppy at /status. Built from
// the local data only when asked; the Dom never gets the full state.

Map<String, Object?> _domStatus() {
  final data = _readData();
  final now = DateTime.now();
  final today = _serviceDayStart(now, data.serviceDayStartHour);
  final counted =
      data.counterServiceDay == _serviceDayKey(now, data.serviceDayStartHour);
  final assigned = data.tasks
      .where((task) => task.id == data.assignedTaskId)
      .firstOrNull;
  final started = data.taskStartedAt;
  final session = data.activeSession;
  final lock = session?.lock;
  if (lock == null) _domInbox?.sessionEnded();
  final breakStartedAt = lock?.hygieneStartedAt;
  final onBreak =
      breakStartedAt != null &&
      now.difference(breakStartedAt).inMinutes < KeyholderLock.hygieneMinutes;
  final toys = _toys;
  final activity = [
    if (session != null)
      onBreak
          ? 'on a hygiene break'
          : lock != null
          ? 'Caged by the keyholder'
          : 'Chastity session',
    if (assigned != null && started != null) 'on a task',
    if (data.globalPause) 'paused',
    if (toys.connected && data.devicesEnabled) 'toy connected',
  ];
  return dom.SubStatus(
    name: data.profileName.isEmpty ? 'puppy' : data.profileName,
    app: dom.SubApp.puppy,
    device: _sync.deviceName,
    level: data.level,
    xp: data.xp,
    xpForNext: data.level * 500, // the XP total that reaches the next level
    coins: data.coins,
    streak: _currentStreakDays(data, now),
    doneToday: _completedOnServiceDay(data, today),
    dailyGoal: data.dailyGoal,
    activity: activity.isEmpty ? 'idle' : activity.join(' · '),
    counters: {
      'leaked': counted ? data.leakedCount : 0,
      'cock mind': counted ? data.cockMindCount : 0,
    },
    task: assigned == null || started == null
        ? null
        : dom.ActiveTask(
            dom.SubTask(
              id: assigned.id,
              title: assigned.title,
              description: assigned.description,
              category: assigned.category,
              intensity: assigned.intensity,
              minutes: assigned.durationMinutes,
              xp: assigned.xp,
            ),
            started,
            penalty: [
              if (assigned.penaltyXp > 0) '-${assigned.penaltyXp} XP',
              if (lock != null && lock.penaltyMinutes > 0)
                '+${lock.penaltyMinutes} min locked',
            ].join(' · '),
          ),
    session: session == null
        ? null
        : dom.LockSession(
            startedAt: session.startedAt,
            plannedEnd: lock?.plannedEnd,
            hiddenFromSub: lock?.hideTimer ?? false,
            events: [
              for (final event in lock?.events ?? const <LockEvent>[])
                dom.LockEvent(
                  event.at,
                  event.minutes,
                  event.reason,
                  byDom: _byDom.hasMatch(event.reason),
                ),
            ],
            onBreak: onBreak,
            releaseRequested: _domInbox?.releaseRequested ?? false,
          ),
    toy: data.devicesEnabled
        ? dom.ToyState(
            connected: toys.connected,
            name: toys.toys.isEmpty
                ? toys.label
                : toys.toys.map((toy) => toy.name).join(', '),
            backend: toys.label,
            limit: (data.deviceMaxPower / 100).clamp(0.0, 1.0),
            level: toys.connected ? _domToyLevel : 0,
          )
        : null,
    queue: _domInbox?.queuedTasks(_DomActions().catalog()) ?? const [],
    suggestions: _domInbox?.suggestions ?? const [],
    rules: _domInbox?.rules ?? const [],
    begging: _domInbox?.begging ?? const {},
    scheduled: _domInbox?.scheduled ?? const [],
    checkInHours: _domInbox?.checkInHours ?? 0,
    lastCheckIn: _domInbox?.lastCheckIn,
    week: _domWeek(data, now),
    profile: data.playProfile,
    recent: [
      for (final record in data.history.reversed.take(12))
        dom.HistoryEntry(
          record.recordedAt,
          switch (record.outcome) {
            TaskOutcome.completed => dom.HistoryKind.done,
            TaskOutcome.skipped => dom.HistoryKind.skipped,
            TaskOutcome.expired => dom.HistoryKind.expired,
          },
          record.title,
          proofId: record.proofPath.isEmpty
              ? ''
              : record.recordedAt.toIso8601String(),
        ),
      ...?_domInbox?.log.take(12),
    ]..sort((a, b) => b.at.compareTo(a.at)),
    at: now,
  ).toJson();
}

// ---- Sagitt.Dom orders (stage D2) ------------------------------------------
// The Dom's orders run through this app's own logic and are logged in the
// Dom inbox, which the puppy sees on the dashboard and in Chastity Sessions.

dom.DomInbox? _domInbox;

/// Tells a paired Dom at once that the sub took a way out (safeword,
/// emergency release, panic). Never costs the sub anything.
void _domSafety(String what, {bool callOff = false}) {
  if (_sync.domAccess && _sync.pairedDoms.isNotEmpty) {
    _domInbox?.safetyAlert(what, callOff: callOff);
  }
}

/// Checks the Dom's standing rules every 30 s while the app runs.
Timer? _domRules;
Future<bool> Function(LocalAppData)? _domSave;
ValueChanged<String>? _domNotify;

/// The next task the Dom queued, when the app would draw one at random.
TaskItem? _domQueuedTask(LocalAppData data) {
  final inbox = _domInbox;
  if (inbox == null || inbox.queue.isEmpty) return null;
  final id = inbox.takeQueued(
    (id) => data.tasks.any((task) => task.id == id && task.enabled),
  );
  return data.tasks.where((task) => task.id == id).firstOrNull;
}

/// Lock events the Dom caused, by how [DomInbox] and [_DomActions] word them.
final _byDom = RegExp(r'\byour Dom\b|^Rule: ', caseSensitive: false);

class _DomActions implements dom.DomSubActions {
  void _store(LocalAppData data) {
    final save = _domSave;
    if (save != null) unawaited(save(data));
  }

  @override
  dom.DomCatalog catalog() {
    final data = _readData();
    return dom.DomCatalog(
      tasks: [
        for (final task in data.tasks)
          if (task.enabled)
            dom.SubTask(
              id: task.id,
              title: task.title,
              description: task.description,
              category: task.category,
              intensity: task.intensity,
              minutes: task.durationMinutes,
              xp: task.xp,
            ),
      ],
      discipline: [
        for (final item in data.rewardItems)
          if (item.enabled)
            dom.Discipline(
              id: item.id,
              title: item.title,
              description: item.description,
              punishment: item.kind == _punishmentKind,
              minutes: item.minutes,
              intensity: item.intensity,
            ),
      ],
      sessionModes: _sessionModes,
      media: [
        for (final item in libraryVideosForDom(_librarySettings(data)))
          dom.DomMedia(path: item.path, title: item.name),
      ],
      card: _puppyProfileCard(data),
    );
  }

  @override
  bool get locked => _readData().activeSession?.lock != null;

  @override
  String? setDailyGoal(int goal) {
    _store(_readData().copyWith(dailyGoal: goal));
    return null;
  }

  @override
  String? setProfile(String profile) {
    _store(_withPlayProfile(_readData(), profile));
    return null;
  }

  @override
  String? startSession({
    required int minutes,
    required String mode,
    required bool hidden,
    required int penaltyMinutes,
  }) {
    final data = _readData();
    if (data.activeSession != null) return 'A session is running already.';
    final now = DateTime.now();
    _store(
      data.copyWith(
        sessions: [
          ...data.sessions,
          ManualSession(
            startedAt: now,
            mode: _sessionModes.contains(mode) ? mode : _sessionModes.first,
            lock: KeyholderLock(
              plannedEnd: now.add(Duration(minutes: minutes)),
              hideTimer: hidden,
              penaltyMinutes: penaltyMinutes,
              events: [LockEvent(now, 0, 'Locked up by your Dom')],
            ),
          ),
        ],
      ),
    );
    return null;
  }

  @override
  String? addLockTime(int minutes, String reason) {
    final data = _readData();
    final lock = data.activeSession?.lock;
    if (lock == null) return 'No keyholder session is running.';
    _store(_withLock(data, lock.adjust(minutes, reason, DateTime.now())));
    return null;
  }

  @override
  String? setTimerHidden(bool hidden) {
    final data = _readData();
    final lock = data.activeSession?.lock;
    if (lock == null) return 'No keyholder session is running.';
    if (lock.hideTimer == hidden) return null;
    final now = DateTime.now();
    final changed = KeyholderLock.fromJson({
      ...lock.toJson(),
      'hide_timer': hidden,
      'events': [
        for (final e in lock.events) e.toJson(),
        LockEvent(
          now,
          0,
          hidden ? 'Your Dom hid the timer' : 'Your Dom showed the timer',
        ).toJson(),
      ],
    });
    _store(_withLock(data, changed));
    return null;
  }

  @override
  String? releaseByDom() {
    final data = _readData();
    final active = data.activeSession;
    final lock = active?.lock;
    if (active == null || lock == null) {
      return 'No keyholder session is running.';
    }
    final end = DateTime.now();
    final xp = _sessionXp(active, end, 0);
    final closed = lock.copyWith(
      events: [...lock.events, LockEvent(end, 0, 'Released early by your Dom')],
    );
    _store(
      data.copyWith(
        xp: data.xp + xp,
        sessions: [
          for (final item in data.sessions)
            identical(item, active)
                ? item.withLock(closed).finish(end, 0, xp)
                : item,
        ],
      ),
    );
    return null;
  }

  @override
  String? assignTask(String taskId) {
    final data = _readData();
    final task = data.tasks.where((t) => t.id == taskId).firstOrNull;
    if (task == null) return 'That task is not in the list anymore.';
    _store(
      data.copyWith(
        assignedTaskId: task.id,
        taskStartedAt: DateTime.now(),
        clearNextTaskAt: true,
      ),
    );
    if (_desktopWindow && data.taskReminders) {
      unawaited(_deliverReminder(_newTaskReminder(task, data.neutralMode)));
    }
    return null;
  }

  @override
  String? imposeDiscipline(String itemId, String source) {
    final data = _readData();
    final item = data.rewardItems.where((i) => i.id == itemId).firstOrNull;
    if (item == null) return 'Not on the list anymore.';
    final draw = RewardDraw(
      at: DateTime.now(),
      itemId: item.id,
      kind: item.kind,
      title: item.title,
      description: item.description,
      minutes: item.minutes,
      source: source,
    );
    final draws = [...data.rewardDraws, draw];
    _store(
      data.copyWith(
        rewardDraws: draws.length > 300
            ? draws.sublist(draws.length - 300)
            : draws,
      ),
    );
    final context = _navigatorKey.currentContext;
    if (context != null && context.mounted) {
      unawaited(
        showDialog<bool>(
          context: context,
          builder: (dialogContext) => Theme(
            data: _buildTheme(_accent),
            child: _DrawDialog(draw: draw),
          ),
        ).then((done) {
          if (done == true) {
            _markDrawDone(draw, (next) => _store(next));
          }
        }),
      );
    }
    return null;
  }

  @override
  String? addSuggested(dom.Suggestion suggestion) {
    final data = _readData();
    final id = _newId();
    if (suggestion.kind == dom.SuggestionKind.task) {
      _store(
        data.copyWith(
          tasks: [
            ...data.tasks,
            TaskItem(
              id: id,
              title: suggestion.title,
              description: suggestion.description,
              category: 'From your Dom',
              intensity: suggestion.intensity.clamp(1, 5),
              minimumLevel: 1,
              xp: 10 + suggestion.intensity.clamp(1, 5) * 8,
              weight: 1,
              cooldownHours: 0,
              dailyLimit: 0,
              enabled: true,
              durationMinutes: suggestion.minutes > 0 ? suggestion.minutes : 30,
            ),
          ],
        ),
      );
    } else {
      _store(
        data.copyWith(
          rewardItems: [
            ...data.rewardItems,
            RewardItem(
              id: id,
              kind: suggestion.kind == dom.SuggestionKind.punishment
                  ? _punishmentKind
                  : _rewardKind,
              title: suggestion.title,
              description: suggestion.description,
              intensity: suggestion.intensity.clamp(1, 5),
              minutes: suggestion.minutes,
            ),
          ],
        ),
      );
    }
    return id;
  }

  @override
  double get toyLimit => (_readData().deviceMaxPower / 100).clamp(0.0, 1.0);

  @override
  String? toyLevel(double level) {
    final data = _readData();
    if (!data.devicesEnabled) return 'Toys are off in the app.';
    if (_safeStopActive) return 'Stopped: safety comes first.';
    if (!_toys.connected) return 'No toy connected.';
    _toys.vibrate(level.clamp(0.0, toyLimit));
    _domToyLevel = level;
    return null;
  }

  @override
  void toyStop() {
    _domToyLevel = 0;
    if (_toys.connected) _toys.stopAll();
  }

  @override
  void tellSub(String message) {
    final data = _readData();
    final hidden = data.neutralMode || _locked.value;
    final text = hidden ? 'Something changed.' : message;
    final inFront =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    if (_desktopWindow) {
      // Popup or toast, the way the user set reminders to arrive.
      unawaited(
        _deliverReminder(
          _Reminder(
            _ReminderKind.newTask,
            hidden ? 'sagitt.puppy' : 'Your Dom',
            text,
          ),
        ),
      );
    } else if (!inFront && _scheduledReminders) {
      unawaited(
        _reminderScheduler
            .showNow(title: hidden ? 'sagitt.puppy' : 'Your Dom', body: text)
            .catchError((Object _) {}),
      );
    }
    _domNotify?.call(text);
  }
}

/// The last 7 days in numbers, for the Dom.
dom.SubWeek _domWeek(LocalAppData data, DateTime now) {
  final since = now.subtract(const Duration(days: 7));
  int count(TaskOutcome outcome) => data.history
      .where((r) => r.outcome == outcome && r.recordedAt.isAfter(since))
      .length;
  var locked = 0;
  for (final session in data.sessions) {
    final start = session.startedAt.isAfter(since) ? session.startedAt : since;
    final end = session.endedAt ?? now;
    if (end.isAfter(start)) locked += end.difference(start).inMinutes;
  }
  return dom.SubWeek(
    done: count(TaskOutcome.completed),
    skipped: count(TaskOutcome.skipped),
    expired: count(TaskOutcome.expired),
    lockedMinutes: locked,
    trainings: data.trainingRuns.where((r) => r.at.isAfter(since)).length,
  );
}

/// The proof picture of the task recorded at [proofId], for the Dom.
/// Null when it was taken on another device or deleted.
Future<List<int>?> _domProof(String proofId) async {
  final record = _readData().history
      .where(
        (r) =>
            r.proofPath.isNotEmpty && r.recordedAt.toIso8601String() == proofId,
      )
      .firstOrNull;
  if (record == null) return null;
  final file = File(record.proofPath);
  if (!await file.exists()) return null;
  return file.readAsBytes();
}

/// Takes the picture the Dom demanded (camera on a phone, a file on a
/// computer) and keeps it with the proofs. Returns its path.
/// Films a short video for the Dom (at most 60 s and 80 MB, so it can
/// travel over the link).
Future<String?> _domTakeVideo() async {
  try {
    final picked = await ImagePicker().pickVideo(
      source: _scheduledReminders ? ImageSource.camera : ImageSource.gallery,
      maxDuration: const Duration(seconds: 60),
    );
    if (picked == null) return null;
    if (await File(picked.path).length() > 80 * 1024 * 1024) {
      _domNotify?.call('Too big for your Dom. Film a shorter one.');
      return null;
    }
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}proofs');
    await dir.create(recursive: true);
    final ext = picked.path.contains('.')
        ? picked.path.substring(picked.path.lastIndexOf('.'))
        : '.mp4';
    final path =
        '${dir.path}${Platform.pathSeparator}dom_${DateTime.now().millisecondsSinceEpoch}$ext';
    await File(picked.path).copy(path);
    return path;
  } catch (error) {
    _domNotify?.call('Could not film it: $error');
    return null;
  }
}

Future<String?> _domTakePhoto() async {
  try {
    final picked = await ImagePicker().pickImage(
      source: _scheduledReminders ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 82,
    );
    if (picked == null) return null;
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}proofs');
    await dir.create(recursive: true);
    final ext = picked.path.contains('.')
        ? picked.path.substring(picked.path.lastIndexOf('.'))
        : '.jpg';
    final path =
        '${dir.path}${Platform.pathSeparator}dom_${DateTime.now().millisecondsSinceEpoch}$ext';
    await File(picked.path).copy(path);
    return path;
  } catch (error) {
    _domNotify?.call('Could not take the photo: $error');
    return null;
  }
}

/// The level the Dom last set, reported back in the status.
double _domToyLevel = 0;

/// The Dom inbox on the dashboard and in Chastity Sessions, while a Dom is paired.
class _DomInboxSlot extends StatelessWidget {
  const _DomInboxSlot({required this.data, required this.onNotify});

  final LocalAppData data;
  final ValueChanged<String> onNotify;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _sync,
    builder: (context, _) {
      final inbox = _domInbox;
      final doms = _sync.pairedDoms.toList();
      if (inbox != null &&
          inbox.releaseRequested &&
          data.activeSession?.lock == null) {
        // The session ended some other way: no begging carries over.
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => inbox.sessionEnded(),
        );
      }
      if (inbox == null || doms.isEmpty || data.neutralMode) {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: dom.DomInboxCard(
          inbox: inbox,
          domName: doms.first.name,
          locked: data.activeSession?.lock != null,
          onNotify: onNotify,
          takePhoto: _domTakePhoto,
          takeVideo: _domTakeVideo,
          startTrance: (order) => _startTrance(
            context,
            (next) => _domSave?.call(next),
            onNotify,
            order: order,
            domName: doms.first.name,
          ),
          openMedia: (path) => openLibraryAt(
            context,
            path,
            settings: _librarySettings(_readData()),
            onSave: (library) =>
                _domSave?.call(_withLibrarySettings(_readData(), library)),
          ),
          queuedTitles: [
            for (final task in inbox.queuedTasks(_DomActions().catalog()))
              task.title,
          ],
          pet: 'puppy',
        ),
      );
    },
  );
}

/// Whether this device already has data of its own (the first sync then
/// asks how to combine both sides).
bool _hasLocalData() {
  final data = _readData();
  return data.tasks.isNotEmpty || data.history.isNotEmpty || data.xp > 0;
}

// The sync settings card is SyncSettingsPanel in sagittarix_core.

// ---------------------------------------------------------------------------
// Toy backends. Intiface Central (Buttplug, many brands) and Lovense Remote
// (Game Mode local API) share one interface, so the trainer, toy control
// page and rewards work the same with either.

/// True from a panic or lock until the user is back in the unlocked app.
/// While set, nothing can drive a toy, whatever timers are still running.
bool get _safeStopActive => ToySafety.active;
set _safeStopActive(bool value) => ToySafety.active = value;

/// Bumped on every safe stop, so running screens can stop their own work.
ValueNotifier<int> get _safeStopSignal => ToySafety.signal;

void _safeStop() {
  _safeStopActive = true;
  _intiface.stopAll();
  _lovense.stopAll();
  _safeStopSignal.value++;
  if (_ttsReady) unawaited(_tts.stop().catchError((Object _) => null));
}

void _releaseSafeStop() => _safeStopActive = false;

@visibleForTesting
Future<void> debugConnectLovense(String url) => _lovense.connect(url);

@visibleForTesting
void debugLovenseVibrate(double value) => _lovense.vibrate(value);

@visibleForTesting
void debugSafeStop() => _safeStop();

@visibleForTesting
void debugReleaseSafeStop() => _releaseSafeStop();

/// The toy backend chosen in settings.
/// What the toy backends in sagittarix_core need from this app.
final _toyHost = ToyHost(
  clientName: 'sagitt.puppy',
  settings: () {
    final data = _readData();
    return ToySettings(
      devicesEnabled: data.devicesEnabled,
      deviceBackend: data.deviceBackend,
      deviceMaxPower: data.deviceMaxPower,
      lovenseAddress: data.lovenseAddress,
      lovenseAutoConnect: data.lovenseAutoConnect,
      toyPrefs: data.lovenseToyPrefs,
    );
  },
  stopped: () => _safeStopActive,
  quiet: () => _locked.value,
  notify: (message) => _messengerKey.currentState?.showSnackBar(
    SnackBar(content: Text(message)),
  ),
);

ToyHub get _toys =>
    _readData().deviceBackend == 'lovense' ? _lovense : _intiface;

/// Three short pulses as a reward (task completed).
Future<void> _rewardBuzz() async {
  final cap = _deviceCap();
  if (cap <= 0 || !_readData().deviceRewardBuzz) return;
  for (var i = 0; i < 3; i++) {
    _toys.vibrate(cap);
    await Future<void>.delayed(const Duration(milliseconds: 450));
    _toys.vibrate(0);
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }
}

// ---- Toy control page ------------------------------------------------------

enum _ToyPattern {
  steady('Steady', Icons.horizontal_rule_rounded),
  pulse('Pulse', Icons.graphic_eq_rounded),
  wave('Wave', Icons.waves_rounded),
  heartbeat('Heartbeat', Icons.favorite_rounded),
  escalate('Escalate', Icons.trending_up_rounded),
  tease('Tease', Icons.shuffle_rounded);

  const _ToyPattern(this.title, this.icon);

  final String title;
  final IconData icon;

  /// Level 0–1 at [t] seconds; [speed] 0.5–2.
  double at(double t, double speed, Random random) {
    final s = t * speed;
    switch (this) {
      case _ToyPattern.steady:
        return 1;
      case _ToyPattern.pulse:
        return (s % 1.2) < .6 ? 1 : 0;
      case _ToyPattern.wave:
        return .5 - .5 * math.cos(s * 2 * math.pi / 4);
      case _ToyPattern.heartbeat:
        final p = s % 1.6;
        return p < .18 || (p > .32 && p < .5) ? 1 : .1;
      case _ToyPattern.escalate:
        return .15 + .85 * ((s % 60) / 60);
      case _ToyPattern.tease:
        return random.nextDouble() < .5 ? .2 + random.nextDouble() * .8 : 0;
    }
  }
}

class _ToyControlPage extends StatefulWidget {
  const _ToyControlPage({this.pattern = '', this.minutes = 0});

  /// Preset from a task: pattern name and run time; starts on open.
  final String pattern;
  final int minutes;

  @override
  State<_ToyControlPage> createState() => _ToyControlPageState();
}

class _ToyControlPageState extends State<_ToyControlPage> {
  final _random = Random();
  _ToyPattern _pattern = _ToyPattern.steady;
  String? _customId;

  CustomToyPattern? get _custom => _readData().customToyPatterns
      .where((item) => item.id == _customId)
      .firstOrNull;
  double _intensity = .4;
  double _speed = 1;
  int _minutes = 0; // 0 = until stopped
  bool _running = false;
  double _level = 0;
  double _t = 0;
  double _teaseHold = 0;
  double _teaseValue = 0;
  DateTime? _endsAt;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _safeStopSignal.addListener(_stop);
    final preset = _ToyPattern.values
        .where((item) => item.name == widget.pattern)
        .firstOrNull;
    if (preset != null) {
      _pattern = preset;
      _minutes = const [0, 1, 5, 10, 20].contains(widget.minutes)
          ? widget.minutes
          : 0;
      if (_toys.connected) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _start());
      }
    }
  }

  @override
  void dispose() {
    _safeStopSignal.removeListener(_stop);
    _tick?.cancel();
    _toys.stopAll();
    super.dispose();
  }

  void _start() {
    _tick?.cancel();
    _t = 0;
    _endsAt = _minutes == 0
        ? null
        : DateTime.now().add(Duration(minutes: _minutes));
    setState(() => _running = true);
    _tick = Timer.periodic(const Duration(milliseconds: 100), (_) {
      _t += .1;
      if (_endsAt != null && DateTime.now().isAfter(_endsAt!)) {
        _stop();
        return;
      }
      double shape;
      final custom = _custom;
      if (custom != null) {
        shape = custom.at(_t, _speed);
      } else if (_pattern == _ToyPattern.tease) {
        // Hold each random level for 1–4 s.
        _teaseHold -= .1 * _speed;
        if (_teaseHold <= 0) {
          _teaseHold = 1 + _random.nextDouble() * 3;
          _teaseValue = _pattern.at(_t, _speed, _random);
        }
        shape = _teaseValue;
      } else {
        shape = _pattern.at(_t, _speed, _random);
      }
      final level = (shape * _intensity * _deviceCap() * 20).round() / 20;
      _toys.vibrate(level);
      if (mounted) setState(() => _level = level);
    });
  }

  void _stop() {
    _tick?.cancel();
    _tick = null;
    _toys.stopAll();
    if (mounted) {
      setState(() {
        _running = false;
        _level = 0;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cap = _readData().deviceMaxPower;
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(
          children: [
            _WindowDragArea(
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  const Expanded(
                    child: Text(
                      'Toy control',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (_desktopWindow) const _WindowControls(),
                ],
              ),
            ),
            Expanded(
              child: AnimatedBuilder(
                animation: _toys,
                builder: (context, _) => ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 640),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _ToyLevelMeter(level: _level, running: _running),
                            const SizedBox(height: 10),
                            Text(
                              _toys.connected
                                  ? '${_toys.label} · ${_toys.toys.length} toy(s)'
                                        '${_toys.toys.isEmpty ? '' : ': ${_toys.toys.map((t) => t.name).join(', ')}'}'
                                  : '${_toys.label} is not connected. Connect '
                                        'it in Slut Settings → Devices.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: _toys.connected
                                    ? _muted
                                    : const Color(0xFFFF8FA0),
                              ),
                            ),
                            const SizedBox(height: 18),
                            const Text(
                              'Pattern',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final pattern in _ToyPattern.values)
                                  ChoiceChip(
                                    avatar: Icon(pattern.icon, size: 18),
                                    label: Text(pattern.title),
                                    selected:
                                        _custom == null && _pattern == pattern,
                                    onSelected: (_) => setState(() {
                                      _pattern = pattern;
                                      _customId = null;
                                    }),
                                  ),
                                for (final item
                                    in _readData().customToyPatterns)
                                  ChoiceChip(
                                    avatar: const Icon(
                                      Icons.draw_rounded,
                                      size: 18,
                                    ),
                                    label: Text(item.name),
                                    selected: _customId == item.id,
                                    onSelected: (_) =>
                                        setState(() => _customId = item.id),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Intensity: ${(_intensity * 100).round()}% '
                              '(of your $cap% limit)',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Slider(
                              value: _intensity,
                              divisions: 20,
                              onChanged: (value) =>
                                  setState(() => _intensity = value),
                            ),
                            Text(
                              'Speed: ${_speed.toStringAsFixed(1)}×',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Slider(
                              value: _speed,
                              min: .5,
                              max: 2,
                              divisions: 6,
                              onChanged:
                                  _custom == null &&
                                      _pattern == _ToyPattern.steady
                                  ? null
                                  : (value) => setState(() => _speed = value),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Run for',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 8),
                            _PillTabs<int>(
                              value: _minutes,
                              options: const {
                                0: 'Until I stop',
                                1: '1 min',
                                5: '5 min',
                                10: '10 min',
                                20: '20 min',
                              },
                              onChanged: (value) =>
                                  setState(() => _minutes = value),
                            ),
                            if (_running && _endsAt != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  'Stops in ${_endsAt!.difference(DateTime.now()).inMinutes}:'
                                  '${(_endsAt!.difference(DateTime.now()).inSeconds % 60).toString().padLeft(2, '0')}',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: _muted),
                                ),
                              ),
                            const SizedBox(height: 22),
                            Row(
                              children: [
                                Expanded(
                                  child: FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 18,
                                      ),
                                    ),
                                    onPressed: _toys.connected ? _start : null,
                                    icon: Icon(
                                      _running
                                          ? Icons.refresh_rounded
                                          : Icons.play_arrow_rounded,
                                    ),
                                    label: Text(_running ? 'Apply' : 'Start'),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: const Color(0xFFFF6B81),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 18,
                                      ),
                                    ),
                                    onPressed: _stop,
                                    icon: const Icon(Icons.stop_rounded),
                                    label: const Text('STOP'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Leaving this page always stops your toys.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: _muted, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ToyLevelMeter extends StatelessWidget {
  const _ToyLevelMeter({required this.level, required this.running});

  final double level;
  final bool running;

  @override
  Widget build(BuildContext context) => Container(
    height: 150,
    decoration: _glassBox(),
    alignment: Alignment.center,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: _ms(120),
          width: 60 + 70 * level,
          height: 60 + 70 * level,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _accent.withValues(alpha: .15 + .5 * level),
            boxShadow: level > 0
                ? _glow(.3 + .5 * level, 10 + 40 * level)
                : null,
          ),
          alignment: Alignment.center,
          child: Text(
            running ? '${(level * 100).round()}%' : 'off',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// H1: data safety and privacy — Windows data migration, daily automatic
// backups, PIN / biometric lock, panic key and the first-run wizard.

/// The exe's CompanyName/ProductName decide the Windows data folder:
/// com.example\Good Boy → GoodBoy\Good Boy → Sagittarix\sagitt.puppy.
/// Copy (never move) the newest older folder the first time; old files stay,
/// so absolute paths saved in the data (photos, sounds) keep working.
Future<void> _migrateWindowsData() async {
  if (!_desktopWindow) return;
  try {
    // Same folder the plugins use (Roaming\<CompanyName>\<ProductName>);
    // path_provider may already have created it empty.
    final target = await getApplicationSupportDirectory();
    if (await target.exists() && !await target.list().isEmpty) return;
    final roaming = target.parent.parent.path;
    final sep = Platform.pathSeparator;
    for (final old in [
      '$roaming${sep}GoodBoy${sep}Good Boy',
      '$roaming${sep}com.example${sep}Good Boy',
    ]) {
      final source = Directory(old);
      if (!await source.exists()) continue;
      await _copyFolder(
        source,
        target,
        skip: const {'video_thumbs', 'library_thumbs'},
      );
      return;
    }
  } catch (_) {
    // A failed copy only means starting fresh; the old folder stays intact.
  }
}

Future<void> _copyFolder(
  Directory source,
  Directory target, {
  Set<String> skip = const {},
}) async {
  await target.create(recursive: true);
  final sep = Platform.pathSeparator;
  await for (final entity in source.list(followLinks: false)) {
    final name = entity.uri.pathSegments.where((p) => p.isNotEmpty).last;
    if (skip.contains(name)) continue;
    if (entity is Directory) {
      await _copyFolder(entity, Directory('${target.path}$sep$name'));
    } else if (entity is File) {
      await entity.copy('${target.path}$sep$name');
    }
  }
}

// ---- Automatic backups ------------------------------------------------------

const _autoBackupKeep = 7;
const _beforeRestoreKeep = 3;
const _beforeRestorePrefix = 'good_boy_before_restore_';
String? _lastAutoBackupDay;

String _dayStamp(DateTime t) =>
    '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

Future<Directory?> _backupDirectory() async {
  if (kIsWeb) return null;
  try {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}backups');
    await dir.create(recursive: true);
    return dir;
  } catch (_) {
    return null;
  }
}

/// Writes today's backup once a day and keeps the newest seven.
Future<void> _autoBackup(LocalAppData data) async {
  // Nothing worth keeping before the first setup.
  if (!data.autoBackups || (!data.onboarded && data.tasks.isEmpty)) return;
  final today = _dayStamp(DateTime.now());
  if (_lastAutoBackupDay == today) return;
  final dir = await _backupDirectory();
  if (dir == null) return;
  try {
    final file = File(
      '${dir.path}${Platform.pathSeparator}good_boy_auto_$today.json',
    );
    if (!await file.exists()) {
      await file.writeAsString(
        jsonEncode({
          'format': _backupFormat,
          'version': 1,
          'exported_at': DateTime.now().toIso8601String(),
          'data': data.toJson(),
        }),
      );
    }
    _lastAutoBackupDay = today;
    final backups = await _listBackups();
    bool manual(File file) => file.path.contains(_beforeRestorePrefix);
    for (final old in [
      ...backups.where((file) => !manual(file)).skip(_autoBackupKeep),
      ...backups.where(manual).skip(_beforeRestoreKeep),
    ]) {
      await old.delete();
    }
  } catch (_) {
    // Backups are best-effort; the next save tries again.
  }
}

/// The day of an automatic backup, or the time of one made by a restore.
String _backupLabel(File file) {
  final name = file.path
      .split(Platform.pathSeparator)
      .last
      .replaceAll('.json', '');
  if (!name.startsWith(_beforeRestorePrefix)) {
    return name.replaceAll('good_boy_auto_', '');
  }
  final at = int.tryParse(name.substring(_beforeRestorePrefix.length)) ?? 0;
  return 'Before restore · '
      '${_formatDate(DateTime.fromMillisecondsSinceEpoch(at))}';
}

/// Automatic backups and the states kept by a restore, newest first.
Future<List<File>> _listBackups() async {
  final dir = await _backupDirectory();
  if (dir == null) return const [];
  String when(File file) => _backupLabel(file).split(' · ').last;
  final files = [
    for (final entity in dir.listSync())
      if (entity is File &&
          (entity.path.contains('good_boy_auto_') ||
              entity.path.contains(_beforeRestorePrefix)) &&
          entity.path.endsWith('.json'))
        entity,
  ]..sort((a, b) => when(b).compareTo(when(a)));
  return files;
}

Future<void> _restoreBackupFile(
  BuildContext context,
  File file,
  ValueChanged<LocalAppData> onSave,
  ValueChanged<String> onNotify,
) async {
  final LocalAppData restored;
  try {
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map || decoded['format'] != _backupFormat) {
      throw const FormatException('This is not a sagitt.puppy backup file.');
    }
    restored = _dedupeTaskIds(
      LocalAppData.fromJson(Map<String, dynamic>.from(decoded['data'] as Map)),
    );
  } catch (error) {
    onNotify('Restore failed: $error');
    return;
  }
  if (!context.mounted) return;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Restore this backup?'),
      content: Text(
        'The backup has ${restored.tasks.length} tasks, '
        '${restored.history.length} history records, '
        '${restored.phrases.length} phrases and ${restored.xp} XP.\n\n'
        'Everything currently in the app will be replaced. Today\'s state is '
        'kept as a backup too, so you can go back.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Restore'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  // Keep the current state as an extra backup before replacing it.
  final dir = await _backupDirectory();
  var kept = false;
  if (dir != null) {
    try {
      await File(
        '${dir.path}${Platform.pathSeparator}$_beforeRestorePrefix'
        '${DateTime.now().millisecondsSinceEpoch}.json',
      ).writeAsString(
        jsonEncode({
          'format': _backupFormat,
          'version': 1,
          'exported_at': DateTime.now().toIso8601String(),
          'data': _readData().toJson(),
        }),
      );
      kept = true;
    } catch (_) {}
  }
  if (!kept) {
    onNotify('Not restored: the current state could not be kept.');
    return;
  }
  _sync.forgetBases();
  onSave(restored.copyWith(onboarded: true));
  onNotify('Backup restored.');
}

class _AutoBackupList extends StatefulWidget {
  const _AutoBackupList({
    required this.data,
    required this.onSave,
    required this.onNotify,
  });

  final LocalAppData data;
  final ValueChanged<LocalAppData> onSave;
  final ValueChanged<String> onNotify;

  @override
  State<_AutoBackupList> createState() => _AutoBackupListState();
}

class _AutoBackupListState extends State<_AutoBackupList> {
  List<File> _files = const [];

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    await _autoBackup(_readData());
    final files = await _listBackups();
    if (mounted) setState(() => _files = files);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Daily automatic backup'),
          subtitle: const Text(
            'Saved on this device once a day; the last 7 days are kept.',
          ),
          value: widget.data.autoBackups,
          onChanged: (value) {
            widget.onSave(_readData().copyWith(autoBackups: value));
            if (value) {
              Future<void>.delayed(const Duration(seconds: 1), _refresh);
            }
          },
        ),
      ),
      for (final file in _files)
        Row(
          children: [
            Icon(Icons.history_rounded, color: _pink, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _backupLabel(file),
                style: const TextStyle(fontFamily: _mono),
              ),
            ),
            TextButton(
              onPressed: () async {
                await _restoreBackupFile(
                  context,
                  file,
                  widget.onSave,
                  widget.onNotify,
                );
                await _refresh();
              },
              child: const Text('Restore'),
            ),
          ],
        ),
      if (_desktopWindow && _files.isNotEmpty)
        TextButton.icon(
          onPressed: () async {
            final dir = await _backupDirectory();
            if (dir != null) await Process.run('explorer', [dir.path]);
          },
          icon: const Icon(Icons.folder_open_rounded, size: 18),
          label: const Text('Open backup folder'),
        ),
    ],
  );
}

// ---- Lock -----------------------------------------------------------------

/// True while the lock screen covers the app.
final _locked = ValueNotifier<bool>(false);
DateTime? _backgroundSince;

Future<String> _hashPin(String pin, String salt) async {
  final hash = await Sha256().hash(utf8.encode('$salt:$pin'));
  return base64Encode(hash.bytes);
}

bool get _hasPin => _readData().lockPinHash.isNotEmpty;

void _lockNow() {
  if (_hasPin) _locked.value = true;
}

void _noteBackground() => _backgroundSince ??= DateTime.now();

/// Locks when the app comes back after being away long enough.
void _noteForeground() {
  final since = _backgroundSince;
  _backgroundSince = null;
  if (since != null &&
      _hasPin &&
      DateTime.now().difference(since).inMinutes >=
          _readData().lockAfterMinutes) {
    _locked.value = true;
  }
  if (!_locked.value) _releaseSafeStop();
}

void _onLockChanged() => _locked.value ? _safeStop() : _releaseSafeStop();

Future<bool> _biometricAvailable() async {
  if (kIsWeb) return false;
  try {
    return await LocalAuthentication().isDeviceSupported();
  } catch (_) {
    return false;
  }
}

Future<bool> _biometricUnlock() async {
  try {
    return await LocalAuthentication().authenticate(
      localizedReason: 'Unlock sagitt.puppy',
    );
  } catch (_) {
    return false;
  }
}

class _LockLayer extends StatelessWidget {
  const _LockLayer({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: _locked,
    builder: (context, locked, _) => Stack(
      children: [
        TickerMode(enabled: !locked, child: child),
        if (locked)
          Positioned.fill(
            child: Theme(
              data: _buildTheme(_accent),
              child: const _LockScreen(),
            ),
          ),
      ],
    ),
  );
}

class _LockScreen extends StatefulWidget {
  const _LockScreen();

  @override
  State<_LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<_LockScreen> {
  String _entry = '';
  String? _message;
  int _failures = 0;
  DateTime? _blockedUntil;
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    if (_readData().lockBiometric) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _tryBiometric());
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<void> _tryBiometric() async {
    if (await _biometricUnlock()) _locked.value = false;
  }

  Future<void> _press(String digit) async {
    final blocked = _blockedUntil;
    if (blocked != null && DateTime.now().isBefore(blocked)) return;
    if (_entry.length >= 8) return;
    setState(() {
      _entry += digit;
      _message = null;
    });
    final data = _readData();
    if (_entry.length < 4) return;
    if (await _hashPin(_entry, data.lockPinSalt) == data.lockPinHash) {
      _locked.value = false;
      return;
    }
    if (_entry.length == 8) _fail();
  }

  void _fail() {
    _failures++;
    setState(() {
      _entry = '';
      if (_failures >= 5) {
        _blockedUntil = DateTime.now().add(const Duration(seconds: 30));
        _failures = 0;
        _message = 'Too many tries. Wait 30 seconds.';
      } else {
        _message = 'Wrong PIN.';
      }
    });
  }

  @override
  Widget build(BuildContext context) => Material(
    color: _bg,
    child: KeyboardListener(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: (event) {
        if (event is! KeyDownEvent) return;
        final label = event.logicalKey.keyLabel;
        if (RegExp(r'^[0-9]$').hasMatch(label)) {
          _press(label);
        } else if (label.startsWith('Numpad ') &&
            RegExp(r'[0-9]$').hasMatch(label)) {
          _press(label.substring(label.length - 1));
        } else if (event.logicalKey == LogicalKeyboardKey.backspace &&
            _entry.isNotEmpty) {
          setState(() => _entry = _entry.substring(0, _entry.length - 1));
        } else if (event.logicalKey == LogicalKeyboardKey.enter &&
            _entry.isNotEmpty) {
          _fail();
        }
      },
      child: Stack(
        children: [
          if (_desktopWindow)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _WindowDragArea(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [_WindowControls()],
                ),
              ),
            ),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset('assets/app/icon.png', width: 72, height: 72),
                  const SizedBox(height: 16),
                  const Text(
                    'Enter your PIN',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < math.max(4, _entry.length); i++)
                        Container(
                          margin: const EdgeInsets.symmetric(horizontal: 6),
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: i < _entry.length ? _accent : null,
                            border: Border.all(color: _accent),
                          ),
                        ),
                    ],
                  ),
                  SizedBox(
                    height: 28,
                    child: _message == null
                        ? null
                        : Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              _message!,
                              style: const TextStyle(color: Color(0xFFFF8FA0)),
                            ),
                          ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: 260,
                    child: GridView.count(
                      crossAxisCount: 3,
                      shrinkWrap: true,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        for (final key in [
                          '1',
                          '2',
                          '3',
                          '4',
                          '5',
                          '6',
                          '7',
                          '8',
                          '9',
                          'bio',
                          '0',
                          'del',
                        ])
                          if (key == 'bio')
                            _readData().lockBiometric
                                ? IconButton.outlined(
                                    onPressed: _tryBiometric,
                                    icon: const Icon(Icons.fingerprint_rounded),
                                  )
                                : const SizedBox.shrink()
                          else if (key == 'del')
                            IconButton.outlined(
                              onPressed: _entry.isEmpty
                                  ? null
                                  : () => setState(
                                      () => _entry = _entry.substring(
                                        0,
                                        _entry.length - 1,
                                      ),
                                    ),
                              icon: const Icon(Icons.backspace_outlined),
                            )
                          else
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                shape: const CircleBorder(),
                              ),
                              onPressed: () => _press(key),
                              child: Text(
                                key,
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Forgot it? The PIN cannot be recovered. Restore a backup '
                    'on a reinstalled app, or sync again from your other device.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _muted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Asks for a new PIN twice. Returns the PIN or null.
Future<String?> _askNewPin(BuildContext context) async {
  final first = TextEditingController();
  final second = TextEditingController();
  String? error;
  final pin = await showDialog<String>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialog) => AlertDialog(
        scrollable: true,
        title: const Text('Set a PIN'),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '4 to 8 digits. It cannot be recovered if you forget it.',
                style: TextStyle(color: _muted),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: first,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 8,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'New PIN'),
              ),
              TextField(
                controller: second,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 8,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: 'Repeat PIN',
                  errorText: error,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (first.text.length < 4) {
                setDialog(() => error = 'Use at least 4 digits.');
              } else if (first.text != second.text) {
                setDialog(() => error = 'The PINs do not match.');
              } else {
                Navigator.pop(dialogContext, first.text);
              }
            },
            child: const Text('Save PIN'),
          ),
        ],
      ),
    ),
  );
  return pin;
}

Future<void> _setPin(
  BuildContext context,
  ValueChanged<LocalAppData> onSave,
) async {
  final pin = await _askNewPin(context);
  if (pin == null) return;
  final salt = base64Encode(randomSyncBytes(16));
  onSave(
    _readData().copyWith(
      lockPinSalt: salt,
      lockPinHash: await _hashPin(pin, salt),
    ),
  );
}

class _PrivacySettings extends StatefulWidget {
  const _PrivacySettings({
    required this.data,
    required this.onSave,
    required this.onNotify,
  });

  final LocalAppData data;
  final ValueChanged<LocalAppData> onSave;
  final ValueChanged<String> onNotify;

  @override
  State<_PrivacySettings> createState() => _PrivacySettingsState();
}

class _PrivacySettingsState extends State<_PrivacySettings> {
  bool _bioAvailable = false;

  @override
  void initState() {
    super.initState();
    _biometricAvailable().then((value) {
      if (mounted) setState(() => _bioAvailable = value);
    });
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final hasPin = data.lockPinHash.isNotEmpty;
    return _Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Privacy & lock', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(
            hasPin
                ? 'sagitt.puppy asks for your PIN when it starts and after being '
                      'away. This is per device and is not synced.'
                : 'Protect sagitt.puppy with a PIN on this device.',
            style: const TextStyle(color: _muted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: () => _setPin(context, widget.onSave),
                icon: const Icon(Icons.pin_rounded),
                label: Text(hasPin ? 'Change PIN' : 'Set a PIN'),
              ),
              if (hasPin) ...[
                OutlinedButton.icon(
                  onPressed: _lockNow,
                  icon: const Icon(Icons.lock_rounded),
                  label: const Text('Lock now'),
                ),
                TextButton(
                  onPressed: () {
                    widget.onSave(
                      _readData().copyWith(
                        lockPinHash: '',
                        lockPinSalt: '',
                        lockBiometric: false,
                      ),
                    );
                    widget.onNotify('PIN removed.');
                  },
                  child: const Text('Remove PIN'),
                ),
              ],
            ],
          ),
          if (hasPin) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: 280,
              child: _SettingsChoice(
                title: 'Lock again after',
                subtitle: 'Time away from the app.',
                value: data.lockAfterMinutes,
                options: const {
                  0: 'Every time',
                  1: '1 minute',
                  5: '5 minutes',
                  15: '15 minutes',
                  60: '1 hour',
                },
                onChanged: (value) => widget.onSave(
                  _readData().copyWith(lockAfterMinutes: value),
                ),
              ),
            ),
            if (_bioAvailable)
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    _desktopWindow
                        ? 'Unlock with Windows Hello'
                        : 'Unlock with fingerprint or face',
                  ),
                  value: data.lockBiometric,
                  onChanged: (value) async {
                    if (value && !await _biometricUnlock()) return;
                    widget.onSave(_readData().copyWith(lockBiometric: value));
                  },
                ),
              ),
          ],
          if (_desktopWindow)
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Panic key: Ctrl + Shift + Space'),
                subtitle: const Text(
                  'Works anywhere in Windows: stops all toys, closes '
                  'reminders, hides sagitt.puppy to the tray and locks it.',
                ),
                value: data.panicKey,
                onChanged: (value) =>
                    widget.onSave(_readData().copyWith(panicKey: value)),
              ),
            ),
        ],
      ),
    );
  }
}

// ---- Panic key --------------------------------------------------------------

final _panicHotKey = HotKey(
  key: PhysicalKeyboardKey.space,
  modifiers: [HotKeyModifier.control, HotKeyModifier.shift],
  scope: HotKeyScope.system,
);
bool _panicRegistered = false;

/// Set by the shell: stop toys, close reminders, hide and lock.
Future<void> Function() _panic = () async {};

Future<void> _updatePanicKey(bool enabled) async {
  if (!_desktopWindow) return;
  try {
    if (enabled && !_panicRegistered) {
      await hotKeyManager.register(
        _panicHotKey,
        keyDownHandler: (_) => _panic(),
      );
      _panicRegistered = true;
    } else if (!enabled && _panicRegistered) {
      await hotKeyManager.unregister(_panicHotKey);
      _panicRegistered = false;
    }
  } catch (_) {
    // Another app may own the shortcut; the tray menu still has Panic.
  }
}

// ---- First-run wizard -------------------------------------------------------

Future<List<TaskItem>> _starterTasks() async {
  final raw = jsonDecode(
    await rootBundle.loadString('assets/packs/tasks.json'),
  );
  return [
    for (final item in raw as List)
      TaskItem.fromJson({
        ...Map<String, dynamic>.from(item as Map),
        'id': _newId(),
      }),
  ];
}

Future<List<UserPhrase>> _starterPhrases() async {
  final raw = jsonDecode(
    await rootBundle.loadString('assets/packs/phrases.json'),
  );
  return [
    for (final item in raw as List)
      UserPhrase.fromJson({
        ...Map<String, dynamic>.from(item as Map),
        'id': _newId(),
      }),
  ];
}

// ---- Starter pack updates ---------------------------------------------------

String _packKey(String title) => title.trim().toLowerCase();

/// Rewrites the texts of tasks, rewards and courses that came from the
/// starter packs with the bundled wording. Items are matched by their
/// current or former starter title; everything else about them (enabled,
/// weights, schedules, progress, history) stays. Returns the new data and
/// how many items changed.
@visibleForTesting
({LocalAppData data, int changed}) applyStarterTexts(
  LocalAppData data, {
  required List<dynamic> tasks,
  required List<dynamic> rewards,
  List<dynamic> courses = const [],
}) {
  var changed = 0;
  Map<String, Map<String, dynamic>> index(
    List<dynamic> pack,
    String Function(Map<String, dynamic> item, String title) key,
  ) => {
    for (final raw in pack)
      for (final title in [
        (raw as Map)['title'] as String,
        ...((raw['former_titles'] as List?) ?? const []).cast<String>(),
      ])
        key(Map<String, dynamic>.from(raw), title): Map<String, dynamic>.from(
          raw,
        ),
  };

  final taskPack = index(tasks, (_, title) => _packKey(title));
  final newTasks = [
    for (final task in data.tasks)
      () {
        final pack = taskPack[_packKey(task.title)];
        if (pack == null ||
            (task.title == pack['title'] &&
                task.description == pack['description'] &&
                task.safety == (pack['safety'] ?? ''))) {
          return task;
        }
        changed++;
        return TaskItem.fromJson({
          ...task.toJson(),
          'title': pack['title'],
          'description': pack['description'],
          'safety': pack['safety'] ?? '',
        });
      }(),
  ];

  final rewardPack = index(
    rewards,
    (item, title) => '${item['kind']}|${_packKey(title)}',
  );
  final newRewards = [
    for (final reward in data.rewardItems)
      () {
        final pack = rewardPack['${reward.kind}|${_packKey(reward.title)}'];
        if (pack == null ||
            (reward.title == pack['title'] &&
                reward.description == pack['description'])) {
          return reward;
        }
        changed++;
        return RewardItem.fromJson({
          ...reward.toJson(),
          'title': pack['title'],
          'description': pack['description'],
        });
      }(),
  ];

  final coursePack = index(courses, (_, title) => _packKey(title));
  final newCourses = [
    for (final course in data.academyCourses)
      () {
        final pack = coursePack[_packKey(course.title)];
        if (pack == null) return course;
        final modulePack = {
          for (final raw in (pack['modules'] as List? ?? const []))
            _packKey((raw as Map)['title'] as String): raw,
        };
        var courseChanged = false;
        final modules = [
          for (final module in course.modules)
            () {
              final text = modulePack[_packKey(module.title)]?['description'];
              if (text is! String || text == module.description) return module;
              courseChanged = true;
              return module.copyWith(description: text);
            }(),
        ];
        final description = pack['description'] as String? ?? '';
        if (description != course.description) courseChanged = true;
        if (!courseChanged) return course;
        changed++;
        return course.copyWith(description: description, modules: modules);
      }(),
  ];

  if (changed == 0) return (data: data, changed: 0);
  return (
    data: data.copyWith(
      tasks: newTasks,
      rewardItems: newRewards,
      academyCourses: newCourses,
    ),
    changed: changed,
  );
}

Future<List<dynamic>> _loadPack(String name) async =>
    jsonDecode(await rootBundle.loadString('assets/packs/$name.json')) as List;

/// Brings the starter texts she already has up to the bundled wording,
/// after asking. Nothing is added or removed.
Future<void> _updateStarterPacks(
  BuildContext context,
  ValueChanged<LocalAppData> onSave,
  ValueChanged<String> onNotify,
) async {
  final tasks = await _loadPack('tasks');
  final rewards = await _loadPack('rewards');
  final courses = const <dynamic>[];
  final preview = applyStarterTexts(
    _readData(),
    tasks: tasks,
    rewards: rewards,
    courses: courses,
  );
  if (preview.changed == 0) {
    onNotify('Your starter texts are already up to date.');
    return;
  }
  if (!context.mounted) return;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Update starter texts?'),
      content: Text(
        '${preview.changed} starter item(s) get the latest wording. Your own '
        'edits to those titles and descriptions are replaced. Settings, '
        'schedules, progress and history stay as they are.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Update'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  final result = applyStarterTexts(
    _readData(),
    tasks: tasks,
    rewards: rewards,
    courses: courses,
  );
  onSave(result.data);
  onNotify('${result.changed} starter item(s) updated.');
}

/// Adds the starter tasks, phrases and rewards that are missing, e.g. when
/// they were left out in the welcome dialog or everything was reset.
Future<void> _addStarterContent(
  BuildContext context,
  ValueChanged<LocalAppData> onSave,
  ValueChanged<String> onNotify,
) async {
  final allTasks = await _starterTasks();
  final allPhrases = await _starterPhrases();
  final allRewards = await _starterRewards();
  String rewardKey(RewardItem item) => '${item.kind}|${_packKey(item.title)}';
  LocalAppData added(LocalAppData data) {
    final tasks = {for (final t in data.tasks) _packKey(t.title)};
    final phrases = {for (final p in data.phrases) _packKey(p.text)};
    final rewards = {for (final r in data.rewardItems) rewardKey(r)};
    return data.copyWith(
      tasks: [
        ...data.tasks,
        for (final t in allTasks)
          if (!tasks.contains(_packKey(t.title))) t,
      ],
      phrases: [
        ...data.phrases,
        for (final p in allPhrases)
          if (!phrases.contains(_packKey(p.text))) p,
      ],
      rewardItems: [
        ...data.rewardItems,
        for (final r in allRewards)
          if (!rewards.contains(rewardKey(r))) r,
      ],
    );
  }

  final before = _readData();
  final after = added(before);
  final tasks = after.tasks.length - before.tasks.length;
  final phrases = after.phrases.length - before.phrases.length;
  final rewards = after.rewardItems.length - before.rewardItems.length;
  if (tasks + phrases + rewards == 0) {
    onNotify('You already have all the starter content.');
    return;
  }
  if (!context.mounted) return;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Add starter content?'),
      content: Text(
        'Missing here: tasks $tasks, phrases $phrases, rewards and '
        'punishments $rewards. What you have stays as it is.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Add it'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  onSave(added(_readData()));
  onNotify('Starter content added.');
}

class _WelcomeWizard extends StatefulWidget {
  const _WelcomeWizard({required this.onSave});

  final Future<bool> Function(LocalAppData) onSave;

  @override
  State<_WelcomeWizard> createState() => _WelcomeWizardState();
}

class _WelcomeWizardState extends State<_WelcomeWizard> {
  final _pages = PageController();
  int _step = 0;
  late final _name = TextEditingController(text: _readData().profileName);
  bool _tasks = true;
  bool _phrases = true;
  bool _rewards = true;
  bool _reminders = true;
  bool _extreme = false;
  bool _busy = false;

  static const _steps = 4;

  @override
  void dispose() {
    _pages.dispose();
    _name.dispose();
    super.dispose();
  }

  void _go(int step) {
    setState(() => _step = step);
    // With animations off the duration is zero, which animateToPage rejects.
    final duration = _ms(320);
    duration == Duration.zero
        ? _pages.jumpToPage(step)
        : _pages.animateToPage(
            step,
            duration: duration,
            curve: Curves.easeOutCubic,
          );
  }

  Future<void> _finish() async {
    setState(() => _busy = true);
    var data = _readData();
    try {
      final tasks = _tasks ? await _starterTasks() : const <TaskItem>[];
      final phrases = _phrases ? await _starterPhrases() : const <UserPhrase>[];
      final rewards = _rewards ? await _starterRewards() : const <RewardItem>[];
      data = data.copyWith(
        profileName: _name.text.trim().isEmpty ? null : _name.text.trim(),
        tasks: [...data.tasks, ...tasks],
        phrases: [...data.phrases, ...phrases],
        rewardItems: [...data.rewardItems, ...rewards],
        phraseNotifications: _reminders && phrases.isNotEmpty,
        dailyReminder: _reminders,
        onboarded: true,
      );
    } catch (_) {
      data = data.copyWith(onboarded: true);
    }
    if (_extreme) data = _withPlayProfile(data, _extremeProfile);
    if (_reminders && _scheduledReminders) {
      await _requestNotificationPermission();
    }
    await widget.onSave(data);
    if (mounted) Navigator.of(context).pop();
  }

  Widget _page({
    required IconData icon,
    required String title,
    required String text,
    List<Widget> children = const [],
  }) => SingleChildScrollView(
    padding: const EdgeInsets.all(28),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: _pink, size: 40),
        const SizedBox(height: 14),
        Text(
          title,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(text, style: const TextStyle(color: _muted, height: 1.45)),
        const SizedBox(height: 18),
        ...children,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: _card,
    insetPadding: const EdgeInsets.all(16),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560, maxHeight: 600),
      child: Column(
        children: [
          Expanded(
            child: PageView(
              controller: _pages,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _page(
                  icon: Icons.favorite_rounded,
                  title: 'Welcome, good boy',
                  text:
                      'sagitt.puppy is your private training companion: tasks '
                      'with XP, phrases, chastity sessions, training and '
                      'trophies. Everything stays on your devices.',
                  children: [
                    TextField(
                      controller: _name,
                      decoration: const InputDecoration(
                        labelText: 'What should we call you?',
                      ),
                    ),
                  ],
                ),
                StatefulBuilder(
                  builder: (context, setLocal) => _page(
                    icon: Icons.palette_rounded,
                    title: 'Pick your glow',
                    text: 'The accent colour can be changed later in settings.',
                    children: [
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          for (final entry in _accentChoices.entries)
                            ChoiceChip(
                              avatar: CircleAvatar(
                                backgroundColor: entry.value,
                              ),
                              label: Text(entry.key),
                              selected:
                                  _readData().accentColor ==
                                  entry.value.toARGB32(),
                              onSelected: (_) async {
                                await widget.onSave(
                                  _readData().copyWith(
                                    accentColor: entry.value.toARGB32(),
                                  ),
                                );
                                setLocal(() {});
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                StatefulBuilder(
                  builder: (context, setLocal) => _page(
                    icon: Icons.inventory_2_rounded,
                    title: 'Starter pack',
                    text:
                        'Start with a ready set of tasks and phrases. You can '
                        'edit, disable or delete any of them later.',
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _extreme,
                        onChanged: (v) => setLocal(() => _extreme = v),
                        title: const Text('Extreme mode'),
                        subtitle: const Text(
                          'You start on Hard. Extreme adds punishments for '
                          'expired tasks and missed days, and a daily goal of '
                          'at least 3. You can change this in settings.',
                        ),
                      ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _tasks,
                        onChanged: (v) => setLocal(() => _tasks = v ?? false),
                        title: const Text('Task pack (222 tasks)'),
                        subtitle: const Text(
                          'Every intensity, from mild to extreme, is in the '
                          'draw from the start.',
                        ),
                      ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _phrases,
                        onChanged: (v) => setLocal(() => _phrases = v ?? false),
                        title: const Text('Phrase pack (101 phrases)'),
                      ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _rewards,
                        onChanged: (v) => setLocal(() => _rewards = v ?? false),
                        title: const Text('Rewards & punishments (25 + 21)'),
                        subtitle: const Text(
                          'Orgasms and treats; spanking, dildo chair, denial. '
                          'Drawn by hand or after tasks.',
                        ),
                      ),
                    ],
                  ),
                ),
                StatefulBuilder(
                  builder: (context, setLocal) => _page(
                    icon: Icons.notifications_active_rounded,
                    title: 'Reminders & privacy',
                    text:
                        'Phrase reminders and a daily check-in keep you on '
                        'track. Fine-tune them, set a PIN or turn on neutral '
                        'mode any time in Slut Settings.',
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _reminders,
                        onChanged: (v) => setLocal(() => _reminders = v),
                        title: const Text('Turn on reminders'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          await _setPin(context, (d) => widget.onSave(d));
                          setLocal(() {});
                        },
                        icon: const Icon(Icons.pin_rounded),
                        label: Text(
                          _hasPin ? 'PIN is set' : 'Set a PIN (optional)',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
            child: Row(
              children: [
                for (var i = 0; i < _steps; i++)
                  AnimatedContainer(
                    duration: _ms(200),
                    margin: const EdgeInsets.only(right: 6),
                    width: i == _step ? 22 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _step ? _accent : _glassBorder,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                const Spacer(),
                if (_step > 0)
                  TextButton(
                    onPressed: _busy ? null : () => _go(_step - 1),
                    child: const Text('Back'),
                  ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _busy
                      ? null
                      : _step < _steps - 1
                      ? () => _go(_step + 1)
                      : _finish,
                  child: Text(_step < _steps - 1 ? 'Next' : 'Start'),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// H2: tasks v2 — schedules, proof of completion, chains, toy patterns.

const _weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// The moment [task] is scheduled for on [day], or null.
DateTime? _scheduledAt(TaskItem task, DateTime day) {
  if (!task.scheduled || !task.scheduleDays.contains(day.weekday)) return null;
  final parts = task.scheduleTime.split(':');
  final hour = int.tryParse(parts.first);
  final minute = parts.length > 1 ? int.tryParse(parts[1]) : 0;
  if (hour == null || minute == null) return null;
  return DateTime(day.year, day.month, day.day, hour, minute);
}

/// A scheduled task whose time has come today and that has not been
/// assigned or recorded since.
TaskItem? _dueScheduledTask(LocalAppData data, DateTime now) {
  if (data.globalPause) return null;
  for (final task in data.tasks) {
    if (!task.enabled || task.id == data.assignedTaskId) continue;
    final at = _scheduledAt(task, now);
    if (at == null || now.isBefore(at)) continue;
    // Only on the same day, and at most 6 hours late.
    if (now.difference(at) > const Duration(hours: 6)) continue;
    final handled = data.history.any(
      (record) => record.taskId == task.id && !record.recordedAt.isBefore(at),
    );
    if (!handled) return task;
  }
  return null;
}

String _scheduleLabel(TaskItem task) {
  if (!task.scheduled) return '';
  final days = task.scheduleDays.length == 7
      ? 'Every day'
      : [for (final d in task.scheduleDays..sort()) _weekdayShort[d - 1]]
            .join(' ');
  return '$days · ${task.scheduleTime}';
}

/// Text for a disabled Complete button while a timer proof runs.
String? _proofWait(LocalAppData data, TaskItem task) {
  if (task.proof != 'timer' || task.proofMinutes <= 0) return null;
  final started = _taskClockStart(data, DateTime.now());
  if (started == null) return null;
  final left = started
      .add(Duration(minutes: task.proofMinutes))
      .difference(DateTime.now());
  if (left <= Duration.zero) return null;
  return 'Available in ${left.inMinutes}:${(left.inSeconds % 60).toString().padLeft(2, '0')}';
}

Future<void> _completeWithProof(
  BuildContext context,
  LocalAppData data,
  TaskItem task,
  Future<bool> Function(LocalAppData) onSave,
  ValueChanged<String> onNotify, {
  bool chooseReward = false,
}) async {
  var proofPath = '';
  if (task.proof == 'photo') {
    try {
      final picked = await ImagePicker().pickImage(
        source: _scheduledReminders ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 82,
      );
      if (picked == null) {
        onNotify('Add a photo to complete this task.');
        return;
      }
      final base = await getApplicationSupportDirectory();
      final dir = Directory('${base.path}${Platform.pathSeparator}proofs');
      await dir.create(recursive: true);
      final ext = picked.path.contains('.')
          ? picked.path.substring(picked.path.lastIndexOf('.'))
          : '.jpg';
      proofPath =
          '${dir.path}${Platform.pathSeparator}${DateTime.now().millisecondsSinceEpoch}$ext';
      await File(picked.path).copy(proofPath);
    } catch (error) {
      onNotify('Could not attach the photo: $error');
      return;
    }
  }
  await _recordTask(
    _readData(),
    task,
    TaskOutcome.completed,
    onSave,
    onNotify,
    chooseReward: chooseReward,
    proofPath: proofPath,
  );
}

void _showProof(BuildContext context, String path) {
  showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      backgroundColor: _card,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: File(path).existsSync()
                ? InteractiveViewer(child: Image.file(File(path)))
                : const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'This photo is stored on the device that took it.',
                    ),
                  ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    ),
  );
}

/// Extra task options: schedule, proof, chain, toy pattern.
class _TaskExtras {
  _TaskExtras.from(TaskItem? task)
    : days = {...?task?.scheduleDays},
      time = task?.scheduleTime ?? '',
      proof = task?.proof ?? 'none',
      proofMinutes = task?.proofMinutes ?? 5,
      nextTaskId = task?.nextTaskId ?? '',
      toyPattern = task?.toyPattern ?? '',
      toyMinutes = task?.toyMinutes ?? 5;

  Set<int> days;
  String time;
  String proof;
  int proofMinutes;
  String nextTaskId;
  String toyPattern;
  int toyMinutes;
}

class _TaskExtrasEditor extends StatefulWidget {
  const _TaskExtrasEditor({
    required this.extras,
    required this.tasks,
    required this.selfId,
  });

  final _TaskExtras extras;
  final List<TaskItem> tasks;
  final String? selfId;

  @override
  State<_TaskExtrasEditor> createState() => _TaskExtrasEditorState();
}

class _TaskExtrasEditorState extends State<_TaskExtrasEditor> {
  @override
  Widget build(BuildContext context) {
    final e = widget.extras;
    final chainOptions = <String, String>{
      '': 'Nothing (random as usual)',
      for (final task in widget.tasks)
        if (task.id != widget.selfId) task.id: task.title,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 14),
        const Text('Schedule', style: TextStyle(fontWeight: FontWeight.w700)),
        const Text(
          'Pick days and a time to assign this task then. Scheduled tasks '
          'are not drawn at random.',
          style: TextStyle(color: _muted, fontSize: 12),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var d = 1; d <= 7; d++)
              FilterChip(
                label: Text(_weekdayShort[d - 1]),
                selected: e.days.contains(d),
                onSelected: (on) => setState(() {
                  on ? e.days.add(d) : e.days.remove(d);
                  if (e.days.isNotEmpty && e.time.isEmpty) e.time = '20:00';
                }),
              ),
          ],
        ),
        if (e.days.isNotEmpty)
          TextButton.icon(
            onPressed: () async {
              final parts = e.time.split(':');
              final picked = await showTimePicker(
                context: context,
                initialTime: TimeOfDay(
                  hour: int.tryParse(parts.first) ?? 20,
                  minute: parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0,
                ),
              );
              if (picked != null) {
                setState(
                  () => e.time =
                      '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}',
                );
              }
            },
            icon: const Icon(Icons.schedule_rounded, size: 18),
            label: Text('At ${e.time}'),
          ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: e.proof,
          decoration: const InputDecoration(labelText: 'Proof of completion'),
          items: const [
            DropdownMenuItem(value: 'none', child: Text('None')),
            DropdownMenuItem(value: 'photo', child: Text('Photo')),
            DropdownMenuItem(
              value: 'timer',
              child: Text('Minimum time before completing'),
            ),
          ],
          onChanged: (value) => setState(() => e.proof = value ?? 'none'),
        ),
        if (e.proof == 'timer') ...[
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            isExpanded: true,
            initialValue:
                const [1, 2, 5, 10, 15, 20, 30, 45, 60].contains(e.proofMinutes)
                ? e.proofMinutes
                : 5,
            decoration: const InputDecoration(labelText: 'Wait at least'),
            items: [
              for (final m in const [1, 2, 5, 10, 15, 20, 30, 45, 60])
                DropdownMenuItem(value: m, child: Text('$m min')),
            ],
            onChanged: (value) => setState(() => e.proofMinutes = value ?? 5),
          ),
        ],
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: chainOptions.containsKey(e.nextTaskId)
              ? e.nextTaskId
              : '',
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'When completed, assign next',
          ),
          items: [
            for (final entry in chainOptions.entries)
              DropdownMenuItem(
                value: entry.key,
                child: Text(entry.value, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (value) => setState(() => e.nextTaskId = value ?? ''),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: e.toyPattern,
          decoration: const InputDecoration(
            labelText: 'Toy pattern while doing it',
          ),
          items: [
            const DropdownMenuItem(value: '', child: Text('None')),
            for (final pattern in _ToyPattern.values)
              DropdownMenuItem(value: pattern.name, child: Text(pattern.title)),
          ],
          onChanged: (value) => setState(() => e.toyPattern = value ?? ''),
        ),
        if (e.toyPattern.isNotEmpty) ...[
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            isExpanded: true,
            initialValue: const [1, 5, 10, 20, 0].contains(e.toyMinutes)
                ? e.toyMinutes
                : 5,
            decoration: const InputDecoration(labelText: 'Toy runs for'),
            items: const [
              DropdownMenuItem(value: 1, child: Text('1 min')),
              DropdownMenuItem(value: 5, child: Text('5 min')),
              DropdownMenuItem(value: 10, child: Text('10 min')),
              DropdownMenuItem(value: 20, child: Text('20 min')),
              DropdownMenuItem(value: 0, child: Text('Until stopped')),
            ],
            onChanged: (value) => setState(() => e.toyMinutes = value ?? 5),
          ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// H3: keyholder lock for chastity sessions — a planned (optionally hidden)
// end time, a daily wheel, task penalties, hygiene breaks, a keyholder PIN
// for early release and an always-available emergency release.

class LockEvent {
  const LockEvent(this.at, this.minutes, this.reason);

  final DateTime at;

  /// Time added (positive) or removed (negative).
  final int minutes;
  final String reason;

  factory LockEvent.fromJson(Map<String, dynamic> json) => LockEvent(
    DateTime.parse(json['at'] as String),
    (json['minutes'] as num?)?.toInt() ?? 0,
    json['reason'] as String? ?? '',
  );

  Map<String, Object?> toJson() => {
    'at': at.toIso8601String(),
    'minutes': minutes,
    'reason': reason,
  };
}

class KeyholderLock {
  const KeyholderLock({
    required this.plannedEnd,
    this.hideTimer = false,
    this.penaltyMinutes = 120,
    this.pinHash = '',
    this.pinSalt = '',
    this.events = const [],
    this.lastSpinDay = '',
    this.hygieneStartedAt,
    this.hygieneDay = '',
    this.hygieneUsed = 0,
    this.emergency = false,
  });

  final DateTime plannedEnd;
  final bool hideTimer;

  /// Added for every skipped or expired task while locked.
  final int penaltyMinutes;

  /// Keyholder PIN needed to end before [plannedEnd] ('' = none).
  final String pinHash;
  final String pinSalt;
  final List<LockEvent> events;
  final String lastSpinDay;
  final DateTime? hygieneStartedAt;
  final String hygieneDay;
  final int hygieneUsed;
  final bool emergency;

  static const hygieneMinutes = 15;
  static const hygienePerDay = 1;

  factory KeyholderLock.fromJson(Map<String, dynamic> json) => KeyholderLock(
    plannedEnd: DateTime.parse(json['planned_end'] as String),
    hideTimer: json['hide_timer'] as bool? ?? false,
    penaltyMinutes: (json['penalty_minutes'] as num?)?.toInt() ?? 120,
    pinHash: json['pin_hash'] as String? ?? '',
    pinSalt: json['pin_salt'] as String? ?? '',
    events: [
      for (final item in (json['events'] as List? ?? const []))
        LockEvent.fromJson(Map<String, dynamic>.from(item as Map)),
    ],
    lastSpinDay: json['last_spin_day'] as String? ?? '',
    hygieneStartedAt: DateTime.tryParse('${json['hygiene_started_at']}'),
    hygieneDay: json['hygiene_day'] as String? ?? '',
    hygieneUsed: (json['hygiene_used'] as num?)?.toInt() ?? 0,
    emergency: json['emergency'] as bool? ?? false,
  );

  Map<String, Object?> toJson() => {
    'planned_end': plannedEnd.toIso8601String(),
    'hide_timer': hideTimer,
    'penalty_minutes': penaltyMinutes,
    'pin_hash': pinHash,
    'pin_salt': pinSalt,
    'events': [for (final e in events) e.toJson()],
    'last_spin_day': lastSpinDay,
    'hygiene_started_at': hygieneStartedAt?.toIso8601String(),
    'hygiene_day': hygieneDay,
    'hygiene_used': hygieneUsed,
    'emergency': emergency,
  };

  KeyholderLock copyWith({
    DateTime? plannedEnd,
    List<LockEvent>? events,
    String? lastSpinDay,
    DateTime? hygieneStartedAt,
    bool clearHygiene = false,
    String? hygieneDay,
    int? hygieneUsed,
    bool? emergency,
  }) => KeyholderLock(
    plannedEnd: plannedEnd ?? this.plannedEnd,
    hideTimer: hideTimer,
    penaltyMinutes: penaltyMinutes,
    pinHash: pinHash,
    pinSalt: pinSalt,
    events: events ?? this.events,
    lastSpinDay: lastSpinDay ?? this.lastSpinDay,
    hygieneStartedAt: clearHygiene
        ? null
        : hygieneStartedAt ?? this.hygieneStartedAt,
    hygieneDay: hygieneDay ?? this.hygieneDay,
    hygieneUsed: hygieneUsed ?? this.hygieneUsed,
    emergency: emergency ?? this.emergency,
  );

  /// Moves the end time and logs why.
  KeyholderLock adjust(int minutes, String reason, DateTime at) => copyWith(
    plannedEnd: plannedEnd.add(Duration(minutes: minutes)),
    events: [...events, LockEvent(at, minutes, reason)],
  );
}

/// Replaces the active session's lock.
LocalAppData _withLock(LocalAppData data, KeyholderLock lock) {
  final active = data.activeSession;
  if (active == null) return data;
  return data.copyWith(
    sessions: [
      for (final item in data.sessions)
        identical(item, active) ? item.withLock(lock) : item,
    ],
  );
}

@visibleForTesting
LocalAppData lockPenaltyForTask(
  LocalAppData data,
  TaskOutcome outcome,
  String title,
) => _lockPenaltyForTask(data, outcome, title);

/// Adds the task penalty to an active keyholder lock.
LocalAppData _lockPenaltyForTask(
  LocalAppData data,
  TaskOutcome outcome,
  String title,
) {
  final lock = data.activeSession?.lock;
  if (lock == null ||
      lock.penaltyMinutes <= 0 ||
      outcome == TaskOutcome.completed) {
    return data;
  }
  return _withLock(
    data,
    lock.adjust(
      lock.penaltyMinutes,
      'Task ${outcome.name}: $title',
      DateTime.now(),
    ),
  );
}

String _formatLeft(Duration d) {
  if (d.isNegative) return '0m';
  final days = d.inDays;
  final hours = d.inHours.remainder(24);
  final minutes = d.inMinutes.remainder(60);
  return [
    if (days > 0) '${days}d',
    if (days > 0 || hours > 0) '${hours}h',
    '${minutes}m',
  ].join(' ');
}

String _formatShift(int minutes) {
  final sign = minutes < 0 ? '−' : '+';
  final m = minutes.abs();
  return m >= 60 && m % 60 == 0 ? '$sign${m ~/ 60}h' : '$sign${m}m';
}

class _WheelOutcome {
  const _WheelOutcome(this.label, this.minutes, {this.task = false});

  final String label;
  final int minutes;
  final bool task;
}

const _wheel = [
  _WheelOutcome('+1 hour', 60),
  _WheelOutcome('−1 hour', -60),
  _WheelOutcome('+3 hours', 180),
  _WheelOutcome('Nothing', 0),
  _WheelOutcome('+6 hours', 360),
  _WheelOutcome('−2 hours', -120),
  _WheelOutcome('A task now', 0, task: true),
  _WheelOutcome('+12 hours', 720),
];

class _KeyholderPanel extends StatefulWidget {
  const _KeyholderPanel({
    required this.data,
    required this.onSave,
    required this.onNotify,
  });

  final LocalAppData data;
  final ValueChanged<LocalAppData> onSave;
  final ValueChanged<String> onNotify;

  @override
  State<_KeyholderPanel> createState() => _KeyholderPanelState();
}

class _KeyholderPanelState extends State<_KeyholderPanel> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  KeyholderLock get _lock => widget.data.activeSession!.lock!;

  void _save(KeyholderLock lock) => widget.onSave(_withLock(_readData(), lock));

  Future<void> _spin() async {
    final now = DateTime.now();
    final result = await showDialog<_WheelOutcome>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _WheelDialog(),
    );
    if (result == null || !mounted) return;
    var lock = _lock.copyWith(lastSpinDay: _dayStamp(now));
    if (result.minutes != 0) {
      lock = lock.adjust(result.minutes, 'Wheel: ${result.label}', now);
    } else {
      lock = lock.copyWith(
        events: [...lock.events, LockEvent(now, 0, 'Wheel: ${result.label}')],
      );
    }
    var next = _withLock(_readData(), lock);
    if (result.task) {
      final task = _pickTask(next.copyWith(assignedTaskId: ''));
      if (task != null) {
        next = next.copyWith(
          assignedTaskId: task.id,
          taskStartedAt: now,
          clearNextTaskAt: true,
        );
      }
    }
    widget.onSave(next);
    widget.onNotify('Wheel: ${result.label}');
  }

  void _startHygiene() {
    final now = DateTime.now();
    final today = _dayStamp(now);
    final used = _lock.hygieneDay == today ? _lock.hygieneUsed : 0;
    _save(
      _lock.copyWith(
        hygieneStartedAt: now,
        hygieneDay: today,
        hygieneUsed: used + 1,
        events: [..._lock.events, LockEvent(now, 0, 'Hygiene break started')],
      ),
    );
  }

  void _relock() {
    final now = DateTime.now();
    final started = _lock.hygieneStartedAt;
    if (started == null) return;
    final over =
        now.difference(started).inMinutes - KeyholderLock.hygieneMinutes;
    var lock = _lock.copyWith(
      clearHygiene: true,
      events: [..._lock.events, LockEvent(now, 0, 'Relocked after hygiene')],
    );
    if (over > 0) {
      lock = lock.adjust(
        _lock.penaltyMinutes > 0 ? _lock.penaltyMinutes : 60,
        'Hygiene break ${over}m too long',
        now,
      );
      widget.onNotify('Late relock: time added.');
    }
    _save(lock);
  }

  @override
  Widget build(BuildContext context) {
    final lock = _lock;
    final now = DateTime.now();
    final left = lock.plannedEnd.difference(now);
    final today = _dayStamp(now);
    final hygieneLeft =
        KeyholderLock.hygienePerDay -
        (lock.hygieneDay == today ? lock.hygieneUsed : 0);
    final onBreak = lock.hygieneStartedAt != null;
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(16),
      decoration: _glassBox(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.key_rounded, color: _pink),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text(
                      'Keyholder lock',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    if (lock.pinHash.isNotEmpty)
                      const _Tag(label: 'Keyholder PIN'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            left.isNegative
                ? 'Your time is up. You may unlock, good boy.'
                : lock.hideTimer
                ? 'Release time is hidden. Be patient.'
                : 'Release in ${_formatLeft(left)} · ${_formatDate(lock.plannedEnd)}',
            style: TextStyle(
              color: left.isNegative ? _pink : _ink,
              fontWeight: FontWeight.w700,
              fontSize: 16,
            ),
          ),
          if (onBreak) ...[
            const SizedBox(height: 10),
            Text(
              'Hygiene break: relock within '
              '${_formatLeft(lock.hygieneStartedAt!.add(const Duration(minutes: KeyholderLock.hygieneMinutes)).difference(now))}',
              style: const TextStyle(color: Color(0xFFFF8FA0)),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: lock.lastSpinDay == today || onBreak ? null : _spin,
                icon: const Icon(Icons.casino_rounded, size: 18),
                label: Text(
                  lock.lastSpinDay == today
                      ? 'Wheel spun today'
                      : 'Spin the wheel',
                ),
              ),
              if (onBreak)
                FilledButton.icon(
                  onPressed: _relock,
                  icon: const Icon(Icons.lock_rounded, size: 18),
                  label: const Text('Relocked'),
                )
              else
                OutlinedButton.icon(
                  onPressed: hygieneLeft > 0 ? _startHygiene : null,
                  icon: const Icon(Icons.water_drop_rounded, size: 18),
                  label: Text(
                    hygieneLeft > 0
                        ? 'Hygiene break (${KeyholderLock.hygieneMinutes} min)'
                        : 'No hygiene break left today',
                  ),
                ),
            ],
          ),
          if (lock.penaltyMinutes > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Skipped or expired tasks add ${_formatShift(lock.penaltyMinutes)}.',
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
            ),
          if (lock.events.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final event in lock.events.reversed.take(6))
              Text(
                '${_formatDate(event.at)} · ${event.reason}'
                '${event.minutes == 0 || lock.hideTimer ? '' : ' (${_formatShift(event.minutes)})'}',
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
          ],
        ],
      ),
    );
  }
}

class _WheelDialog extends StatefulWidget {
  const _WheelDialog();

  @override
  State<_WheelDialog> createState() => _WheelDialogState();
}

class _WheelDialogState extends State<_WheelDialog>
    with SingleTickerProviderStateMixin {
  late final int _result = Random().nextInt(_wheel.length);
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _motion ? 3600 : 1),
  )..forward();
  late final Animation<double> _angle = CurvedAnimation(
    parent: _spin,
    curve: Curves.easeOutQuart,
  );

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final slice = 2 * math.pi / _wheel.length;
    // Land with the chosen slice under the pointer at the top.
    final target = 6 * 2 * math.pi - (_result + .5) * slice;
    return PopScope(
      // Going back would throw an unlucky result away.
      canPop: false,
      child: AlertDialog(
        title: const Text('Wheel of fortune'),
        content: SizedBox(
          width: 300,
          height: 340,
          child: Column(
            children: [
              Icon(Icons.arrow_drop_down_rounded, color: _pink, size: 40),
              Expanded(
                child: AnimatedBuilder(
                  animation: _angle,
                  builder: (context, _) => Transform.rotate(
                    angle: target * _angle.value,
                    child: CustomPaint(
                      size: const Size.square(260),
                      painter: _WheelPainter(_accent),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              AnimatedBuilder(
                animation: _spin,
                builder: (context, _) => Text(
                  _spin.isCompleted ? _wheel[_result].label : 'Spinning…',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          AnimatedBuilder(
            animation: _spin,
            builder: (context, _) => FilledButton(
              onPressed: _spin.isCompleted
                  ? () => Navigator.pop(context, _wheel[_result])
                  : null,
              child: const Text('Accept'),
            ),
          ),
        ],
      ),
    );
  }
}

class _WheelPainter extends CustomPainter {
  _WheelPainter(this.accent);

  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final slice = 2 * math.pi / _wheel.length;
    for (var i = 0; i < _wheel.length; i++) {
      final paint = Paint()
        ..color = i.isEven
            ? accent.withValues(alpha: .55)
            : const Color(0xFF241E36);
      // Slice i is centred at the top when the wheel is unrotated.
      final start = -math.pi / 2 + i * slice;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        slice,
        true,
        paint,
      );
      final mid = start + slice / 2;
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(mid);
      final text = TextPainter(
        text: TextSpan(
          text: _wheel[i].label,
          style: const TextStyle(
            color: _ink,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, Offset(radius * .32, -text.height / 2));
      canvas.restore();
    }
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = accent,
    );
    canvas.drawCircle(center, 10, Paint()..color = accent);
  }

  @override
  bool shouldRepaint(_WheelPainter old) => old.accent != accent;
}

/// Lock options chosen when starting a session.
class _LockSetup {
  bool enabled = false;
  int minHours = 4;
  int maxHours = 12;
  bool hideTimer = false;
  int penaltyMinutes = 120;
  String pinHash = '';
  String pinSalt = '';

  KeyholderLock? build(DateTime now) {
    if (!enabled) return null;
    final low = math.min(minHours, maxHours) * 60;
    final high = math.max(minHours, maxHours) * 60;
    final minutes = low + (high > low ? Random().nextInt(high - low + 1) : 0);
    return KeyholderLock(
      plannedEnd: now.add(Duration(minutes: minutes)),
      hideTimer: hideTimer,
      penaltyMinutes: penaltyMinutes,
      pinHash: pinHash,
      pinSalt: pinSalt,
      events: [LockEvent(now, 0, 'Locked')],
    );
  }
}

const _lockHourOptions = {
  1: '1 hour',
  2: '2 hours',
  4: '4 hours',
  8: '8 hours',
  12: '12 hours',
  24: '1 day',
  48: '2 days',
  72: '3 days',
  168: '1 week',
};

class _LockSetupEditor extends StatefulWidget {
  const _LockSetupEditor({required this.setup});

  final _LockSetup setup;

  @override
  State<_LockSetupEditor> createState() => _LockSetupEditorState();
}

class _LockSetupEditorState extends State<_LockSetupEditor> {
  @override
  Widget build(BuildContext context) {
    final s = widget.setup;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 10),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Keyholder lock'),
          subtitle: const Text(
            'A random release time in the range you choose, a daily wheel, '
            'task penalties and one hygiene break a day.',
          ),
          value: s.enabled,
          onChanged: (value) => setState(() => s.enabled = value),
        ),
        if (s.enabled) ...[
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: s.minHours,
                  decoration: const InputDecoration(labelText: 'At least'),
                  items: [
                    for (final e in _lockHourOptions.entries)
                      DropdownMenuItem(value: e.key, child: Text(e.value)),
                  ],
                  onChanged: (v) => setState(() => s.minHours = v ?? 4),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: s.maxHours,
                  decoration: const InputDecoration(labelText: 'At most'),
                  items: [
                    for (final e in _lockHourOptions.entries)
                      DropdownMenuItem(value: e.key, child: Text(e.value)),
                  ],
                  onChanged: (v) => setState(() => s.maxHours = v ?? 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            isExpanded: true,
            initialValue: s.penaltyMinutes,
            decoration: const InputDecoration(
              labelText: 'Penalty per skipped or expired task',
            ),
            items: const [
              DropdownMenuItem(value: 0, child: Text('None')),
              DropdownMenuItem(value: 30, child: Text('+30 minutes')),
              DropdownMenuItem(value: 60, child: Text('+1 hour')),
              DropdownMenuItem(value: 120, child: Text('+2 hours')),
              DropdownMenuItem(value: 240, child: Text('+4 hours')),
            ],
            onChanged: (v) => setState(() => s.penaltyMinutes = v ?? 120),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Hide the release time'),
            value: s.hideTimer,
            onChanged: (value) => setState(() => s.hideTimer = value),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              final pin = await _askNewPin(context);
              if (pin == null) return;
              final salt = base64Encode(randomSyncBytes(16));
              final hash = await _hashPin(pin, salt);
              setState(() {
                s.pinSalt = salt;
                s.pinHash = hash;
              });
            },
            icon: const Icon(Icons.key_rounded, size: 18),
            label: Text(
              s.pinHash.isEmpty
                  ? 'Keyholder PIN for early release (optional)'
                  : 'Keyholder PIN set',
            ),
          ),
          const Text(
            'Let your keyholder type the PIN. Without it you can still use '
            'Emergency release: it always works and keeps the session XP.',
            style: TextStyle(color: _muted, fontSize: 12),
          ),
        ],
      ],
    );
  }
}

/// Ends a keyholder session: free after the release time, otherwise only
/// with the keyholder PIN or as an emergency release, which keeps the
/// session XP (no on-time bonus) and is followed by aftercare: nobody should
/// wait out pain to keep their points.
Future<void> _endKeyholderSession(
  BuildContext context,
  ValueChanged<LocalAppData> onSave,
  ValueChanged<String> onNotify,
) async {
  final session = _readData().activeSession;
  final lock = session?.lock;
  if (session == null || lock == null) return;
  final now = DateTime.now();
  final early = now.isBefore(lock.plannedEnd);
  final pin = TextEditingController();
  String? error;
  final choice = await showDialog<String>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialog) => AlertDialog(
        scrollable: true,
        title: Text(early ? 'Still locked' : 'Unlock, good boy'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                early
                    ? lock.hideTimer
                          ? 'Your release time has not come yet.'
                          : 'Release in ${_formatLeft(lock.plannedEnd.difference(now))}.'
                    : 'You kept your lock. +50 XP bonus on top of the session XP.',
              ),
              if (early && lock.pinHash.isNotEmpty) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: pin,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Keyholder PIN',
                    errorText: error,
                  ),
                ),
              ],
              if (early) ...[
                const SizedBox(height: 12),
                const Text(
                  'Emergency release always works, keeps your session XP and '
                  'is logged. Pain, numbness, cold or blue skin, or swelling '
                  'means the cage comes off now, not later.',
                  style: TextStyle(color: _muted, fontSize: 12),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Stay locked'),
          ),
          if (early)
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFFF8FA0),
              ),
              onPressed: () => Navigator.pop(dialogContext, 'emergency'),
              child: const Text('Emergency release'),
            ),
          if (early && lock.pinHash.isNotEmpty)
            FilledButton(
              onPressed: () async {
                if (await _hashPin(pin.text, lock.pinSalt) == lock.pinHash) {
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext, 'keyholder');
                  }
                } else {
                  setDialog(() => error = 'Wrong PIN.');
                }
              },
              child: const Text('Release'),
            ),
          if (!early)
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, 'done'),
              child: const Text('Unlock & claim XP'),
            ),
        ],
      ),
    ),
  );
  if (choice == null) return;
  final current = _readData();
  final active = current.activeSession;
  final activeLock = active?.lock;
  if (active == null || activeLock == null) return;
  final end = DateTime.now();
  final emergency = choice == 'emergency';
  final xp = _sessionXp(active, end, 0) + (choice == 'done' ? 50 : 0);
  final closed = activeLock.copyWith(
    emergency: emergency,
    events: [
      ...activeLock.events,
      LockEvent(
        end,
        0,
        emergency
            ? 'Emergency release'
            : choice == 'keyholder'
            ? 'Released early by keyholder'
            : 'Unlocked on time',
      ),
    ],
  );
  onSave(
    current.copyWith(
      xp: current.xp + xp,
      sessions: [
        for (final item in current.sessions)
          identical(item, active)
              ? item.withLock(closed).finish(end, 0, xp)
              : item,
      ],
    ),
  );
  if (emergency) _domSafety('Emergency release, cage off', callOff: true);
  onNotify(
    emergency
        ? 'Emergency release · +$xp XP. Cage off, look after yourself.'
        : 'Session ended · +$xp XP',
  );
  if (emergency && context.mounted) await _showReleaseAftercare(context);
}

/// Aftercare after an emergency release. Nothing is recorded.
Future<void> _showReleaseAftercare(BuildContext context) => showDialog<void>(
  context: context,
  builder: (dialogContext) => AlertDialog(
    scrollable: true,
    title: const Text('Cage off. Now aftercare, puppy.'),
    content: const SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('You did the right thing. Before anything else:'),
          SizedBox(height: 10),
          Text('•  Check your cock and balls: colour, warmth, feeling.'),
          Text('•  Wash, dry and let the skin breathe for a while.'),
          Text('•  Water and something to eat.'),
          Text('•  Clean the cage before it goes back on.'),
          SizedBox(height: 10),
          Text(
            'Numbness, pain or swelling that does not fade within an hour '
            'needs a doctor, not another session.',
            style: TextStyle(color: _muted, fontSize: 12),
          ),
        ],
      ),
    ),
    actions: [
      FilledButton(
        onPressed: () => Navigator.pop(dialogContext),
        child: const Text('Done'),
      ),
    ],
  ),
);

// ---------------------------------------------------------------------------
// H4: conditioning — mantra typing, desktop phrase flashes, text-to-speech.

final _tts = FlutterTts();
bool _ttsReady = false;

/// Reads [text] aloud when the setting is on (never in neutral mode or
/// while locked).
/// A trance session from the Academy, or the one a Dom ordered. Only a
/// full session counts as a training run and earns XP.
Future<void> _startTrance(
  BuildContext context,
  ValueChanged<LocalAppData> onSave,
  ValueChanged<String> onNotify, {
  dom.TranceOrder? order,
  String domName = 'Your Dom',
}) async {
  final data = _readData();
  final phrases = [
    for (final p in _eligiblePhrases(data, DateTime.now())) p.text,
  ]..shuffle();
  final result = await openTrance(
    context,
    mantras: phrases.isEmpty ? const ['I am a good boy.'] : phrases,
    media: [
      for (final item in libraryVideosForDom(_librarySettings(data)))
        dom.DomMedia(path: item.path, title: item.name),
    ],
    speak: (text) => _speak(text, force: true),
    stopSpeaking: () async {
      if (_ttsReady) await _tts.stop();
    },
    toysAvailable: data.devicesEnabled && _toys.connected,
    orderedMinutes: order?.minutes,
    orderedMantra: order == null || order.mantra.isEmpty ? null : order.mantra,
    domName: domName,
  );
  if (result == null) return;
  if (order != null) {
    _domInbox?.tranceDone(
      order.id,
      result.summary,
      completed: result.completed,
    );
  }
  if (!result.completed) {
    onNotify(result.summary);
    return;
  }
  final current = _readData();
  onSave(
    current.copyWith(
      xp: current.xp + result.xp,
      trainingRuns: [
        ...current.trainingRuns,
        TrainingRun(
          mode: 'trance',
          at: DateTime.now(),
          seconds: result.seconds,
          count: (result.accuracy * 100).round(),
          targetReached: result.accuracy >= .9,
          xp: result.xp,
        ),
      ],
    ),
  );
  onNotify('${result.summary} · +${result.xp} XP');
}

Future<void> _speak(String text, {bool force = false}) async {
  final data = _readData();
  if (_safeStopActive) return;
  if (!force && (!data.ttsPhrases || data.neutralMode || _locked.value)) {
    return;
  }
  try {
    if (!_ttsReady) {
      await _tts.setSpeechRate(_desktopWindow ? .9 : .45);
      _ttsReady = true;
    }
    await _tts.stop();
    await _tts.speak(text);
  } catch (_) {
    // Speech is optional.
  }
}

String _normalizeMantra(String text) => text
    .toLowerCase()
    .replaceAll(RegExp(r"[^\p{L}\p{N}\s']", unicode: true), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

class _MantraPage extends StatefulWidget {
  const _MantraPage({required this.onSave, required this.onNotify});

  final ValueChanged<LocalAppData> onSave;
  final ValueChanged<String> onNotify;

  @override
  State<_MantraPage> createState() => _MantraPageState();
}

class _MantraPageState extends State<_MantraPage> {
  final _custom = TextEditingController();
  final _input = TextEditingController();
  final _focus = FocusNode();
  String _phrase = '';
  int _target = 10;
  int _done = 0;
  int _mistakes = 0;
  bool _speakAloud = false;
  bool _wrongFlash = false;
  late bool _toyPulse = _savedTrainerToyLink('mantra') == _TrainerToyLink.pulse;
  DateTime? _started;
  int? _resultXp;

  @override
  void initState() {
    super.initState();
    _shuffle();
  }

  @override
  void dispose() {
    _custom.dispose();
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _shuffle() {
    final phrase = _pickPhrase(
      _eligiblePhrases(_readData(), DateTime.now()),
      avoidId: '',
    );
    setState(() {
      _phrase = phrase?.text ?? 'I am a good boy.';
      _custom.text = _phrase;
    });
  }

  void _start() {
    final text = _custom.text.trim();
    if (_normalizeMantra(text).isEmpty) return;
    setState(() {
      _phrase = text;
      _done = 0;
      _mistakes = 0;
      _resultXp = null;
      _started = DateTime.now();
    });
    if (_speakAloud) _speak(text, force: true);
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  Future<void> _submit(String value) async {
    if (_started == null) return;
    if (_normalizeMantra(value) == _normalizeMantra(_phrase)) {
      setState(() => _done++);
      if (_speakAloud) _speak(_phrase, force: true);
      final cap = _deviceCap() * _readData().trainerToyPower / 100;
      if (_toyPulse && cap > 0) {
        _toys.vibrate(cap);
        Future<void>.delayed(
          const Duration(milliseconds: 300),
          () => _toys.vibrate(0),
        );
      }
    } else {
      setState(() {
        _mistakes++;
        _wrongFlash = true;
      });
      Future<void>.delayed(const Duration(milliseconds: 350), () {
        if (mounted) setState(() => _wrongFlash = false);
      });
    }
    _input.clear();
    _focus.requestFocus();
    if (_done >= _target) await _finish();
  }

  Future<void> _finish() async {
    final seconds = DateTime.now().difference(_started!).inSeconds;
    final accuracy = _target / (_target + _mistakes);
    final xp = math.min(40, _target * 2) + (accuracy >= .9 ? 10 : 0);
    final current = _readData();
    widget.onSave(
      current.copyWith(
        xp: current.xp + xp,
        trainingRuns: [
          ...current.trainingRuns,
          TrainingRun(
            mode: 'mantra',
            at: DateTime.now(),
            seconds: seconds,
            count: _target,
            targetReached: true,
            xp: xp,
          ),
        ],
      ),
    );
    setState(() {
      _resultXp = xp;
      _started = null;
    });
    widget.onNotify('Mantra done · +$xp XP');
  }

  @override
  Widget build(BuildContext context) {
    final running = _started != null;
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(
          children: [
            _WindowDragArea(
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  const Expanded(
                    child: Text(
                      'Mantra',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (_desktopWindow) const _WindowControls(),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: running ? _runningView() : _setupView(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _setupView() => [
    const Text(
      'Type the mantra again and again until it sticks. Every line must '
      'match (case and punctuation do not matter).',
      style: TextStyle(color: _muted),
    ),
    const SizedBox(height: 14),
    TextField(
      controller: _custom,
      maxLines: 3,
      minLines: 1,
      decoration: InputDecoration(
        labelText: 'Mantra',
        suffixIcon: IconButton(
          tooltip: 'Random phrase',
          onPressed: _shuffle,
          icon: const Icon(Icons.shuffle_rounded),
        ),
      ),
    ),
    const SizedBox(height: 14),
    const Text('Repetitions', style: TextStyle(fontWeight: FontWeight.w700)),
    const SizedBox(height: 8),
    _PillTabs<int>(
      value: _target,
      options: const {5: '5', 10: '10', 20: '20', 50: '50'},
      onChanged: (value) => setState(() => _target = value),
    ),
    Material(
      type: MaterialType.transparency,
      child: SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Read it aloud'),
        value: _speakAloud,
        onChanged: (value) => setState(() => _speakAloud = value),
      ),
    ),
    if (_readData().devicesEnabled && _toys.connected)
      Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Toy pulse for every correct line'),
          value: _toyPulse,
          onChanged: (value) {
            setState(() => _toyPulse = value);
            widget.onSave(
              _withTrainerToyLink(
                'mantra',
                value ? _TrainerToyLink.pulse : _TrainerToyLink.off,
              ),
            );
          },
        ),
      ),
    if (_resultXp != null)
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(
          'Done: $_target lines, $_mistakes mistake(s) · +$_resultXp XP',
          style: TextStyle(color: _pink, fontWeight: FontWeight.w700),
        ),
      ),
    FilledButton.icon(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 18),
      ),
      onPressed: _start,
      icon: const Icon(Icons.play_arrow_rounded),
      label: const Text('Start'),
    ),
    const SizedBox(height: 8),
    const Text(
      'XP: 2 per line (max 40) + 10 for 90% accuracy or better.',
      textAlign: TextAlign.center,
      style: TextStyle(color: _muted, fontSize: 12),
    ),
  ];

  List<Widget> _runningView() => [
    _SegBar(value: _done / _target),
    const SizedBox(height: 8),
    Text(
      '$_done / $_target · $_mistakes mistake(s)',
      textAlign: TextAlign.center,
      style: const TextStyle(color: _muted),
    ),
    const SizedBox(height: 24),
    AnimatedContainer(
      duration: _ms(150),
      padding: const EdgeInsets.all(22),
      decoration: _glassBox().copyWith(
        border: Border.all(
          color: _wrongFlash ? const Color(0xFFFF6B81) : _accent,
          width: 2,
        ),
      ),
      child: Text(
        _phrase,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w800,
          height: 1.3,
          shadows: [
            Shadow(color: _accent.withValues(alpha: .6), blurRadius: 16),
          ],
        ),
      ),
    ),
    const SizedBox(height: 20),
    TextField(
      controller: _input,
      focusNode: _focus,
      autofocus: true,
      enableInteractiveSelection: false,
      contextMenuBuilder: null,
      textInputAction: TextInputAction.done,
      onSubmitted: _submit,
      decoration: const InputDecoration(labelText: 'Type it and press Enter'),
    ),
    const SizedBox(height: 12),
    TextButton(
      onPressed: () => setState(() => _started = null),
      child: const Text('Give up'),
    ),
  ];
}

// ---- Desktop phrase flashes --------------------------------------------------

bool _flashing = false;
DateTime _lastFlash = DateTime.fromMillisecondsSinceEpoch(0);

/// Briefly shows [text] as a click-through banner over whatever is on screen.
Future<void> _flashOverlay(String text) async {
  if (_flashing || !_desktopWindow) return;
  _flashing = true;
  _lastFlash = DateTime.now();
  try {
    _popup.value = _PopupState(
      _Reminder(_ReminderKind.phrase, '', text),
      window: true,
      flash: true,
    );
    try {
      await WidgetsBinding.instance.endOfFrame.timeout(
        const Duration(milliseconds: 400),
      );
    } catch (_) {}
    final display = await screenRetriever.getPrimaryDisplay();
    final origin = display.visiblePosition ?? Offset.zero;
    final area = display.visibleSize ?? display.size;
    final width = math.min(1100.0, area.width - 80);
    await windowManager.setMinimumSize(const Size(200, 60));
    await windowManager.setAlwaysOnTop(true);
    await _setSkipTaskbar(true);
    await windowManager.setIgnoreMouseEvents(true);
    await windowManager.setOpacity(.92);
    await windowManager.setBounds(
      Rect.fromLTWH(
        origin.dx + (area.width - width) / 2,
        origin.dy + area.height * .12,
        width,
        130,
      ),
    );
    await windowManager.show(inactive: true);
    unawaited(_speak(text));
    await Future<void>.delayed(const Duration(milliseconds: 3200));
  } catch (_) {
    // Flashes are optional.
  } finally {
    try {
      await windowManager.hide();
      await windowManager.setIgnoreMouseEvents(false);
      await windowManager.setOpacity(1);
      await windowManager.setAlwaysOnTop(false);
      await _setSkipTaskbar(false);
      await windowManager.setMinimumSize(const Size(900, 600));
    } catch (_) {}
    _popup.value = null;
    _flashing = false;
  }
}

class _FlashCard extends StatelessWidget {
  const _FlashCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xFF0B0A12),
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 600),
      builder: (context, t, child) => Opacity(opacity: t, child: child),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: _accent.withValues(alpha: .7), width: 2),
          gradient: RadialGradient(
            colors: [_accent.withValues(alpha: .25), const Color(0xFF0B0A12)],
            radius: 1.4,
          ),
        ),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Text(
          text,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: _ink,
            fontSize: 34,
            fontWeight: FontWeight.w900,
            letterSpacing: .5,
            shadows: [Shadow(color: _accent, blurRadius: 24)],
          ),
        ),
      ),
    ),
  );
}

class _ConditioningSettings extends StatelessWidget {
  const _ConditioningSettings({required this.data, required this.onSave});

  final LocalAppData data;
  final ValueChanged<LocalAppData> onSave;

  @override
  Widget build(BuildContext context) => _Surface(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Conditioning', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 6),
        const Text(
          'Let your phrases follow you. They use the phrase schedule '
          '(active and quiet hours) and stay off in neutral mode or while '
          'sagitt.puppy is locked.',
          style: TextStyle(color: _muted),
        ),
        Material(
          type: MaterialType.transparency,
          child: Column(
            children: [
              if (_desktopWindow)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Flash phrases over the desktop'),
                  subtitle: const Text(
                    'While sagitt.puppy is in the tray, a phrase glows at the top '
                    'of the screen for 3 seconds. Clicks pass through it.',
                  ),
                  value: data.overlayPhrases,
                  onChanged: (value) =>
                      onSave(_readData().copyWith(overlayPhrases: value)),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Read phrases aloud'),
                subtitle: const Text(
                  'Phrase reminders and flashes are spoken by the system voice.',
                ),
                value: data.ttsPhrases,
                onChanged: (value) =>
                    onSave(_readData().copyWith(ttsPhrases: value)),
              ),
            ],
          ),
        ),
        if (_desktopWindow && data.overlayPhrases)
          SizedBox(
            width: 280,
            child: _SettingsChoice(
              title: 'Flash about every',
              subtitle: 'A random moment around this interval.',
              value: data.overlayIntervalMinutes,
              options: const {
                5: '5 minutes',
                10: '10 minutes',
                15: '15 minutes',
                30: '30 minutes',
                60: '1 hour',
              },
              onChanged: (value) =>
                  onSave(_readData().copyWith(overlayIntervalMinutes: value)),
            ),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            if (_desktopWindow)
              OutlinedButton(
                onPressed: () async {
                  final phrase = _pickPhrase(
                    _eligiblePhrases(_readData(), DateTime.now()),
                    avoidId: '',
                  );
                  await windowManager.hide();
                  await Future<void>.delayed(const Duration(milliseconds: 400));
                  await _flashOverlay(phrase?.text ?? 'Good boy.');
                  await windowManager.show();
                  await windowManager.maximize();
                },
                child: const Text('Preview a flash'),
              ),
            OutlinedButton(
              onPressed: () => _speak(
                _pickPhrase(
                      _eligiblePhrases(_readData(), DateTime.now()),
                      avoidId: '',
                    )?.text ??
                    'Good boy.',
                force: true,
              ),
              child: const Text('Test the voice'),
            ),
          ],
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// H5: gamification — coins, daily / weekly challenges, a reward shop,
// streak freezes and an activity heatmap.

class ShopItem {
  const ShopItem({required this.id, required this.name, required this.cost});

  final String id;
  final String name;
  final int cost;

  factory ShopItem.fromJson(Map<String, dynamic> json) => ShopItem(
    id: json['id'] as String,
    name: json['name'] as String? ?? 'Reward',
    cost: (json['cost'] as num?)?.toInt() ?? 50,
  );

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'cost': cost};
}

class Purchase {
  const Purchase({required this.at, required this.name, required this.cost});

  final DateTime at;
  final String name;
  final int cost;

  factory Purchase.fromJson(Map<String, dynamic> json) => Purchase(
    at: DateTime.parse(json['at'] as String),
    name: json['name'] as String? ?? '',
    cost: (json['cost'] as num?)?.toInt() ?? 0,
  );

  Map<String, Object?> toJson() => {
    'at': at.toIso8601String(),
    'name': name,
    'cost': cost,
  };
}

const _streakFreezeCost = 60;

/// Coins for a completed task: 5 + its intensity.
int _taskCoins(TaskItem task) => 5 + task.intensity;

// ---- Challenges ---------------------------------------------------------------

class _Challenge {
  const _Challenge({
    required this.id,
    required this.title,
    required this.goal,
    required this.progress,
    required this.coins,
    required this.xp,
    required this.weekly,
  });

  final String id;
  final String title;
  final int goal;
  final int progress;
  final int coins;
  final int xp;
  final bool weekly;

  bool get done => progress >= goal;
}

int _completedBetween(LocalAppData data, DateTime start, DateTime end) => data
    .history
    .where(
      (r) =>
          r.outcome == TaskOutcome.completed &&
          !r.recordedAt.isBefore(start) &&
          r.recordedAt.isBefore(end),
    )
    .length;

int _skippedBetween(LocalAppData data, DateTime start, DateTime end) => data
    .history
    .where(
      (r) =>
          r.outcome != TaskOutcome.completed &&
          !r.recordedAt.isBefore(start) &&
          r.recordedAt.isBefore(end),
    )
    .length;

int _runsBetween(
  LocalAppData data,
  DateTime start,
  DateTime end, {
  String? mode,
}) => data.trainingRuns
    .where(
      (r) =>
          (mode == null || r.mode == mode) &&
          !r.at.isBefore(start) &&
          r.at.isBefore(end),
    )
    .length;

int _lockedMinutesBetween(LocalAppData data, DateTime start, DateTime end) {
  var total = 0;
  final now = DateTime.now();
  for (final s in data.sessions) {
    final from = s.startedAt.isAfter(start) ? s.startedAt : start;
    final sEnd = s.endedAt ?? now;
    final to = sEnd.isBefore(end) ? sEnd : end;
    if (to.isAfter(from)) total += to.difference(from).inMinutes;
  }
  return total;
}

/// Today's three and this week's two challenges, picked by date.
List<_Challenge> _challenges(LocalAppData data, DateTime now) {
  final today = _serviceDayStart(now, data.serviceDayStartHour);
  final dayStart = _dayBegins(data, today);
  final dayEnd = _dayBegins(data, _addDays(today, 1));
  final thisWeek = _weekStart(now, data);
  final weekStart = _dayBegins(data, thisWeek);
  final weekEnd = _dayBegins(data, _addDays(thisWeek, 7));
  final day = _dayStamp(today);
  final week = _dayStamp(thisWeek);
  final rnd = Random(today.millisecondsSinceEpoch ~/ 86400000);
  final tasksGoal = 2 + rnd.nextInt(3);
  final daily = <_Challenge>[
    _Challenge(
      id: 'd:$day:tasks',
      title: 'Complete $tasksGoal tasks',
      goal: tasksGoal,
      progress: _completedBetween(data, dayStart, dayEnd),
      coins: 10 * tasksGoal,
      xp: 20,
      weekly: false,
    ),
    _Challenge(
      id: 'd:$day:train',
      title: 'Finish a training run',
      goal: 1,
      progress: _runsBetween(data, dayStart, dayEnd),
      coins: 15,
      xp: 15,
      weekly: false,
    ),
    _Challenge(
      id: 'd:$day:mantra',
      title: 'Type a mantra',
      goal: 1,
      progress: _runsBetween(data, dayStart, dayEnd, mode: 'mantra'),
      coins: 15,
      xp: 15,
      weekly: false,
    ),
    _Challenge(
      id: 'd:$day:clean',
      title: 'Complete 2 tasks without skipping any',
      goal: 2,
      progress: _skippedBetween(data, dayStart, dayEnd) > 0
          ? 0
          : _completedBetween(data, dayStart, dayEnd),
      coins: 25,
      xp: 25,
      weekly: false,
    ),
    _Challenge(
      id: 'd:$day:lock',
      title: 'Stay locked for 3 hours',
      goal: 180,
      progress: _lockedMinutesBetween(data, dayStart, dayEnd),
      coins: 20,
      xp: 20,
      weekly: false,
    ),
  ]..shuffle(rnd);
  final weekRnd = Random(thisWeek.millisecondsSinceEpoch ~/ 86400000);
  final weekTasks = 10 + 5 * weekRnd.nextInt(3);
  final weekly = <_Challenge>[
    _Challenge(
      id: 'w:$week:tasks',
      title: 'Complete $weekTasks tasks this week',
      goal: weekTasks,
      progress: _completedBetween(data, weekStart, weekEnd),
      coins: 6 * weekTasks,
      xp: 60,
      weekly: true,
    ),
    _Challenge(
      id: 'w:$week:train',
      title: 'Finish 5 training runs this week',
      goal: 5,
      progress: _runsBetween(data, weekStart, weekEnd),
      coins: 60,
      xp: 50,
      weekly: true,
    ),
    _Challenge(
      id: 'w:$week:lock',
      title: 'Stay locked for 24 hours this week',
      goal: 24 * 60,
      progress: _lockedMinutesBetween(data, weekStart, weekEnd),
      coins: 80,
      xp: 60,
      weekly: true,
    ),
  ]..shuffle(weekRnd);
  return [...daily.take(3), ...weekly.take(2)];
}

String _challengeProgress(_Challenge c) {
  final lockGoal = c.id.endsWith(':lock');
  if (lockGoal) {
    return '${(math.min(c.progress, c.goal) / 60).toStringAsFixed(1)} / ${c.goal ~/ 60} h';
  }
  return '${math.min(c.progress, c.goal)} / ${c.goal}';
}

class _ChallengesCard extends StatelessWidget {
  const _ChallengesCard({required this.data, required this.onSave});

  final LocalAppData data;
  final ValueChanged<LocalAppData> onSave;

  void _claim(_Challenge c) {
    final current = _readData();
    if (current.claimedChallenges.contains(c.id)) return;
    onSave(
      current.copyWith(
        coins: current.coins + c.coins,
        xp: current.xp + c.xp,
        claimedChallenges: [
          // Keep the list short: only the last 60 claims matter.
          ...current.claimedChallenges.reversed.take(59).toList().reversed,
          c.id,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _challenges(data, DateTime.now());
    return _Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Challenges',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              Icon(Icons.toll_rounded, color: _pink, size: 20),
              const SizedBox(width: 6),
              Text(
                '${data.coins} coins',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Three new ones every day, two every week. Spend coins in the '
            'reward shop (Tasks & Rewards → Shop).',
            style: TextStyle(color: _muted),
          ),
          const SizedBox(height: 12),
          for (final c in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Icon(
                    c.weekly ? Icons.date_range_rounded : Icons.today_rounded,
                    color: c.done ? _pink : _muted,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.title,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        _SegBar(value: math.min(1, c.progress / c.goal)),
                        const SizedBox(height: 2),
                        Text(
                          '${_challengeProgress(c)} · ${c.coins} coins + ${c.xp} XP',
                          style: const TextStyle(color: _muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (data.claimedChallenges.contains(c.id))
                    const _Tag(label: 'Claimed')
                  else
                    FilledButton(
                      onPressed: c.done ? () => _claim(c) : null,
                      child: const Text('Claim'),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ---- Shop -------------------------------------------------------------------

class _ShopView extends StatelessWidget {
  const _ShopView({
    required this.data,
    required this.onSave,
    required this.onNotify,
  });

  final LocalAppData data;
  final ValueChanged<LocalAppData> onSave;
  final ValueChanged<String> onNotify;

  Future<void> _edit(BuildContext context, [ShopItem? existing]) async {
    final name = TextEditingController(text: existing?.name ?? '');
    final cost = TextEditingController(text: '${existing?.cost ?? 100}');
    String? nameError, costError;
    final result = await showDialog<ShopItem>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          scrollable: true,
          title: Text(existing == null ? 'New reward' : 'Edit reward'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  autofocus: true,
                  decoration: InputDecoration(
                    errorText: nameError,
                    labelText: 'Reward (e.g. 30 min of gaming, unlock early)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: cost,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    errorText: costError,
                    labelText: 'Price in coins',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final price = int.tryParse(cost.text) ?? 0;
                setDialogState(() {
                  nameError = name.text.trim().isEmpty
                      ? 'Give it a name.'
                      : null;
                  costError = price <= 0 ? 'Give it a price.' : null;
                });
                if (nameError != null || costError != null) return;
                Navigator.pop(
                  dialogContext,
                  ShopItem(
                    id: existing?.id ?? _newId(),
                    name: name.text.trim(),
                    cost: price,
                  ),
                );
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (result == null) return;
    final current = _readData();
    onSave(
      current.copyWith(
        shopItems: existing == null
            ? [...current.shopItems, result]
            : [
                for (final item in current.shopItems)
                  item.id == result.id ? result : item,
              ],
      ),
    );
  }

  void _buy(String name, int cost, {bool freeze = false}) {
    final current = _readData();
    if (current.coins < cost) {
      onNotify('Not enough coins yet.');
      return;
    }
    onSave(
      current.copyWith(
        coins: current.coins - cost,
        streakFreezes: freeze ? current.streakFreezes + 1 : null,
        purchases: [
          ...current.purchases,
          Purchase(at: DateTime.now(), name: name, cost: cost),
        ],
      ),
    );
    onNotify(freeze ? 'Streak freeze ready.' : 'Bought: $name. Enjoy it.');
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _Surface(
        child: Row(
          children: [
            Icon(Icons.toll_rounded, color: _pink, size: 34),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${data.coins} coins',
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Text(
                    'Earn coins with tasks (5 + intensity) and challenges.',
                    style: TextStyle(color: _muted),
                  ),
                ],
              ),
            ),
            FilledButton.icon(
              onPressed: () => _edit(context),
              icon: const Icon(Icons.add_rounded),
              label: const Text('New reward'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      _Surface(
        child: Row(
          children: [
            const Icon(Icons.ac_unit_rounded, color: Color(0xFF7DD3FC)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Streak freeze',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  Text(
                    'Saves your streak on a day you miss your goal. You have '
                    '${data.streakFreezes}.',
                    style: const TextStyle(color: _muted),
                  ),
                ],
              ),
            ),
            FilledButton(
              onPressed: data.coins >= _streakFreezeCost
                  ? () => _buy('Streak freeze', _streakFreezeCost, freeze: true)
                  : null,
              child: const Text('$_streakFreezeCost coins'),
            ),
          ],
        ),
      ),
      for (final item in data.shopItems) ...[
        const SizedBox(height: 10),
        _Surface(
          child: Row(
            children: [
              Icon(Icons.card_giftcard_rounded, color: _pink),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  item.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                tooltip: 'Edit',
                onPressed: () => _edit(context, item),
                icon: const Icon(Icons.edit_rounded, size: 18),
              ),
              IconButton(
                tooltip: 'Delete',
                onPressed: () => onSave(
                  _readData().copyWith(
                    shopItems: [
                      for (final other in _readData().shopItems)
                        if (other.id != item.id) other,
                    ],
                  ),
                ),
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
              ),
              const SizedBox(width: 6),
              FilledButton(
                onPressed: data.coins >= item.cost
                    ? () => _buy(item.name, item.cost)
                    : null,
                child: Text('${item.cost} coins'),
              ),
            ],
          ),
        ),
      ],
      if (data.shopItems.isEmpty)
        const Padding(
          padding: EdgeInsets.only(top: 14),
          child: Text(
            'Add your own rewards: a treat, an hour of gaming, choosing '
            'tomorrow\'s outfit, an early unlock…',
            style: TextStyle(color: _muted),
          ),
        ),
      if (data.purchases.isNotEmpty) ...[
        const SizedBox(height: 18),
        Text('Bought', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        for (final p in data.purchases.reversed.take(15))
          Text(
            '${_formatDate(p.at)} · ${p.name} · −${p.cost}',
            style: const TextStyle(color: _muted),
          ),
      ],
    ],
  );
}

// ---- Streak freeze ------------------------------------------------------------

bool _dayFrozen(LocalAppData data, DateTime day) =>
    data.frozenDays.contains(_dayStamp(day));

/// Uses a freeze for yesterday when it would otherwise break the streak.
LocalAppData? _autoStreakFreeze(LocalAppData data, DateTime now) {
  if (data.streakFreezes <= 0) return null;
  final today = _serviceDayStart(now, data.serviceDayStartHour);
  final yesterday = _addDays(today, -1);
  final before = _addDays(today, -2);
  if (_completedOnServiceDay(data, yesterday) >= data.dailyGoal ||
      _dayFrozen(data, yesterday)) {
    return null;
  }
  final hadStreak =
      _completedOnServiceDay(data, before) >= data.dailyGoal ||
      _dayFrozen(data, before);
  if (!hadStreak) return null;
  return data.copyWith(
    streakFreezes: data.streakFreezes - 1,
    frozenDays: [...data.frozenDays, _dayStamp(yesterday)],
  );
}

// ---- Activity heatmap -----------------------------------------------------------
// The grid itself is ActivityHeatmap in sagittarix_core; a square counts
// completed tasks and training runs.

Iterable<DateTime> _activityDays(LocalAppData data) => [
  for (final r in data.history)
    if (r.outcome == TaskOutcome.completed)
      _serviceDayStart(r.recordedAt, data.serviceDayStartHour),
  for (final r in data.trainingRuns)
    _serviceDayStart(r.at, data.serviceDayStartHour),
];

// ---------------------------------------------------------------------------
// H6: funscript playback lives in sagittarix_core (Funscript,
// FunscriptDriver): a "<video>.funscript" next to a Library video drives the
// connected toy in sync with the picture.

// ---------------------------------------------------------------------------
// H7: widgets — an Android home-screen widget and a Windows mini panel.

String? _lastWidgetPayload;

/// Pushes the current task and today's numbers to the Android widgets.
Future<void> _updateHomeWidget(LocalAppData data) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  final private = data.neutralMode || data.lockPinHash.isNotEmpty;
  final task = _assignedTask(data);
  final now = DateTime.now();
  final today = _completedOnServiceDay(
    data,
    _serviceDayStart(now, data.serviceDayStartHour),
  );
  final title = private ? 'sagitt.puppy' : 'sagitt.puppy · Level ${data.level}';
  final taskText = private
      ? 'Tap to open.'
      : task == null
      ? 'No task right now. Tap for the next one.'
      : task.title;
  final stats = private
      ? ''
      : '$today/${data.dailyGoal} today · '
            '${_currentStreakDays(data, now)}-day streak · ${data.coins} coins';
  // The next days too: a widget changes with the day without the app.
  final day = _serviceDayStart(now, data.serviceDayStartHour);
  final starts = [
    for (var i = 0; i < 3; i++)
      DateTime(day.year, day.month, day.day + i, data.serviceDayStartHour),
  ];
  final state = homeWidgetState(
    buildWidgetSnapshot(data, now, 0),
    private: private,
    streaks: [
      for (final start in starts) (start, _currentStreakDays(data, start)),
    ],
  );
  final payload = '$title|$taskText|$stats|$state';
  if (payload == _lastWidgetPayload) return;
  _lastWidgetPayload = payload;
  try {
    await HomeWidget.saveWidgetData<String>('title', title);
    await HomeWidget.saveWidgetData<String>('task', taskText);
    await HomeWidget.saveWidgetData<String>('stats', stats);
    await HomeWidget.saveWidgetData<String>(homeWidgetStateKey, state);
    // Full names: the classes are not in the package of the application id.
    for (final name in [
      'com.example.boy_trainer.GoodBoyWidgetProvider',
      ...homeWidgetClasses,
    ]) {
      await HomeWidget.updateWidget(qualifiedAndroidName: name);
    }
  } catch (_) {
    // No widget placed, or the launcher refused: nothing to do.
  }
}

// ---- Windows mini panel ---------------------------------------------------------

bool _miniActive = false;

/// Set by the shell; saves app data from the mini panel.
Future<bool> Function(LocalAppData) _miniSave = (_) async => false;

Future<void> _enterMini() async {
  if (!_desktopWindow || _miniActive || _flashing) return;
  _miniActive = true;
  _popup.value = const _PopupState(
    _Reminder(_ReminderKind.test, '', ''),
    window: true,
    mini: true,
  );
  try {
    final display = await screenRetriever.getPrimaryDisplay();
    final origin = display.visiblePosition ?? Offset.zero;
    final area = display.visibleSize ?? display.size;
    await windowManager.setMinimumSize(const Size(200, 100));
    if (await windowManager.isMaximized()) await windowManager.unmaximize();
    if (await windowManager.isFullScreen()) {
      await windowManager.setFullScreen(false);
    }
    await windowManager.setAlwaysOnTop(true);
    await _setSkipTaskbar(true);
    await windowManager.setBounds(
      Rect.fromLTWH(origin.dx + area.width - 356, origin.dy + 16, 340, 210),
    );
    await windowManager.show();
  } catch (_) {
    await _leaveMini(open: true);
  }
}

Future<void> _leaveMini({required bool open}) async {
  if (!_miniActive) return;
  _miniActive = false;
  _popup.value = null;
  await _leavePopupWindow(open: open);
  if (!open) _noteBackground();
}

class _MiniPanel extends StatefulWidget {
  const _MiniPanel();

  @override
  State<_MiniPanel> createState() => _MiniPanelState();
}

class _MiniPanelState extends State<_MiniPanel> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _count({bool leaked = false}) {
    final data = _normalizeForServiceDay(_readData(), DateTime.now());
    _miniSave(
      leaked
          ? data.copyWith(leakedCount: data.leakedCount + 1)
          : data.copyWith(cockMindCount: data.cockMindCount + 1),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _readData();
    final task = _assignedTask(data);
    final started = _taskClockStart(data, DateTime.now());
    final left = task != null && started != null
        ? started
              .add(Duration(minutes: task.durationMinutes))
              .difference(DateTime.now())
        : null;
    final hidden = data.neutralMode || _locked.value;
    return Material(
      color: const Color(0xFF16131F),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: _accent.withValues(alpha: .6)),
        ),
        padding: const EdgeInsets.fromLTRB(12, 6, 6, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DragToMoveArea(
              child: Row(
                children: [
                  Image.asset('assets/app/icon.png', width: 18, height: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'sagitt.puppy · Lv ${data.level}',
                      style: TextStyle(
                        color: _pink,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    onPressed: () => _leaveMini(open: true),
                    icon: const Icon(Icons.open_in_full_rounded),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    onPressed: () => _leaveMini(open: false),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  hidden
                      ? 'sagitt.puppy is running.'
                      : task?.title ?? 'No task right now.',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
                ),
              ),
            ),
            if (left != null && !hidden)
              Text(
                _formatTaskCountdown(left),
                style: TextStyle(
                  fontFamily: _mono,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: _accent,
                ),
              ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => _count(leaked: true),
                    child: Text('Leaked ${data.leakedCount}'),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: _count,
                    child: Text('Cock Mind ${data.cockMindCount}'),
                  ),
                ),
                const SizedBox(width: 6),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Marks a course module done (adds its XP) or not done (takes it back).
void _toggleModuleDone(
  LocalAppData data,
  AcademyCourse course,
  AcademyModule module,
  ValueChanged<LocalAppData> onSave,
  ValueChanged<String> onNotify,
) {
  final done = !module.done;
  final updated = course.copyWith(
    modules: [
      for (final item in course.modules)
        item.id == module.id ? item.copyWith(done: done) : item,
    ],
  );
  onSave(
    data.copyWith(
      xp: math.max(0, data.xp + (done ? module.xp : -module.xp)),
      academyCourses: [
        for (final item in data.academyCourses)
          item.id == course.id ? updated : item,
      ],
    ),
  );
  if (done && module.xp > 0) onNotify('Module done · +${module.xp} XP');
}

/// Copies a course cover into app storage. [value] is a path relative to the
/// imported JSON file, an absolute path, or a data: URI.
Future<String> _importCourseImage(
  Object? value,
  String? jsonPath,
  String courseId,
) async {
  if (value is! String || value.trim().isEmpty || kIsWeb) return '';
  try {
    List<int>? bytes;
    var ext = '.webp';
    if (value.startsWith('data:')) {
      final comma = value.indexOf(',');
      final mime = value.substring(5, value.indexOf(';'));
      ext = '.${mime.split('/').last}';
      bytes = base64Decode(value.substring(comma + 1));
    } else {
      var source = File(value);
      if (!source.isAbsolute && jsonPath != null) {
        source = File(
          '${File(jsonPath).parent.path}${Platform.pathSeparator}$value',
        );
      }
      if (!await source.exists()) return '';
      final dot = source.path.lastIndexOf('.');
      if (dot > 0) ext = source.path.substring(dot);
      bytes = await source.readAsBytes();
    }
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}courses');
    await dir.create(recursive: true);
    final target = File('${dir.path}${Platform.pathSeparator}$courseId$ext');
    await target.writeAsBytes(bytes);
    return target.path;
  } catch (_) {
    return '';
  }
}

// ---------------------------------------------------------------------------
// Course list: compact tiles; the full course opens on its own page.

class _CourseGrid extends StatelessWidget {
  const _CourseGrid({
    required this.courses,
    required this.onSave,
    required this.onNotify,
  });

  final List<AcademyCourse> courses;
  final ValueChanged<LocalAppData> onSave;
  final ValueChanged<String> onNotify;

  @override
  Widget build(BuildContext context) => _TileGrid(
    minItemWidth: 300,
    maxColumns: 4,
    height: (width) => width * 9 / 16 + 200,
    children: [
      for (final course in courses)
        _CourseTile(
          course: course,
          onOpen: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => Theme(
                data: _buildTheme(_accent),
                child: _CoursePage(
                  courseId: course.id,
                  onSave: onSave,
                  onNotify: onNotify,
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

/// The course cover, or an accent placeholder when there is none.
Widget _courseCover(AcademyCourse course, {double radius = 0}) {
  final hasImage =
      course.image.isNotEmpty && !kIsWeb && File(course.image).existsSync();
  return ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: hasImage
        ? Image.file(
            File(course.image),
            fit: BoxFit.cover,
            cacheWidth: 900,
            errorBuilder: (_, _, _) => _coverPlaceholder(),
          )
        : _coverPlaceholder(),
  );
}

Widget _coverPlaceholder() => DecoratedBox(
  decoration: BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [_accent.withValues(alpha: .45), const Color(0xFF16131F)],
    ),
  ),
  child: Center(child: Icon(Icons.school_rounded, size: 44, color: _pink)),
);

class _CourseTile extends StatelessWidget {
  const _CourseTile({required this.course, required this.onOpen});

  final AcademyCourse course;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final done = course.modules.where((m) => m.done).length;
    final total = course.modules.length;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onOpen,
        borderRadius: _radius,
        child: Ink(
          decoration: _glassBox(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: _courseCover(course, radius: 20),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        course.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Expanded(
                        child: Text(
                          course.description,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: _muted, height: 1.4),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (total > 0) ...[
                        _SegBar(value: done / total),
                        const SizedBox(height: 6),
                      ],
                      Text(
                        total == 0
                            ? 'No modules yet'
                            : done == total
                            ? 'Completed · $total modules'
                            : '$done / $total modules done',
                        style: TextStyle(
                          color: done == total && total > 0 ? _pink : _muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CoursePage extends StatefulWidget {
  const _CoursePage({
    required this.courseId,
    required this.onSave,
    required this.onNotify,
  });

  final String courseId;
  final ValueChanged<LocalAppData> onSave;
  final ValueChanged<String> onNotify;

  @override
  State<_CoursePage> createState() => _CoursePageState();
}

class _CoursePageState extends State<_CoursePage> {
  late LocalAppData _data = _readData();

  /// Saves and redraws this page right away (it sits above the shell).
  void _save(LocalAppData next) {
    widget.onSave(next);
    setState(() => _data = next);
  }

  @override
  Widget build(BuildContext context) {
    final course = _data.academyCourses
        .where((item) => item.id == widget.courseId)
        .firstOrNull;
    if (course == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).maybePop();
      });
      return const Scaffold(backgroundColor: _bg);
    }
    final done = course.modules.where((m) => m.done).length;
    final total = course.modules.length;
    final xpTotal = course.modules.fold<int>(0, (sum, m) => sum + m.xp);
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(
          children: [
            _WindowDragArea(
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  Expanded(
                    child: Text(
                      course.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Course actions',
                    onSelected: (action) {
                      if (action == 'edit') {
                        _showAcademyCourseEditor(
                          context,
                          data: _data,
                          onSave: _save,
                          existing: course,
                        );
                      } else if (action == 'add_module') {
                        _showAcademyModuleEditor(
                          context,
                          data: _data,
                          course: course,
                          onSave: _save,
                        );
                      } else if (action == 'delete') {
                        _deleteAcademyCourse(
                          context,
                          data: _data,
                          course: course,
                          onSave: _save,
                        );
                      }
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit course')),
                      PopupMenuItem(
                        value: 'add_module',
                        child: Text('Add module'),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete course'),
                      ),
                    ],
                  ),
                  if (_desktopWindow) const _WindowControls(),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 860),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AspectRatio(
                            aspectRatio: 21 / 9,
                            child: _courseCover(course, radius: 20),
                          ),
                          const SizedBox(height: 18),
                          Text(
                            course.title,
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          if (course.description.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              course.description,
                              style: const TextStyle(height: 1.5),
                            ),
                          ],
                          const SizedBox(height: 16),
                          if (total > 0) ...[
                            _SegBar(value: done / total, height: 12),
                            const SizedBox(height: 8),
                          ],
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _Tag(label: '$done / $total modules done'),
                              if (xpTotal > 0) _Tag(label: '$xpTotal XP total'),
                            ],
                          ),
                          const SizedBox(height: 18),
                          for (final module in course.modules)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: _Surface(
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    IconButton(
                                      tooltip: module.done
                                          ? 'Mark not done'
                                          : 'Mark done',
                                      onPressed: () => _toggleModuleDone(
                                        _data,
                                        course,
                                        module,
                                        _save,
                                        widget.onNotify,
                                      ),
                                      icon: Icon(
                                        module.done
                                            ? Icons.check_circle_rounded
                                            : Icons
                                                  .radio_button_unchecked_rounded,
                                        color: module.done ? _pink : _muted,
                                        size: 28,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            module.title,
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w800,
                                              color: module.done
                                                  ? _muted
                                                  : _ink,
                                            ),
                                          ),
                                          if (module.xp > 0)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                top: 2,
                                              ),
                                              child: Text(
                                                '${module.xp} XP',
                                                style: TextStyle(
                                                  color: _pink,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                          if (module.description.isNotEmpty)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                top: 8,
                                              ),
                                              child: Text(
                                                module.description,
                                                style: const TextStyle(
                                                  color: _muted,
                                                  height: 1.5,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    PopupMenuButton<String>(
                                      tooltip: 'Module actions',
                                      onSelected: (action) {
                                        if (action == 'edit') {
                                          _showAcademyModuleEditor(
                                            context,
                                            data: _data,
                                            course: course,
                                            onSave: _save,
                                            existing: module,
                                          );
                                        } else if (action == 'delete') {
                                          _deleteAcademyModule(
                                            context,
                                            data: _data,
                                            course: course,
                                            module: module,
                                            onSave: _save,
                                          );
                                        }
                                      },
                                      itemBuilder: (context) => const [
                                        PopupMenuItem(
                                          value: 'edit',
                                          child: Text('Edit module'),
                                        ),
                                        PopupMenuItem(
                                          value: 'delete',
                                          child: Text('Delete module'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          OutlinedButton.icon(
                            onPressed: () => _showAcademyModuleEditor(
                              context,
                              data: _data,
                              course: course,
                              onSave: _save,
                            ),
                            icon: const Icon(Icons.add),
                            label: const Text('Add module'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
