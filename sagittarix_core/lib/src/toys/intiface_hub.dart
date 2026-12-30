import 'dart:async';
import 'dart:convert';
import 'dart:io' show WebSocket;
import 'dart:math' as math;

import 'toy_hub.dart';

// Devices via Intiface Central (Buttplug protocol v3 over WebSocket).
// Optional and off by default. Every pause, finish, exit, disconnect and
// app quit stops all devices.

class IntifaceDevice {
  const IntifaceDevice({
    required this.index,
    required this.name,
    required this.vibrators,
  });

  final int index;
  final String name;

  /// Indexes of the device's vibrate actuators.
  final List<int> vibrators;
}

/// The key of a device's motor settings in [ToySettings.toyPrefs].
String intifaceMotorKey(IntifaceDevice device) => 'intiface:${device.name}';

class IntifaceHub extends ToyHub {
  IntifaceHub(super.host);

  @override
  String get label => 'Intiface Central';

  @override
  List<ToyInfo> get toys => [
    for (final device in devices.values)
      ToyInfo(
        device.name,
        device.vibrators.isEmpty
            ? 'no vibrator'
            : '${device.vibrators.length} motor(s)',
      ),
  ];

  WebSocket? _socket;
  Timer? _ping;
  int _id = 1;
  @override
  String status = 'Disconnected';
  @override
  String? error;
  @override
  bool scanning = false;
  double level = 0;
  final devices = <int, IntifaceDevice>{};

  @override
  bool get connected => _socket != null;

  @override
  Future<void> connect(String url) async {
    if (connected) return;
    error = null;
    status = 'Connecting…';
    notifyListeners();
    try {
      final socket = await WebSocket.connect(url)
          .timeout(const Duration(seconds: 5));
      _socket = socket;
      socket.listen(
        _onMessage,
        onDone: _onClosed,
        onError: (Object _) => _onClosed(),
        cancelOnError: true,
      );
      _send('RequestServerInfo', {
        'ClientName': host.clientName,
        'MessageVersion': 3,
      });
      _send('RequestDeviceList', {});
      status = 'Connected';
    } catch (e) {
      _socket = null;
      status = 'Could not connect';
      error = 'Is Intiface Central running with its server started? ($e)';
    }
    notifyListeners();
  }

  void _send(String type, Map<String, Object?> body) {
    final socket = _socket;
    if (socket == null) return;
    socket.add(
      jsonEncode([
        {
          type: {...body, 'Id': _id++},
        },
      ]),
    );
  }

  void _onMessage(dynamic raw) {
    try {
      for (final message in jsonDecode(raw as String) as List) {
        final map = Map<String, dynamic>.from(message as Map);
        final type = map.keys.first;
        final body = Map<String, dynamic>.from(map[type] as Map);
        switch (type) {
          case 'ServerInfo':
            final ping = (body['MaxPingTime'] as num?)?.toInt() ?? 0;
            _ping?.cancel();
            if (ping > 0) {
              _ping = Timer.periodic(
                Duration(milliseconds: math.max(200, ping ~/ 2)),
                (_) => _send('Ping', {}),
              );
            }
            status = 'Connected to ${body['ServerName'] ?? 'Intiface'}';
          case 'DeviceList':
            for (final device in (body['Devices'] as List? ?? const [])) {
              _addDevice(Map<String, dynamic>.from(device as Map));
            }
          case 'DeviceAdded':
            _addDevice(body);
          case 'DeviceRemoved':
            devices.remove((body['DeviceIndex'] as num).toInt());
          case 'ScanningFinished':
            scanning = false;
          case 'Error':
            error = body['ErrorMessage'] as String?;
        }
      }
    } catch (_) {
      // Ignore malformed server messages.
    }
    notifyListeners();
  }

  void _addDevice(Map<String, dynamic> device) {
    final messages = Map<String, dynamic>.from(
      device['DeviceMessages'] as Map? ?? const {},
    );
    final scalars = (messages['ScalarCmd'] as List?) ?? const [];
    final vibrators = <int>[
      for (var i = 0; i < scalars.length; i++)
        if ((scalars[i] as Map)['ActuatorType'] == 'Vibrate') i,
    ];
    final index = (device['DeviceIndex'] as num).toInt();
    devices[index] = IntifaceDevice(
      index: index,
      name: device['DeviceName'] as String? ?? 'Device $index',
      vibrators: vibrators,
    );
  }

  @override
  void scan() {
    if (!connected) return;
    scanning = true;
    _send('StartScanning', {});
    notifyListeners();
    Future<void>.delayed(const Duration(seconds: 10), () {
      if (connected && scanning) _send('StopScanning', {});
      scanning = false;
      notifyListeners();
    });
  }

  /// The next command uses the changed motor settings.
  void motorPrefsChanged() => level = -1;

  /// Runs one motor briefly at the global limit.
  void testMotor(IntifaceDevice device, int motor) {
    final settings = host.settings();
    final cap = settings.devicesEnabled ? settings.deviceMaxPower / 100 : 0.0;
    if (host.stopped() || !connected || cap <= 0) return;
    level = -1;
    void set(double scalar) => _send('ScalarCmd', {
      'DeviceIndex': device.index,
      'Scalars': [
        {
          'Index': device.vibrators[motor],
          'Scalar': scalar,
          'ActuatorType': 'Vibrate',
        },
      ],
    });
    set(cap);
    Future<void>.delayed(const Duration(seconds: 2), () => set(0));
  }

  /// Sets every vibrator to [value] (0–1). Callers pass a capped value.
  @override
  void vibrate(double value) {
    if (host.stopped()) return;
    final next = value.clamp(0.0, 1.0);
    if (!connected || next == level) return;
    level = next;
    final settings = host.settings();
    for (final device in devices.values) {
      if (device.vibrators.isEmpty) continue;
      final prefs = settings.prefsFor(intifaceMotorKey(device));
      _send('ScalarCmd', {
        'DeviceIndex': device.index,
        'Scalars': [
          for (final (i, index) in device.vibrators.indexed)
            {
              'Index': index,
              'Scalar': next * prefs.powerOfMotor(i) / 100,
              'ActuatorType': 'Vibrate',
            },
        ],
      });
    }
    notifyListeners();
  }

  @override
  void stopAll() {
    level = 0;
    _send('StopAllDevices', {});
    notifyListeners();
  }

  @override
  Future<void> disconnect() async {
    stopAll();
    _ping?.cancel();
    final socket = _socket;
    _socket = null;
    devices.clear();
    status = 'Disconnected';
    notifyListeners();
    await socket?.close();
  }

  void _onClosed() {
    _socket = null;
    _ping?.cancel();
    devices.clear();
    level = 0;
    scanning = false;
    status = 'Disconnected';
    notifyListeners();
  }
}
