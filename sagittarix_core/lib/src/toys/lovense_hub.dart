import 'dart:async';
import 'dart:convert';
import 'dart:io' show ContentType, HttpClient;
import 'dart:math' as math;

import 'toy_hub.dart';

/// How long one Lovense command runs. Commands are renewed while a screen
/// keeps driving the toy, so it stops by itself if the app dies or the
/// network drops.
const _lovenseCommandSeconds = 3;
const _lovenseRenewAfter = Duration(milliseconds: 800);

// ---- Lovense: per-toy settings, connection and management panel ------------
//
// Talks to Lovense Remote's local API (Game Mode). Lovense's built-in presets
// and uploaded patterns are not used: they run on the toy, outside the power
// limits and the auto-expiring commands this app relies on.

/// This device's choices for one toy. Never synced between devices.
class LovenseToyPrefs {
  const LovenseToyPrefs({
    this.enabled = true,
    this.maxPower = 100,
    this.name = '',
    this.disabledFunctions = const {},
    this.motorMode = '',
    this.motorPower = const [],
  });

  final bool enabled;

  /// Limit for this toy in percent, on top of the global limit.
  final int maxPower;

  /// Own name; empty uses the name from Lovense Remote.
  final String name;
  final Set<String> disabledFunctions;

  /// 'split' or 'joint'; empty follows what Lovense Remote reports.
  final String motorMode;

  /// Share of the level for each motor, in percent.
  final List<int> motorPower;

  int powerOfMotor(int index) =>
      index < motorPower.length ? motorPower[index] : 100;

  List<int> withMotorPower(int index, int value, int motors) => [
    for (var i = 0; i < motors; i++) i == index ? value : powerOfMotor(i),
  ];

  factory LovenseToyPrefs.fromJson(Map<String, dynamic> json) =>
      LovenseToyPrefs(
        enabled: json['enabled'] as bool? ?? true,
        maxPower: ((json['max_power'] as num?)?.toInt() ?? 100).clamp(10, 100),
        name: json['name'] as String? ?? '',
        disabledFunctions: {
          for (final item in json['disabled_functions'] as List? ?? const [])
            '$item',
        },
        motorMode: json['motor_mode'] as String? ?? '',
        motorPower: [
          for (final item in json['motor_power'] as List? ?? const [])
            (item as num).toInt().clamp(0, 100),
        ],
      );

  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'max_power': maxPower,
    'name': name,
    'disabled_functions': disabledFunctions.toList(),
    'motor_mode': motorMode,
    'motor_power': motorPower,
  };

  LovenseToyPrefs copyWith({
    bool? enabled,
    int? maxPower,
    String? name,
    Set<String>? disabledFunctions,
    String? motorMode,
    List<int>? motorPower,
  }) => LovenseToyPrefs(
    enabled: enabled ?? this.enabled,
    maxPower: maxPower ?? this.maxPower,
    name: name ?? this.name,
    disabledFunctions: disabledFunctions ?? this.disabledFunctions,
    motorMode: motorMode ?? this.motorMode,
    motorPower: motorPower ?? this.motorPower,
  );
}

Map<String, LovenseToyPrefs> decodeLovenseToyPrefs(Object? value) => {
  if (value is Map)
    for (final entry in value.entries)
      if (entry.value is Map)
        '${entry.key}': LovenseToyPrefs.fromJson(
          Map<String, dynamic>.from(entry.value as Map),
        ),
};

/// A pattern drawn by the user: one level (0–100) per step.
class CustomToyPattern {
  const CustomToyPattern({
    required this.id,
    required this.name,
    required this.stepMs,
    required this.levels,
  });

  final String id;
  final String name;
  final int stepMs;
  final List<int> levels;

  /// Level 0–1 at [t] seconds; [speed] 0.5–2.
  double at(double t, double speed) {
    if (levels.isEmpty) return 0;
    final step = (t * speed * 1000 / stepMs).floor() % levels.length;
    return levels[step] / 100;
  }

