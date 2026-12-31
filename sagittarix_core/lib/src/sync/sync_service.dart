import 'dart:async';
import 'dart:convert';
import 'dart:io' hide BytesBuilder;
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart'
    show SecretBoxAuthenticationError;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter/services.dart' show PlatformException;

import '../dom/dom_commands.dart';
import '../dom/dom_inbox.dart';
import '../store/android_shared_bridge.dart';
import '../store/sagittarix_store.dart';
import 'lan_sync.dart';

/// Device-to-device sync for one app: the client that pulls, merges and
/// pushes, and on a desktop the hub other devices sync with.
class SyncService extends ChangeNotifier {
  SyncService({
    required this.rules,
    required this.prefsKey,
    required this.port,
    required this.discoveryPort,
    required this.discoveryTag,
    this.legacyDiscoveryTags = const [],
    required this.appId,
    required this.canHost,
    required this.readState,
  });

  /// How this app's state merges.
  final SyncRules rules;

  /// Where the sync settings live in the app's Sagittarix component.
  final String prefsKey;

  /// TCP port of the hub and UDP port of its discovery.
  final int port;
  final int discoveryPort;

  /// Prefix of the discovery datagrams: a probe is `'<tag>?'` and an answer
  /// `'<tag>!'`, so each app only finds its own hubs.
  final String discoveryTag;

  /// Older tags this app used to announce. [discover] still asks for them so
  /// hubs on older versions are found; this hub answers only [discoveryTag].
  final List<String> legacyDiscoveryTags;

  /// Name the hub reports at /hello.
  final String appId;

  /// Whether this device may run a hub (a desktop window).
  final bool canHost;

  /// The synced part of the app's current state.
  final Map<String, dynamic> Function() readState;

  SagittarixComponent? _prefs;
  String deviceId = '';
  String deviceName = '';
  int revision = 0;
  DateTime modifiedAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool hubEnabled = false;
  bool autoSync = true;
  final remotes = <SyncRemoteInfo>[];
  final paired = <PairedDevice>[];

  /// Applies a merged synced state to the running app (set by the shell).
  Future<bool> Function(Map<String, dynamic> state) apply = (_) async => false;

  /// What a paired Dom sees at /status (`SubStatus.toJson()`), set by the
  /// shell of a sub app. Null: this app has no Dom side.
  Map<String, Object?> Function()? readSubStatus;

  /// Runs the Dom's orders (/command) and lists what they pick from
  /// (/catalog). Null: the Dom can only look.
  DomInbox? domInbox;

  /// The picture the sub attached as proof (`HistoryEntry.proofId`), for
  /// the Dom's /proof. Null when the app keeps no proofs.
  Future<List<int>?> Function(String proofId)? readProof;

  /// The sub lets their Dom in: the hub then also runs on a phone while the
  /// app is open, so the Dom can reach it.
  bool domAccess = false;

  /// Whether the open pairing code is for a Dom.
  bool pairingForDom = false;

  Iterable<PairedDevice> get pairedDoms => paired.where((d) => d.isDom);

  Iterable<PairedDevice> get pairedSyncDevices => paired.where((d) => !d.isDom);

  /// Whether the hub should be running on this device.
  bool get wantsHub =>
      (canHost && hubEnabled) || (domAccess && readSubStatus != null);

  String? _lastSyncedJson;
  bool _applyingRemote = false;
  bool syncing = false;
  Timer? _debounce;
  Timer? _periodic;

  HttpServer? _server;
  RawDatagramSocket? _discovery;
  String? hubError;
  String? pairingCode;
  DateTime? pairingUntil;
  int _pairingFailures = 0;
  final pairedEvents = StreamController<PairedDevice>.broadcast();

  bool get hubRunning => _server != null;

