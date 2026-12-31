import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart'
    show SecretBoxAuthenticationError;

import '../sync/lan_sync.dart';
import 'dom_commands.dart';
import 'sub_status.dart';

/// Where a sub's app runs its hub on the local network.
class SubHubKind {
  const SubHubKind(
    this.app,
    this.tag,
    this.port,
    this.discoveryPort, {
    this.legacyTag,
  });

  final SubApp app;

  /// Discovery prefix, see `SyncService.discoveryTag`.
  final String tag;

  /// The tag older versions of the app still announce.
  final String? legacyTag;

  List<String> get tags => [tag, ?legacyTag];
  final int port;
  final int discoveryPort;
}

/// The hubs a Dom can pair with. Must match the apps' `SyncService` setup.
const subHubKinds = [
  SubHubKind(SubApp.puppy, 'LSYNC-A', 47123, 47124, legacyTag: 'GOODBOY'),
  SubHubKind(SubApp.kitty, 'LSYNC-B', 47133, 47134, legacyTag: 'SAGITTKITTY'),
];

SubHubKind subHubKind(SubApp app) =>
    subHubKinds.firstWhere((kind) => kind.app == app);

/// A sub's hub found on the network.
class DiscoveredSub {
  const DiscoveredSub(this.name, this.address, this.app);

  final String name;

  /// `host:port`.
  final String address;
  final SubApp app;
}

/// A Dom's pairing with one sub's hub.
class DomLinkInfo {
  DomLinkInfo({
    required this.hubId,
    required this.name,
    required this.app,
    required this.address,
    required this.secret,
    this.lastSeenAt,
  });

  final String hubId;
  String name;
  final SubApp app;
  String address;
  final String secret;
  DateTime? lastSeenAt;

  factory DomLinkInfo.fromJson(Map<String, dynamic> json) => DomLinkInfo(
    hubId: json['hub_id'] as String,
    name: json['name'] as String? ?? 'Sub',
    app: SubApp.byId(json['app']),
    address: json['address'] as String,
    secret: json['secret'] as String,
    lastSeenAt: DateTime.tryParse('${json['last_seen_at']}'),
  );

  Map<String, Object?> toJson() => {
    'hub_id': hubId,
    'name': name,
    'app': app.id,
    'address': address,
    'secret': secret,
    'last_seen_at': lastSeenAt?.toIso8601String(),
  };
}

/// Why the Dom could not reach or read the sub.
class DomLinkError implements Exception {
  const DomLinkError(this.message, {this.unpaired = false});

  final String message;

  /// The sub removed the Dom (or the pairing broke): pair again.
  final bool unpaired;

  @override
  String toString() => message;
}

/// The Dom's side of the link: discovery, pairing and reading the status.
/// Everything after pairing is sealed with the pairing secret.
class DomLink {
  DomLink._();

