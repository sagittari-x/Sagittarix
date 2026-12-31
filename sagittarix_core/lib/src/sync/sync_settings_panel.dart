import 'dart:async' show unawaited;
import 'dart:io' show InternetAddressType, NetworkInterface;

import 'package:flutter/material.dart';

import '../ui/sagittarix_theme.dart';
import 'lan_sync.dart';
import 'sync_service.dart';

// The sync settings card shared by the Sagittarix apps. It takes its accent
// from the app's theme (colorScheme.primary).

const _muted = SagittarixColors.muted;
const _mono = 'Consolas';

final _glassBox = BoxDecoration(
  color: SagittarixColors.glass,
  borderRadius: SagittarixShapes.radius,
  border: Border.all(color: SagittarixColors.glassBorder),
);

Future<List<String>> _localAddresses() async {
  try {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
    );
    return [
      for (final item in interfaces)
        for (final address in item.addresses)
          if (!address.isLoopback && !address.address.startsWith('169.254.'))
            address.address,
    ];
  } catch (_) {
    return const [];
  }
}

String _ago(DateTime? at) {
  if (at == null) return 'never';
  final d = DateTime.now().difference(at);
  if (d.inMinutes < 1) return 'just now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

/// The sync settings card: this device's name, the hub on a desktop, the
/// paired devices and the computers this device syncs with.
class SyncSettingsPanel extends StatefulWidget {
  const SyncSettingsPanel({
    super.key,
    required this.service,
    required this.appName,
    required this.hasLocalData,
    required this.onNotify,
  });

  final SyncService service;

  /// Shown where the hub explains what keeps it running.
  final String appName;

  /// Whether this device already has data of its own, which decides if the
  /// first sync asks how to combine both sides.
  final bool Function() hasLocalData;
  final ValueChanged<String> onNotify;

  @override
  State<SyncSettingsPanel> createState() => _SyncSettingsPanelState();
}

class _SyncSettingsPanelState extends State<SyncSettingsPanel> {
  SyncService get _sync => widget.service;
  Color get pink => accentLight(Theme.of(context).colorScheme.primary);
  late final _name = TextEditingController(text: _sync.deviceName);
  List<String> _addresses = const [];

  @override
  void initState() {
    super.initState();
    _localAddresses().then((value) {
      if (mounted) setState(() => _addresses = value);
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    decoration: _glassBox,
    padding: const EdgeInsets.all(20),
    child: AnimatedBuilder(
      animation: _sync,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Sync between devices',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          const Text(
            'Keep your phone and computer in step over your home Wi-Fi. '
            'Tasks, history, XP, phrases, sessions, trophies, Academy, profile '
            'and settings are shared, and so are sagitt.browser favorites, '
            'folders, followed tags, blacklist and API keys. Library folders, '
            'toys, sounds and window options stay on each device. '
            'Everything sent is encrypted; nothing leaves your network.',
            style: TextStyle(color: _muted),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: 320,
            child: TextField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'This device is called',
                isDense: true,
              ),
              onSubmitted: _sync.rename,
              onTapOutside: (_) => _sync.rename(_name.text),
            ),
          ),
          if (_sync.canHost) ...[
            const SizedBox(height: 10),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Let other devices sync with this computer'),
                subtitle: Text(
                  'Keeps a small encrypted sync server running while '
                  '${widget.appName} is open or in the tray. Windows may ask to allow it on '
                  'private networks.',
                ),
                value: _sync.hubEnabled,
                onChanged: _sync.setHubEnabled,
              ),
            ),
            if (_sync.hubError != null)
              Text(
                _sync.hubError!,
                style: const TextStyle(color: Color(0xFFFF8FA0)),
              ),
            if (_sync.hubRunning) ...[
              Text(
                _addresses.isEmpty
                    ? 'Address: this computer, port ${_sync.port}'
                    : 'Address: ${_addresses.map((a) => '$a:${_sync.port}').join('  ·  ')}',
                style: TextStyle(
                  color: pink,
                  fontFamily: _mono,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () => _showPairingCode(context),
                icon: const Icon(Icons.qr_code_2_rounded),
                label: const Text('Pair a new device'),
              ),
              const SizedBox(height: 8),
              for (final device in _sync.pairedSyncDevices)
                Row(
                  children: [
                    Icon(Icons.smartphone_rounded, color: pink, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${device.name} · last sync ${_ago(device.lastSeenAt)}',
                      ),
                    ),
                    IconButton(
                      tooltip: 'Unpair',
                      onPressed: () => _sync.removePaired(device),
                      icon: const Icon(Icons.link_off_rounded),
                    ),
                  ],
                ),
            ],
          ],
          const SizedBox(height: 12),
          Text(
            _sync.canHost
                ? 'Sync with another computer'
                : 'Sync with your computer',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          for (final remote in _sync.remotes)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Icon(Icons.computer_rounded, color: pink, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${remote.name} (${remote.address})'),
                        Text(
                          remote.lastError ??
                              'Last sync ${_ago(remote.lastSyncAt)}',
                          style: TextStyle(
                            color: remote.lastError == null
                                ? _muted
                                : const Color(0xFFFF8FA0),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Sync now',
                    onPressed: _sync.syncing
                        ? null
                        : () async {
                            final error = await _sync.syncWith(remote);
                            widget.onNotify(
                              error ?? 'Synced with ${remote.name}.',
                            );
                          },
                    icon: _sync.syncing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.sync_rounded),
                  ),
                  IconButton(
                    tooltip: 'Forget',
                    onPressed: () => _sync.removeRemote(remote),
                    icon: const Icon(Icons.link_off_rounded),
                  ),
                ],
              ),
            ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: () => _connectDialog(context),
                icon: const Icon(Icons.add_link_rounded),
                label: Text(
                  _sync.canHost
                      ? 'Connect to a computer'
                      : 'Connect to your computer',
                ),
              ),
              if (_sync.remotes.isNotEmpty)
                FilterChip(
                  label: const Text('Sync automatically'),
                  selected: _sync.autoSync,
                  onSelected: _sync.setAutoSync,
                ),
            ],
          ),
          if (_sync.remotes.isNotEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Automatic sync runs when the app opens, after changes and '
                'every 5 minutes while it is open.',
                style: TextStyle(color: _muted, fontSize: 12),
              ),
            ),
        ],
      ),
    ),
  );

  Future<void> _showPairingCode(BuildContext context) async {
    final code = _sync.startPairing();
    final paired = _sync.pairedEvents.stream.first;
    var done = false;
    unawaited(
      paired.then((device) {
        if (done || !context.mounted) return;
        done = true;
        Navigator.of(context, rootNavigator: true).pop();
        widget.onNotify('${device.name} is paired.');
      }),
    );
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Pair a new device'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'On your phone open Slut Settings → Sync between devices → '
              'Connect to your computer, pick this computer and enter:',
            ),
            const SizedBox(height: 16),
            Center(
              child: SelectableText(
                code,
                style: TextStyle(
                  fontFamily: _mono,
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 4,
                  color: pink,
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (_addresses.isNotEmpty)
              Text(
                'Address if it is not found: '
                '${_addresses.map((a) => '$a:${_sync.port}').join(' or ')}',
                style: const TextStyle(color: _muted),
              ),
            const SizedBox(height: 4),
            const Text(
              'The code works once, for 5 minutes.',
              style: TextStyle(color: _muted, fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
    done = true;
    if (_sync.pairingCode == code) _sync.cancelPairing();
  }

  Future<void> _connectDialog(BuildContext context) async {
    final address = TextEditingController();
    final code = TextEditingController();
    var found = <DiscoveredHub>[];
    var searching = true;
    var started = false;
    var busy = false;
    String? error;
    final remote = await showDialog<SyncRemoteInfo>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialog) {
          Future<void> search() async {
            setDialog(() => searching = true);
            final result = await _sync.discover();
            if (!context.mounted) return;
            setDialog(() {
              found = result;
              searching = false;
              if (result.length == 1 && address.text.isEmpty) {
                address.text = result.first.address;
              }
            });
          }

          if (!started) {
            started = true;
            search();
          }
          return AlertDialog(
            scrollable: true,
            title: const Text('Connect to your computer'),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'On the computer: Slut Settings → Sync between devices → '
                    'turn on syncing and press "Pair a new device".',
                    style: TextStyle(color: _muted),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text(
                        searching
                            ? 'Looking on your network…'
                            : found.isEmpty
                            ? 'No computer found.'
                            : 'Found:',
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: searching ? null : search,
                        child: const Text('Search again'),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final hub in found)
                        ChoiceChip(
                          label: Text(hub.name),
                          selected: address.text == hub.address,
                          onSelected: (_) =>
                              setDialog(() => address.text = hub.address),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: address,
                    decoration: const InputDecoration(
                      labelText: 'Computer address (e.g. 192.168.1.20)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: code,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Code shown on the computer',
                    ),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      error!,
                      style: const TextStyle(color: Color(0xFFFF8FA0)),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: busy
                    ? null
                    : () async {
                        if (address.text.trim().isEmpty ||
                            normalizePairingCode(code.text).length != 10) {
                          setDialog(
                            () => error =
                                'Enter the address and the 10-character code.',
                          );
                          return;
                        }
                        setDialog(() {
                          busy = true;
                          error = null;
                        });
                        try {
                          final info = await _sync.pair(
                            address.text,
                            code.text,
                          );
                          if (dialogContext.mounted) {
                            Navigator.pop(dialogContext, info);
                          }
                        } catch (e) {
                          setDialog(() {
                            busy = false;
                            error = e is StateError ? e.message : '$e';
                          });
                        }
                      },
                child: const Text('Pair'),
              ),
            ],
          );
        },
      ),
    );
    if (remote == null || !context.mounted) return;
    final hasData = widget.hasLocalData();
    var mode = FirstSync.takeRemote;
    if (hasData) {
      final choice = await showDialog<FirstSync>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('Paired with ${remote.name}'),
          content: const Text(
            'This device already has its own data. How should the first '
            'sync work?',
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, FirstSync.sendLocal),
              child: const Text('Replace the computer with this device'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.pop(dialogContext, FirstSync.merge),
              child: const Text('Merge both'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, FirstSync.takeRemote),
              child: const Text('Use the computer\'s data here'),
            ),
          ],
        ),
      );
      if (choice == null) {
        widget.onNotify('Paired. Sync when you are ready.');
        return;
      }
      mode = choice;
    }
    final syncError = await _sync.syncWith(remote, mode: mode);
    widget.onNotify(syncError ?? 'Paired and synced with ${remote.name}.');
  }
}