  void load(SagittarixComponent prefs, Map<String, dynamic> state) {
    _prefs = prefs;
    try {
      final raw = prefs.getString(prefsKey);
      final json = raw == null
          ? const <String, dynamic>{}
          : jsonDecode(raw) as Map<String, dynamic>;
      deviceId = json['device_id'] as String? ?? '';
      deviceName = json['device_name'] as String? ?? '';
      revision = (json['revision'] as num?)?.toInt() ?? 0;
      modifiedAt =
          DateTime.tryParse('${json['modified_at']}') ??
          DateTime.fromMillisecondsSinceEpoch(0);
      hubEnabled = json['hub_enabled'] as bool? ?? false;
      autoSync = json['auto_sync'] as bool? ?? true;
      domAccess = json['dom_access'] as bool? ?? false;
      remotes
        ..clear()
        ..addAll([
          for (final item in (json['remotes'] as List? ?? const []))
            SyncRemoteInfo.fromJson(Map<String, dynamic>.from(item as Map)),
        ]);
      paired
        ..clear()
        ..addAll([
          for (final item in (json['paired'] as List? ?? const []))
            PairedDevice.fromJson(Map<String, dynamic>.from(item as Map)),
        ]);
    } catch (_) {
      // Damaged sync settings start fresh; app data is untouched.
    }
    if (deviceId.isEmpty) deviceId = base64Url.encode(randomSyncBytes(12));
    if (deviceName.isEmpty) {
      deviceName = canHost
          ? (Platform.localHostname.isEmpty
                ? 'Windows PC'
                : Platform.localHostname)
          : defaultTargetPlatform == TargetPlatform.android
          ? 'Android phone'
          : 'Phone';
    }
    _lastSyncedJson = jsonEncode(state);
    _persist();
  }

  void _persist() {
    unawaited(
      _prefs?.setString(
            prefsKey,
            jsonEncode({
              'device_id': deviceId,
              'device_name': deviceName,
              'revision': revision,
              'modified_at': modifiedAt.toIso8601String(),
              'hub_enabled': hubEnabled,
              'auto_sync': autoSync,
              'dom_access': domAccess,
              'remotes': [for (final r in remotes) r.toJson()],
              'paired': [for (final p in paired) p.toJson()],
            }),
          ) ??
          Future.value(),
    );
  }

  /// Called after every local save.
  void noteLocalChange(Map<String, dynamic> state) {
    final json = jsonEncode(state);
    if (json == _lastSyncedJson) return;
    _lastSyncedJson = json;
    revision++;
    modifiedAt = DateTime.now();
    _persist();
    if (!_applyingRemote) _scheduleAutoSync(const Duration(seconds: 8));
  }

  /// After a reset or restore nothing should count as "deleted on purpose".
  void forgetBases() {
    for (final remote in remotes) {
      remote.base = null;
    }
    _persist();
  }

  void rename(String name) {
    if (name.trim().isEmpty) return;
    deviceName = name.trim();
    _persist();
    notifyListeners();
  }

  void setAutoSync(bool value) {
    autoSync = value;
    _persist();
    notifyListeners();
  }

  // ---- Client -------------------------------------------------------------

  void start() {
    if (wantsHub) unawaited(startHub());
    _periodic?.cancel();
    _periodic = Timer.periodic(
      const Duration(minutes: 5),
      (_) => syncAll(quiet: true),
    );
    _scheduleAutoSync(const Duration(seconds: 3));
  }

  /// Ends the background timers; [start] sets them up again.
  void stop() {
    _periodic?.cancel();
    _periodic = null;
    _debounce?.cancel();
    _debounce = null;
  }

  void _scheduleAutoSync(Duration delay) {
    if (!autoSync || remotes.isEmpty) return;
    _debounce?.cancel();
    _debounce = Timer(delay, () => syncAll(quiet: true));
  }

  void onResume() => _scheduleAutoSync(const Duration(seconds: 1));

  Future<void> syncAll({bool quiet = false}) async {
    if (quiet && !autoSync) return;
    for (final remote in List.of(remotes)) {
      await syncWith(remote);
    }
  }