  factory CustomToyPattern.fromJson(Map<String, dynamic> json) =>
      CustomToyPattern(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? 'Pattern',
        stepMs: ((json['step_ms'] as num?)?.toInt() ?? 400).clamp(100, 2000),
        levels: [
          for (final item in json['levels'] as List? ?? const [])
            ((item as num).toInt()).clamp(0, 100),
        ],
      );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'step_ms': stepMs,
    'levels': levels,
  };
}

class LovenseToy {
  const LovenseToy(
    this._hub, {
    required this.id,
    required this.model,
    required this.nickName,
    required this.version,
    required this.battery,
    required this.online,
    required this.functions,
    required this.reportedMotors,
  });

  final LovenseHub _hub;
  final String id;
  final String model;
  final String nickName;
  final String version;
  final int? battery;
  final bool online;
  final List<String> functions;

  /// Separate vibration motors named by Lovense Remote (0 when it names
  /// only a plain "Vibrate").
  final int reportedMotors;

  bool get mayHaveTwoMotors =>
      reportedMotors >= 2 || _dualMotorModels.any(model.toLowerCase().contains);

  bool get splitMotors {
    if (_hub.motorsRejected(id)) return false;
    final mode = prefs.motorMode;
    return mode == 'split' || (mode.isEmpty && reportedMotors >= 2);
  }

  /// Read on every use, so a changed setting applies at once.
  LovenseToyPrefs get prefs => _hub.host.settings().prefsFor(id);

  String get displayName => prefs.name.isNotEmpty
      ? prefs.name
      : nickName.isNotEmpty
      ? nickName
      : model;
}

/// Models known to have two vibration motors. The local API does not
/// document per-motor commands, so these only offer a guided test.
const _dualMotorModels = ['edge', 'dolce', 'quake', 'gemini'];

/// Battery level (percent) from which a toy counts as low.
const lovenseLowBattery = 15;
const _lovenseRetryEvery = Duration(seconds: 15);

const _lovenseFunctionNames = {
  'vibrate': 'Vibrate',
  'rotate': 'Rotate',
  'pump': 'Pump',
  'thrusting': 'Thrusting',
  'fingering': 'Fingering',
  'suction': 'Suction',
  'depth': 'Depth',
  'oscillate': 'Oscillate',
};

const _lovenseErrors = {
  400: 'Lovense Remote did not accept the command.',
  401: 'Lovense Remote cannot find this toy.',
  402: 'The toy is not connected to Lovense Remote.',
  403: 'This toy does not support that function.',
  404: 'Lovense Remote rejected a command setting.',
  500: 'Game Mode is switched off in Lovense Remote.',
  506: 'Lovense Remote reported an error. Restart it.',
};

/// Lovense Remote "Game Mode" (phone or PC app) over the local network.
class LovenseHub extends ToyHub {
  LovenseHub(super.host);

  final _toyMap = <String, Map<String, dynamic>>{};
  final _lowBatteryWarned = <String>{};
  final _motorRejected = <String>{};
  String? _base;
  String _address = '';
  bool _wanted = false;
  bool _connecting = false;
  bool _connected = false;
  String _status = 'Disconnected';
  String? _error;
  String remoteApp = '';
  double _level = -1;
  DateTime _lastCommandAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _busy = false;
  List<Map<String, Object?>> _outbox = const [];
  Timer? _refresh;
  Timer? _retry;

  @override
  String get label => 'Lovense Remote';
  @override
  bool get connected => _connected;
  @override
  String get status => _status;
  @override
  String? get error => _error;
  @override
  bool get scanning => false;

  List<LovenseToy> get lovenseToys => [
    for (final entry in _toyMap.entries)
      LovenseToy(
        this,
        id: '${entry.value['id'] ?? entry.key}',
        model: '${entry.value['name'] ?? 'Toy'}',
        nickName: '${entry.value['nickName'] ?? ''}',
        version: '${entry.value['version'] ?? ''}',
        battery: int.tryParse('${entry.value['battery']}'),
        online: '${entry.value['status']}' == '1',
        functions: _functions(entry.value),
        reportedMotors: _reportedMotors(entry.value),
      ),
  ];

