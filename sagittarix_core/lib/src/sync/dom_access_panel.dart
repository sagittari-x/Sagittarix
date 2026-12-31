import 'dart:async' show unawaited;
import 'dart:io' show InternetAddressType, NetworkInterface;

import 'package:flutter/material.dart';

import '../ui/sagittarix_theme.dart';
import 'lan_sync.dart';
import 'sync_service.dart';

// The sub's side of Sagitt.Dom: hand control to one Dom on the home network,
// see who holds it and take it back. Shared by sagitt.puppy and sagitt.kitty.

const _muted = SagittarixColors.muted;

String _ago(DateTime? at) {
  if (at == null) return 'not yet';
  final d = DateTime.now().difference(at);
  if (d.inMinutes < 1) return 'just now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

Future<List<String>> _addresses() async {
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

/// The "Give my Dom control" card. [pet] is how the app calls its user
/// ('puppy', 'kitty').
class DomAccessPanel extends StatefulWidget {
  const DomAccessPanel({
    super.key,
    required this.service,
    required this.pet,
    required this.onNotify,
  });

  final SyncService service;
  final String pet;
  final ValueChanged<String> onNotify;

  @override
  State<DomAccessPanel> createState() => _DomAccessPanelState();
}

class _DomAccessPanelState extends State<DomAccessPanel> {
  SyncService get _sync => widget.service;

  @override
  void initState() {
    super.initState();
    _sync.addListener(_changed);
  }

  @override
  void dispose() {
    _sync.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final doms = _sync.pairedDoms.toList();
    return Container(
      decoration: BoxDecoration(
        color: SagittarixColors.glass,
        borderRadius: SagittarixShapes.radius,
        border: Border.all(color: SagittarixColors.glassBorder),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.link_rounded, color: accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Sagitt.Dom',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              Switch(
                value: _sync.domAccess,
                onChanged: (value) => unawaited(_sync.setDomAccess(value)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Hand your leash to your Dom. On the same Wi-Fi they see your '
            'task, your streak, your lock and its real end time, even when '
            'it is hidden from you. Your safeword, emergency release and '
            'panic always beat them, and this switch cuts them off at once.',
            style: const TextStyle(color: _muted, fontSize: 12),
          ),
          if (_sync.domAccess && !_sync.canHost) ...[
            const SizedBox(height: 6),
            const Text(
              'On a phone your Dom reaches you even when it is locked: a '
              'quiet "Background connection" notification keeps the app '
              'awake while a Dom holds your leash. Closing the app from the '
              'recent apps cuts them off.',
              style: TextStyle(color: _muted, fontSize: 12),
            ),
          ],
          if (_sync.hubError != null && _sync.domAccess) ...[
            const SizedBox(height: 6),
            Text(
              _sync.hubError!,
              style: const TextStyle(color: Color(0xFFFF8FA0), fontSize: 12),
            ),
          ],
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _giveControl,
            icon: const Icon(Icons.key_rounded),
            label: Text(
              doms.isEmpty ? 'Give my Dom control' : 'Pair another Dom device',
            ),
          ),
          for (final dom in doms) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.person_rounded, color: accent, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${dom.name} · last looked ${_ago(dom.lastSeenAt)}',
                  ),
                ),
                TextButton(
                  onPressed: () => _takeBack(dom),
                  child: const Text('Take control back'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _giveControl() async {
    final wasOn = _sync.domAccess;
    final code = await _sync.startDomPairing();
    final addresses = await _addresses();
    if (!mounted) return;
    final paired = _sync.pairedEvents.stream.first;
    var done = false;
    unawaited(
      paired.then((device) {
        if (done || !mounted) return;
        done = true;
        Navigator.of(context, rootNavigator: true).pop();
        widget.onNotify(
          device.isDom
              ? '${device.name} holds your leash now, ${widget.pet}.'
              : '${device.name} is paired.',
        );
      }),
    );
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Read this to your Dom'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'In Sagitt.Dom they pick you from the list (or type the '
              'address) and enter this code. Valid for 5 minutes.',
            ),
            const SizedBox(height: 14),
            SelectableText(
              code,
              style: const TextStyle(
                fontFamily: 'Consolas',
                fontSize: 30,
                fontWeight: FontWeight.w800,
                letterSpacing: 3,
              ),
            ),
            if (addresses.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Address: ${addresses.map((a) => '$a:${_sync.port}').join(' · ')}',
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    done = true;
    if (_sync.pairingCode == code) _sync.cancelPairing();
    // Cancelled: access goes back to how it was, nothing stays open.
    if (!wasOn && _sync.pairedDoms.isEmpty) await _sync.setDomAccess(false);
  }

  Future<void> _takeBack(PairedDevice dom) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Take control back from ${dom.name}?'),
        content: const Text(
          'They lose sight of you at once. To hand it back they need a new '
          'code from you.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep them'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Take it back'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    _sync.removePaired(dom);
    widget.onNotify('${dom.name} no longer has control.');
  }
}