  /// Syncs with one remote. Returns null on success or an error message.
  Future<String?> syncWith(
    SyncRemoteInfo info, {
    FirstSync mode = FirstSync.merge,
  }) async {
    if (syncing) return 'A sync is already running.';
    syncing = true;
    notifyListeners();
    try {
      final remote = info.remote(deviceId);
      for (var attempt = 0; attempt < 3; attempt++) {
        final snapshot = await remote.pull();
        info.name = snapshot.name;
        final localRevision = revision;
        final local = readState();
        final merged = switch (mode) {
          FirstSync.takeRemote => snapshot.state,
          FirstSync.sendLocal => local,
          FirstSync.merge => syncMerge(
            rules,
            info.base,
            local,
            snapshot.state,
            localNewer: modifiedAt.isAfter(snapshot.modifiedAt),
          ),
        };
        // Other Sagittarix apps travel with this one connection.
        final companions = await _planCompanions(info, snapshot, mode);
        if (!syncEquals(merged, snapshot.state) ||
            (companions?.needsPush ?? false)) {
          try {
            await remote.push(
              merged,
              snapshot.version,
              companions: companions?.toPush,
              companionStamps: companions?.stamps,
            );
          } on SyncConflict {
            continue;
          }
        }
        if (revision != localRevision) continue; // edited meanwhile: redo
        try {
          await companions?.commit();
        } catch (error) {
          debugPrint('Could not store synced app data: $error');
        }
        if (!syncEquals(merged, local)) {
          _applyingRemote = true;
          final bool saved;
          try {
            saved = await apply(merged);
          } finally {
            _applyingRemote = false;
          }
          // Keep the old base, so the next sync tries again.
          if (!saved) throw StateError('Could not save the synced data here.');
        }
        info
          ..base = merged
          ..lastSyncAt = DateTime.now()
          ..lastError = null;
        _persist();
        return null;
      }
      throw StateError('Both devices kept changing. Try again.');
    } catch (error) {
      final message = error is SocketException || error is TimeoutException
          ? 'Could not reach ${info.name}. Is it on, on the same Wi-Fi, with '
                'sync enabled?'
          : error is SecretBoxAuthenticationError
          ? 'The pairing is no longer valid. Remove it and pair again.'
          : '$error';
      info.lastError = message;
      _persist();
      return message;
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  /// A problem with other apps' data must never stop this app's own sync.
  Future<CompanionSyncPlan?> _planCompanions(
    SyncRemoteInfo info,
    RemoteSnapshot snapshot,
    FirstSync mode,
  ) async {
    final payload = snapshot.companions;
    if (payload == null) return null;
    try {
      return await CompanionSync.plan(
        remoteKey: info.id,
        payload: payload,
        mode: switch (mode) {
          FirstSync.merge => CompanionSyncMode.merge,
          FirstSync.takeRemote => CompanionSyncMode.takeRemote,
          FirstSync.sendLocal => CompanionSyncMode.sendLocal,
        },
      );
    } catch (error) {
      debugPrint('Could not read synced app data: $error');
      return null;
    }
  }

  Future<Map<String, Object?>?> _companionPayload() async {
    try {
      return await CompanionSync.hubPayload();
    } catch (error) {
      debugPrint('Could not read synced app data: $error');
      return null;
    }
  }

  Future<List<DiscoveredHub>> discover() async {
    final found = <String, DiscoveredHub>{};
    RawDatagramSocket? socket;
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0)
        ..broadcastEnabled = true;
      socket.listen((event) {
        if (event != RawSocketEvent.read) return;
        final datagram = socket!.receive();
        if (datagram == null) return;
        final text = utf8.decode(datagram.data, allowMalformed: true);
        final tag = [
          discoveryTag,
          ...legacyDiscoveryTags,
        ].where((tag) => text.startsWith('$tag!')).firstOrNull;
        if (tag == null) return;
        try {
          final json = jsonDecode(
            text.substring(tag.length + 1),
          ) as Map<String, dynamic>;
          if (json['id'] == deviceId) return;
          final address = '${datagram.address.address}:${json['port']}';
          found[address] = DiscoveredHub(
            json['name'] as String? ?? 'Computer',
            address,
          );
        } catch (_) {}
      });
      for (var i = 0; i < 3; i++) {
        for (final tag in [discoveryTag, ...legacyDiscoveryTags]) {
          socket.send(
            utf8.encode('$tag?'),
            InternetAddress('255.255.255.255'),
            discoveryPort,
          );
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    } catch (_) {
      // Discovery is a convenience; the address can be typed instead.
    } finally {
      socket?.close();
    }
    return found.values.toList();
  }

  /// Pairs with a hub using the code it shows. Returns the new remote.
  Future<SyncRemoteInfo> pair(String address, String code) async {
    var host = address.trim();
    if (!host.contains(':')) host = '$host:$port';
    final salt = randomSyncBytes(16);
    final key = await pairingKey(code, salt);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final request = await client.postUrl(Uri.parse('http://$host/pair'));
      request.headers.contentType = ContentType.json;
      request.write(
        jsonEncode({
          'device': deviceId,
          'salt': base64Encode(salt),
          'box': await syncSeal(key, {
            'device': deviceId,
            'name': deviceName,
            'ts': DateTime.now().toIso8601String(),
          }),
        }),
      );
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      final body = await response.transform(utf8.decoder).join();
      final json = jsonDecode(body) as Map<String, dynamic>;
      if (response.statusCode != 200) {
        throw StateError(json['error'] as String? ?? 'Pairing failed.');
      }
      final reply =
          await syncOpen(key, json['box'] as String) as Map<String, dynamic>;
      final info = SyncRemoteInfo(
        id: reply['hub'] as String,
        name: reply['name'] as String? ?? 'Computer',
        kind: 'lan',
        address: host,
        secret: reply['secret'] as String,
      );
      remotes
        ..removeWhere((item) => item.id == info.id)
        ..add(info);
      _persist();
      notifyListeners();
      return info;
    } on SocketException {
      throw StateError(
        'Could not reach $host. Check the address and that both devices are '
        'on the same network.',
      );
    } on SecretBoxAuthenticationError {
      throw StateError('Wrong code.');
    } finally {
      client.close(force: true);
    }
  }

  void removeRemote(SyncRemoteInfo info) {
    remotes.remove(info);
    _persist();
    notifyListeners();
  }

  // ---- Hub (desktop) --------------------------------------------------------

  Future<void> setHubEnabled(bool value) async {
    hubEnabled = value;
    _persist();
    if (wantsHub) {
      await startHub();
    } else {
      await stopHub();
    }
    notifyListeners();
  }

  /// Turns the Dom's access on or off. Off also ends an open Dom pairing;
  /// paired Doms stay paired but cannot reach a phone hub.
  Future<void> setDomAccess(bool value) async {
    domAccess = value;
    if (!value && pairingForDom) cancelPairing();
    _persist();
    if (wantsHub) {
      await startHub();
    } else {
      await stopHub();
    }
    notifyListeners();
  }

  /// Opens pairing for a Dom: turns Dom access on, starts the hub and
  /// returns the code the sub reads to their Dom.
  Future<String> startDomPairing() async {
    if (!domAccess) await setDomAccess(true);
    if (_server == null) await startHub();
    return startPairing(forDom: true);
  }

  /// On a phone the hub runs only for a Dom: keep the process alive in the
  /// background while it does, so the Dom still reaches a locked phone.
  bool _keptAlive = false;

  void _keepAlive(bool on) {
    if (canHost || !AndroidSharedBridge.active || on == _keptAlive) return;
    _keptAlive = on;
    unawaited(
      AndroidSharedBridge.keepAlive(on).catchError((Object error) {
        _keptAlive = false;
        debugPrint('Could not keep the hub alive: $error');
        // Android refuses a foreground service while the app is in the
        // background (e.g. the Dom paired after the sub switched apps).
        if (error is! PlatformException) return;
        _resumeRetry ??= AppLifecycleListener(
          onResume: () {
            _resumeRetry?.dispose();
            _resumeRetry = null;
            _keepAlive(domAccess && pairedDoms.isNotEmpty);
          },
        );
      }),
    );
  }

  AppLifecycleListener? _resumeRetry;

  Future<void> startHub() async {
    _keepAlive(domAccess && pairedDoms.isNotEmpty);
    if (_server != null) return;
    try {
      final server = await HttpServer.bind(InternetAddress.anyIPv4, port);
      _server = server;
      hubError = null;
      server.listen(_handle, onError: (_) {});
    } catch (error) {
      hubError = 'Could not open port $port ($error).';
    }
    try {
      final udp = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        discoveryPort,
      );
      _discovery = udp;
      udp.listen((event) {
        if (event != RawSocketEvent.read) return;
        final datagram = udp.receive();
        if (datagram == null) return;
        if (utf8.decode(datagram.data, allowMalformed: true) !=
            '$discoveryTag?') {
          return;
        }
        udp.send(
          utf8.encode(
            '$discoveryTag!${jsonEncode({'id': deviceId, 'name': deviceName, 'port': port})}',
          ),
          datagram.address,
          datagram.port,
        );
      });
    } catch (_) {
      // Without discovery the address can still be typed in.
    }
    notifyListeners();
  }

