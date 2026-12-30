import 'package:flutter/material.dart';

import '../store/android_shared_bridge.dart';

/// Android: a settings switch that shows the app in the launcher as a plain
/// "Notes" icon and name instead of its own. Nothing shows elsewhere.
class NeutralLauncherTile extends StatefulWidget {
  const NeutralLauncherTile({super.key, required this.onNotify});

  final ValueChanged<String> onNotify;

  @override
  State<NeutralLauncherTile> createState() => _NeutralLauncherTileState();
}

class _NeutralLauncherTileState extends State<NeutralLauncherTile> {
  bool? _neutral;

  @override
  void initState() {
    super.initState();
    if (AndroidSharedBridge.active) _read();
  }

  Future<void> _read() async {
    try {
      final value = await AndroidSharedBridge.isNeutralLauncher();
      if (mounted) setState(() => _neutral = value);
    } catch (_) {
      // An app without the launcher aliases: the switch stays hidden.
    }
  }

  Future<void> _set(bool value) async {
    try {
      await AndroidSharedBridge.setNeutralLauncher(value);
      if (!mounted) return;
      setState(() => _neutral = value);
      widget.onNotify(
        value
            ? 'In a moment the icon becomes "Notes". Look for it there.'
            : 'In a moment the app shows under its own name again.',
      );
    } catch (error) {
      widget.onNotify('Could not change the icon: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final neutral = _neutral;
    if (neutral == null) return const SizedBox.shrink();
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Neutral icon and name'),
      subtitle: const Text(
        'Shows the app on the home screen as a plain "Notes" icon. Some '
        'launchers need a moment, or drop a shortcut you pinned yourself.',
      ),
      value: neutral,
      onChanged: _set,
    );
  }
}