  /// Probes the network for the hubs of every sub app.
  static Future<List<DiscoveredSub>> discover({
    Duration wait = const Duration(milliseconds: 1500),
  }) async {
    final found = <String, DiscoveredSub>{};
    RawDatagramSocket? socket;
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0)
        ..broadcastEnabled = true;
      socket.listen((event) {
        if (event != RawSocketEvent.read) return;
        final datagram = socket!.receive();
        if (datagram == null) return;
        final text = utf8.decode(datagram.data, allowMalformed: true);
        for (final kind in subHubKinds) {
          final tag = kind.tags
              .where((tag) => text.startsWith('$tag!'))
              .firstOrNull;
          if (tag == null) continue;
          try {
            final json =
                jsonDecode(text.substring(tag.length + 1))
                    as Map<String, dynamic>;
            final address = '${datagram.address.address}:${json['port']}';
            found[address] = DiscoveredSub(
              json['name'] as String? ?? 'Sub',
              address,
              kind.app,
            );
          } catch (_) {}
        }
      }, onError: (Object _) {}); // no network: nobody is found
      final rounds = 3;
      for (var i = 0; i < rounds; i++) {
        for (final kind in subHubKinds) {
          for (final tag in kind.tags) {
            socket.send(
              utf8.encode('$tag?'),
              InternetAddress('255.255.255.255'),
              kind.discoveryPort,
            );
          }
        }
        await Future<void>.delayed(wait ~/ rounds);
      }
    } catch (_) {
      // Discovery is a convenience; the address can be typed instead.
    } finally {
      socket?.close();
    }
    return found.values.toList();
  }

  /// Pairs with the hub at [address] using the Dom code the sub shows.
  static Future<DomLinkInfo> pair({
    required SubApp app,
    required String address,
    required String code,
    required String deviceId,
    required String deviceName,
  }) async {
    var host = address.trim();
    if (!host.contains(':')) host = '$host:${subHubKind(app).port}';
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
        throw DomLinkError(json['error'] as String? ?? 'Pairing failed.');
      }
      final reply =
          await syncOpen(key, json['box'] as String) as Map<String, dynamic>;
      if (reply['role'] != 'dom') {
        throw const DomLinkError(
          'That was a device sync code. Your sub has to press "Give my Dom '
          'control" and read you that code instead.',
        );
      }
      return DomLinkInfo(
        hubId: reply['hub'] as String,
        name: reply['name'] as String? ?? 'Sub',
        app: app,
        address: host,
        secret: reply['secret'] as String,
        lastSeenAt: DateTime.now(),
      );
    } on SocketException {
      throw DomLinkError(
        'Could not reach $host. Your sub\'s app has to be open, on the same '
        'Wi-Fi, with Dom control on.',
      );
    } on TimeoutException {
      throw DomLinkError('$host did not answer.');
    } on SecretBoxAuthenticationError {
      throw const DomLinkError('Wrong code.');
    } finally {
      client.close(force: true);
    }
  }

  /// Reads the sub's current status.
  static Future<SubStatus> status(DomLinkInfo link, String deviceId) async {
    final json = await _call(link, deviceId, '/status', const {});
    link.lastSeenAt = DateTime.now();
    return SubStatus.fromJson(
      Map<String, dynamic>.from(json['status'] as Map),
    );
  }

  /// Sends one order. Returns the sub app's answer and the status after it.
  static Future<(DomCommandResult, SubStatus)> command(
    DomLinkInfo link,
    String deviceId,
    DomCommand command,
  ) async {
    final json = await _call(link, deviceId, '/command', {
      'command': command.toJson(),
    });
    link.lastSeenAt = DateTime.now();
    return (
      DomCommandResult.fromJson(
        Map<String, dynamic>.from(json['result'] as Map),
      ),
      SubStatus.fromJson(Map<String, dynamic>.from(json['status'] as Map)),
    );
  }

  /// The picture the sub attached as proof, or null when it is gone.
  static Future<List<int>?> proof(
    DomLinkInfo link,
    String deviceId,
    String proofId,
  ) async {
    final json = await _call(link, deviceId, '/proof', {'proof_id': proofId});
    final image = json['image'] as String?;
    return image == null ? null : base64Decode(image);
  }

  /// The sub's task library and punishments / rewards.
  static Future<DomCatalog> catalog(DomLinkInfo link, String deviceId) async {
    final json = await _call(link, deviceId, '/catalog', const {});
    return DomCatalog.fromJson(
      Map<String, dynamic>.from(json['catalog'] as Map),
    );
  }

  static Future<Map<String, dynamic>> _call(
    DomLinkInfo link,
    String deviceId,
    String path,
    Map<String, Object?> payload,
  ) async {
    final secret = base64Decode(link.secret);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final request = await client.postUrl(
        Uri.parse('http://${link.address}$path'),
      );
      request.headers.contentType = ContentType.json;
      request.write(
        jsonEncode({
          'device': deviceId,
          'box': await syncSeal(secret, {
            ...payload,
            'ts': DateTime.now().toIso8601String(),
          }),
        }),
      );
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      final body = await response.transform(utf8.decoder).join();
      final json = jsonDecode(body) as Map<String, dynamic>;
      if (response.statusCode == 403) {
        throw DomLinkError(
          json['error'] as String? ?? 'Not allowed.',
          unpaired: json['unpaired'] == true,
        );
      }
      if (response.statusCode != 200) {
        throw DomLinkError(json['error'] as String? ?? 'The hub refused.');
      }
      return await syncOpen(secret, json['box'] as String)
          as Map<String, dynamic>;
    } on SocketException {
      throw DomLinkError(
        '${link.name} is out of reach: app closed or not on this Wi-Fi.',
      );
    } on TimeoutException {
      throw DomLinkError('${link.name} did not answer.');
    } on SecretBoxAuthenticationError {
      throw const DomLinkError(
        'The pairing is no longer valid. Pair again.',
        unpaired: true,
      );
    } finally {
      client.close(force: true);
    }
  }
}