  @override
  List<ToyInfo> get toys => [
    for (final toy in lovenseToys)
      ToyInfo(
        toy.displayName,
        [
          if (toy.battery != null) 'battery ${toy.battery}%',
          if (!toy.online) 'not connected',
          if (!toy.prefs.enabled) 'off',
          toy.functions.join(', '),
        ].join(' · '),
      ),
  ];

  bool motorsRejected(String id) => _motorRejected.contains(id);

  /// Highest numbered vibration motor in the toy's function lists.
  static int _reportedMotors(Map<String, dynamic> toy) {
    var motors = 0;
    void scan(Object? names, RegExp pattern) {
      if (names is! List) return;
      for (final name in names) {
        final number = pattern.firstMatch('$name')?.group(1);
        motors = math.max(motors, int.tryParse(number ?? '') ?? 0);
      }
    }

    scan(
      toy['fullFunctionNames'],
      RegExp(r'^vibrate(\d+)$', caseSensitive: false),
    );
    scan(toy['shortFunctionNames'], RegExp(r'^v(\d+)$', caseSensitive: false));
    return motors;
  }

  /// Functions a toy supports, in Lovense's spelling.
  static List<String> _functions(Map<String, dynamic> toy) {
    final full = toy['fullFunctionNames'];
    final names = <String>{
      if (full is List)
        for (final item in full)
          ?_lovenseFunctionNames['$item'.toLowerCase().replaceAll(
            RegExp(r'\d+$'),
            '',
          )],
    };
    if (names.isNotEmpty) return names.toList();
    final model = '${toy['name']}'.toLowerCase();
    return [
      'Vibrate',
      if (model.contains('nora')) 'Rotate',
      if (model.contains('max')) 'Pump',
    ];
  }

  /// Candidate base URLs for what the user typed (IP, IP:port or URL).
  static List<String> _bases(String address) {
    var text = address.trim();
    if (text.startsWith('http')) return [text.replaceAll(RegExp(r'/+$'), '')];
    if (text.isEmpty) text = '127.0.0.1';
    final parts = text.split(':');
    final ip = parts.first;
    final port = parts.length > 1 ? int.tryParse(parts[1]) : null;
    final dashed = '${ip.replaceAll('.', '-')}.lovense.club';
    return [
      if (port != null) ...['https://$dashed:$port', 'http://$ip:$port'],
      'https://$dashed:30010',
      'http://$ip:20010',
    ];
  }