  Future<void> stopHub() async {
    _keepAlive(false);
    await _server?.close(force: true);
    _server = null;
    _discovery?.close();
    _discovery = null;
    pairingCode = null;
    notifyListeners();
  }

  String startPairing({bool forDom = false}) {
    pairingForDom = forDom;
    pairingCode = newPairingCode();
    pairingUntil = DateTime.now().add(const Duration(minutes: 5));
    _pairingFailures = 0;
    notifyListeners();
    return pairingCode!;
  }

  void cancelPairing() {
    pairingCode = null;
    pairingForDom = false;
    notifyListeners();
  }

  /// Unpairs a device; for a Dom this takes away all their control at once.
  void removePaired(PairedDevice device) {
    paired.remove(device);
    if (device.isDom && pairedDoms.isEmpty) {
      _keepAlive(false);
      domInbox?.domGone();
    }
    _persist();
    notifyListeners();
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    Future<void> reply(int status, Map<String, Object?> body) async {
      response
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(body));
      await response.close();
    }

    try {
      final path = request.uri.path;
      if (request.method == 'GET' && path == '/hello') {
        await reply(200, {
          'app': appId,
          'v': 1,
          'id': deviceId,
          'name': deviceName,
        });
        return;
      }
      if (request.method != 'POST') {
        await reply(404, {'error': 'Not found'});
        return;
      }
      // Read no more than the path can need before anyone is checked.
      final limit = path == '/push' ? 64 << 20 : 256 << 10;
      if (request.contentLength > limit) {
        await reply(413, {'error': 'Too large'});
        return;
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in request) {
        bytes.add(chunk);
        if (bytes.length > limit) {
          await reply(413, {'error': 'Too large'});
          return;
        }
      }
      final body =
          jsonDecode(utf8.decode(bytes.takeBytes())) as Map<String, dynamic>;
      switch (path) {
        case '/pair':
          final code = pairingCode;
          if (code == null || DateTime.now().isAfter(pairingUntil!)) {
            await reply(403, {
              'error':
                  'Pairing is not open. Press "Pair a new device" on '
                  'the computer first.',
            });
            return;
          }
          final key = await pairingKey(
            code,
            base64Decode(body['salt'] as String),
          );
          final Map<String, dynamic> hello;
          try {
            hello = await syncOpen(
              key,
              body['box'] as String,
            ) as Map<String, dynamic>;
          } catch (_) {
            if (++_pairingFailures >= 5) cancelPairing();
            await reply(403, {'error': 'Wrong code.'});
            return;
          }
          if (!isFreshSyncTimestamp(hello['ts'])) {
            await reply(403, {'error': 'Check the clock on both devices.'});
            return;
          }
          // The hub decides the role: a Dom only gets in with a code the
          // sub opened for a Dom.
          final forDom = pairingForDom && readSubStatus != null;
          final device = PairedDevice(
            hello['device'] as String,
            hello['name'] as String? ?? 'Device',
            base64Encode(randomSyncBytes(32)),
            lastSeenAt: DateTime.now(),
            role: forDom ? PairedDevice.domRole : PairedDevice.syncRole,
          );
          paired
            ..removeWhere((item) => item.id == device.id)
            ..add(device);
          pairingCode = null;
          pairingForDom = false;
          if (device.isDom) _keepAlive(domAccess);
          _persist();
          notifyListeners();
          pairedEvents.add(device);
          await reply(200, {
            'box': await syncSeal(key, {
              'hub': deviceId,
              'name': deviceName,
              'secret': device.secret,
              'role': device.role,
            }),
          });
        case '/status' || '/command' || '/catalog' || '/proof':
          final dom = paired
              .where((item) => item.id == body['device'] && item.isDom)
              .firstOrNull;
          final status = readSubStatus;
          final inbox = domInbox;
          if (dom == null ||
              status == null ||
              !domAccess ||
              (path != '/status' && inbox == null)) {
            await reply(403, {
              'error': dom == null
                  ? 'Your sub has unpaired you.'
                  : 'Your sub has turned Dom control off.',
              'unpaired': dom == null,
            });
            return;
          }
          final domSecret = base64Decode(dom.secret);
          final request = await syncOpen(
            domSecret,
            body['box'] as String,
          ) as Map<String, dynamic>;
          if (!isFreshSyncTimestamp(request['ts'])) {
            await reply(403, {'error': 'Check the clock on both devices.'});
            return;
          }
          dom.lastSeenAt = DateTime.now();
          _persist();
          notifyListeners();
          final Map<String, Object?> answer;
          if (path == '/command') {
            final command = DomCommand.fromJson(
              Map<String, dynamic>.from(request['command'] as Map),
            );
            // Both times are the Dom's, so the clocks need not agree.
            final waited = DateTime.parse('${request['ts']}')
                .difference(command.at);
            final result = inbox!.run(
              command,
              waited: waited.isNegative ? Duration.zero : waited,
            );
            answer = {'result': result.toJson(), 'status': status()};
          } else if (path == '/proof') {
            final proofId = '${request['proof_id'] ?? ''}';
            final demanded = inbox?.photoPath(proofId);
            final reader = readProof;
            List<int>? bytes;
            if (demanded != null) {
              final file = File(demanded);
              bytes = await file.exists() ? await file.readAsBytes() : null;
            } else if (reader != null) {
              bytes = await reader(proofId);
            }
            answer = {'image': bytes == null ? null : base64Encode(bytes)};
          } else if (path == '/catalog') {
            final actions = inbox!.actions;
            answer = {
              'catalog': actions == null
                  ? const DomCatalog(tasks: [], discipline: []).toJson()
                  : actions.catalog().toJson(),
            };
          } else {
            answer = {'status': status()};
          }
          await reply(200, {'box': await syncSeal(domSecret, answer)});
        case '/pull' || '/push':
          final device = paired
              .where((item) => item.id == body['device'])
              .firstOrNull;
          if (device == null) {
            await reply(403, {'error': 'This device is not paired.'});
            return;
          }
          if (device.isDom) {
            // A Dom sees the status only, never the full state.
            await reply(403, {'error': 'A Dom cannot sync the full state.'});
            return;
          }
          final secret = base64Decode(device.secret);
          final payload = await syncOpen(
            secret,
            body['box'] as String,
          ) as Map<String, dynamic>;
          if (!isFreshSyncTimestamp(payload['ts'])) {
            await reply(403, {'error': 'Check the clock on both devices.'});
            return;
          }
          device.lastSeenAt = DateTime.now();
          _persist();
          notifyListeners();
          if (path == '/pull') {
            await reply(200, {
              'box': await syncSeal(secret, {
                'state': readState(),
                'version': revision,
                'modified_at': modifiedAt.toIso8601String(),
                'name': deviceName,
                'companions': await _companionPayload(),
              }),
            });
            return;
          }
          final companions = payload['companions'] as Map? ?? const {};
          if ((payload['if_version'] as num).toInt() != revision ||
              !await CompanionSync.hubCanAccept(
                companions,
                payload['companion_stamps'] as Map? ?? const {},
              )) {
            await reply(409, {'error': 'changed'});
            return;
          }
          await CompanionSync.hubStore(companions);
          _applyingRemote = true;
          final bool saved;
          try {
            saved = await apply(
              Map<String, dynamic>.from(payload['state'] as Map),
            );
          } finally {
            _applyingRemote = false;
          }
          if (!saved) {
            await reply(500, {
              'error': 'The other device could not save the data.',
            });
            return;
          }
          await reply(200, {
            'box': await syncSeal(secret, {'version': revision}),
          });
        default:
          await reply(404, {'error': 'Not found'});
      }
    } catch (error) {
      try {
        await reply(400, {'error': 'Bad request'});
      } catch (_) {}
    }
  }
}