  Future<Map<String, dynamic>> _post(
    String base,
    Map<String, Object?> body,
  ) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final request = await client.postUrl(Uri.parse('$base/command'));
      request.headers
        ..contentType = ContentType.json
        ..set('X-platform', host.clientName);
      request.write(jsonEncode(body));
      final response = await request.close().timeout(
        const Duration(seconds: 6),
      );
      final text = await response.transform(utf8.decoder).join();
      return jsonDecode(text) as Map<String, dynamic>;
    } finally {
      client.close();
    }
  }

  bool get _autoReconnect {
    final data = host.settings();
    return _wanted &&
        data.lovenseAutoConnect &&
        data.devicesEnabled &&
        data.deviceBackend == 'lovense';
  }

  void _scheduleRetry() {
    _retry?.cancel();
    _retry = null;
    if (!_autoReconnect) return;
    _retry = Timer(_lovenseRetryEvery, () {
      if (!_connected && !_connecting) connect(_address);
    });
  }

  /// Applies a change of the auto-connect setting.
  void autoConnectChanged() {
    if (_connected) return;
    if (_autoReconnect) {
      _scheduleRetry();
    } else {
      _retry?.cancel();
      _retry = null;
    }
  }

  @override
  Future<void> connect(String address) async {
    _wanted = true;
    _address = address;
    _motorRejected.clear();
    _connecting = true;
    _error = null;
    _status = 'Connecting…';
    notifyListeners();
    Object? lastError;
    for (final base in _bases(address)) {
      try {
        final reply = await _post(base, {'command': 'GetToys'});
        if (reply['code'] != 200) {
          lastError = 'Lovense replied with code ${reply['code']}';
          continue;
        }
        _base = base;
        _connected = true;
        _connecting = false;
        _level = -1;
        _retry?.cancel();
        _retry = null;
        _readToys(reply);
        _status = 'Connected to Lovense Remote';
        _refresh?.cancel();
        _refresh = Timer.periodic(const Duration(seconds: 30), (_) => scan());
        notifyListeners();
        return;
      } catch (error) {
        lastError = error;
      }
    }
    _connecting = false;
    _connected = false;
    _status = 'Could not connect';
    _error =
        'Open Lovense Remote → Discover → Game Mode, turn on "Enable LAN" and '
        'enter the Local IP shown there. ($lastError)';
    _scheduleRetry();
    notifyListeners();
  }

  void _readToys(Map<String, dynamic> reply) {
    final data = reply['data'];
    if (data is! Map) return;
    remoteApp = [
      if (data['appType'] != null) '${data['appType']}',
      if (data['platform'] != null) '${data['platform']}',
    ].join(' · ');
    var raw = data['toys'];
    if (raw is String) raw = raw.isEmpty ? const {} : jsonDecode(raw);
    _toyMap.clear();
    if (raw is Map) {
      for (final entry in raw.entries) {
        _toyMap['${entry.key}'] = Map<String, dynamic>.from(entry.value as Map);
      }
    }
    _warnLowBattery();
  }

  void _warnLowBattery() {
    for (final toy in lovenseToys) {
      final battery = toy.battery;
      if (battery == null || battery < 0) continue;
      if (battery > lovenseLowBattery + 10) _lowBatteryWarned.remove(toy.id);
      if (!toy.online ||
          battery > lovenseLowBattery ||
          host.quiet() ||
          !_lowBatteryWarned.add(toy.id)) {
        continue;
      }
      host.notify('Toy battery is low: $battery%');
    }
  }

  @override
  void scan() {
    final base = _base;
    if (!_connected || base == null) return;
    _post(base, {'command': 'GetToys'})
        .then((reply) {
          _readToys(reply);
          notifyListeners();
        })
        .catchError((Object error) => _lost(error));
  }

  void _lost(Object error) {
    if (!_connected) return;
    _connected = false;
    _refresh?.cancel();
    _outbox = const [];
    _status = 'Disconnected';
    _error = 'Lost the connection to Lovense Remote ($error).';
    _level = -1;
    _scheduleRetry();
    notifyListeners();
  }

  void _noteReply(Map<String, dynamic> reply) {
    final code = (reply['code'] as num?)?.toInt() ?? 200;
    final next = code == 200
        ? null
        : _lovenseErrors[code] ?? 'Lovense Remote replied with code $code.';
    if (next == _error) return;
    _error = next;
    notifyListeners();
  }

  /// Falls back to joint vibration when the app refuses motor commands.
  void _noteMotorRefusal(
    Map<String, Object?> command,
    Map<String, dynamic> reply,
  ) {
    final code = (reply['code'] as num?)?.toInt();
    if (!const {400, 403, 404}.contains(code)) return;
    if (!RegExp(r'Vibrate\d').hasMatch('${command['action']}')) return;
    final toy = command['toy'];
    _motorRejected.addAll(
      toy is String
          ? [toy]
          : lovenseToys.where((t) => t.splitMotors).map((t) => t.id),
    );
    _level = -1;
    _error =
        'Lovense Remote refused separate motor commands, so both motors '
        'now run together.';
    notifyListeners();
  }

  /// Replaces whatever has not been sent yet, so only the newest state is
  /// ever on its way and a stop can never arrive before an older "on".
  void _queue(List<Map<String, Object?>> commands) {
    _outbox = commands;
    _pump();
  }

  void _pump() {
    final base = _base;
    if (_busy || _outbox.isEmpty || !_connected || base == null) return;
    final next = _outbox.first;
    _outbox = _outbox.sublist(1);
    _busy = true;
    _post(base, next)
        .then((reply) {
          _noteReply(reply);
          _noteMotorRefusal(next, reply);
        })
        .catchError((Object error) => _lost(error))
        .whenComplete(() {
          _busy = false;
          _pump();
        });
  }

  static Map<String, Object?> _function(
    String action,
    int seconds, [
    String? toy,
  ]) => {
    'command': 'Function',
    'action': action,
    'timeSec': seconds,
    'toy': ?toy,
    'apiVer': 1,
  };

  static String _action(Iterable<String> functions, int level) => [
    for (final f in functions)
      const {'Pump', 'Depth'}.contains(f)
          ? '$f:${(level / 20 * 3).round()}'
          : '$f:$level',
  ].join(',');

  static String _toyAction(
    LovenseToy toy,
    Iterable<String> functions,
    int level,
  ) {
    final split = toy.splitMotors;
    final prefs = toy.prefs;
    return [
      for (final f in functions)
        if (f == 'Vibrate' && split)
          [
            for (var i = 0; i < math.max(2, toy.reportedMotors); i++)
              'Vibrate${i + 1}:${level * prefs.powerOfMotor(i) ~/ 100}',
          ].join(',')
        else
          _action([f], level),
    ].join(',');
  }

  /// Commands for [level] (0–20) under each toy's own settings. One shared
  /// command when every toy gets the same thing.
  List<Map<String, Object?>> _commandsFor(int level) {
    final online = lovenseToys.where((toy) => toy.online).toList();
    if (online.isEmpty) {
      return [_function('Vibrate:$level', _lovenseCommandSeconds)];
    }
    final actions = <String, String>{};
    for (final toy in online) {
      final prefs = toy.prefs;
      if (!prefs.enabled) continue;
      final functions = toy.functions.where(
        (f) => !prefs.disabledFunctions.contains(f),
      );
      if (functions.isEmpty) continue;
      final limit = (prefs.maxPower * 20 / 100).floor();
      actions[toy.id] = _toyAction(toy, functions, math.min(level, limit));
    }
    if (actions.length == online.length && actions.values.toSet().length == 1) {
      return [_function(actions.values.first, _lovenseCommandSeconds)];
    }
    return [
      for (final entry in actions.entries)
        _function(entry.value, _lovenseCommandSeconds, entry.key),
    ];
  }

  @override
  void vibrate(double value) {
    if (host.stopped()) return;
    final level = (value.clamp(0.0, 1.0) * 20).round();
    final now = DateTime.now();
    final renew =
        level > 0 && now.difference(_lastCommandAt) >= _lovenseRenewAfter;
    if (!_connected || (level == _level && !renew)) return;
    _level = level.toDouble();
    _lastCommandAt = now;
    _queue(level == 0 ? [_function('Stop', 0)] : _commandsFor(level));
    notifyListeners();
  }

  /// Runs one toy briefly at its limit, or only [function] of it.
  void testToy(LovenseToy toy, {String? function}) {
    if (host.stopped() || !_connected) return;
    final prefs = toy.prefs;
    final power = math.min(host.settings().deviceMaxPower, prefs.maxPower);
    final functions = function != null
        ? [function]
        : toy.functions.where((f) => !prefs.disabledFunctions.contains(f));
    if (functions.isEmpty) return;
    _level = -1;
    _queue([
      _function(
        _toyAction(toy, functions, (power * 20 / 100).floor()),
        2,
        toy.id,
      ),
    ]);
  }

  /// Runs one numbered motor briefly, to see whether it moves alone.
  void testMotor(LovenseToy toy, int motor) {
    if (host.stopped() || !_connected) return;
    final power = math.min(host.settings().deviceMaxPower, toy.prefs.maxPower);
    _level = -1;
    _queue([
      _function('Vibrate$motor:${(power * 20 / 100).floor()}', 2, toy.id),
    ]);
  }

  /// A toy's settings changed: stop it and let the next command use them.
  void toyPrefsChanged(String id) {
    if (!_connected) return;
    final running = _level > 0;
    _level = -1;
    if (running) _queue([_function('Stop', 0, id)]);
    notifyListeners();
  }

  @override
  void stopAll() {
    _level = 0;
    _queue([_function('Stop', 0)]);
    notifyListeners();
  }

  @override
  Future<void> disconnect() async {
    _wanted = false;
    _retry?.cancel();
    _retry = null;
    if (_connected) stopAll();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    _refresh?.cancel();
    _connected = false;
    _base = null;
    _toyMap.clear();
    _status = 'Disconnected';
    _error = null;
    notifyListeners();
  }
}
