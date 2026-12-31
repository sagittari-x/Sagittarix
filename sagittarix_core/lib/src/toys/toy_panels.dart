import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../ui/sagittarix_theme.dart';
import 'intiface_hub.dart';
import 'lovense_hub.dart';
import 'toy_hub.dart';

// Settings panels for the toy backends, shared by the Sagittarix apps. They
// read and write the app's toy settings through a [ToyPanelStore] and take
// their accent from the app's theme (colorScheme.primary).

/// Where the toy panels read and save the app's toy settings.
abstract class ToyPanelStore {
  /// Read fresh on every use.
  ToySettings get settings;
  List<CustomToyPattern> get patterns;

  /// Saves the choices for one toy ([LovenseToy.id] or [intifaceMotorKey]).
  void saveToyPrefs(String key, LovenseToyPrefs prefs);
  void saveAutoConnect(bool value);
  void savePatterns(List<CustomToyPattern> patterns);
}

/// Connects to Lovense Remote when the settings ask for it.
void autoConnectLovense(LovenseHub hub, ToySettings settings) {
  if (kIsWeb ||
      !settings.devicesEnabled ||
      settings.deviceBackend != 'lovense' ||
      !settings.lovenseAutoConnect) {
    return;
  }
  hub.connect(settings.lovenseAddress);
}

const _muted = SagittarixColors.muted;

final _glassBox = BoxDecoration(
  color: SagittarixColors.glass,
  borderRadius: SagittarixShapes.radius,
  border: Border.all(color: SagittarixColors.glassBorder),
);

final _random = math.Random();

String _patternId() =>
    '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
    '-${_random.nextInt(1 << 30).toRadixString(36)}';

/// Lovense Remote's toys: automatic connection, then one card per toy with
/// its own name, power limit, functions, battery and motor tests.
class LovenseToysPanel extends StatelessWidget {
  const LovenseToysPanel({super.key, required this.hub, required this.store});

  final LovenseHub hub;
  final ToyPanelStore store;

  @override
  Widget build(BuildContext context) {
    final settings = store.settings;
    final toys = hub.lovenseToys;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          type: MaterialType.transparency,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Connect automatically'),
            subtitle: const Text(
              'Connect when the app starts and retry if the connection drops. '
              'Toys never start by themselves.',
            ),
            value: settings.lovenseAutoConnect,
            onChanged: (value) {
              store.saveAutoConnect(value);
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (value && !hub.connected) {
                  autoConnectLovense(hub, store.settings);
                }
                hub.autoConnectChanged();
              });
            },
          ),
        ),
        if (hub.connected && hub.remoteApp.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Lovense Remote: ${hub.remoteApp}',
              style: const TextStyle(color: _muted, fontSize: 12),
            ),
          ),
        for (final toy in toys)
          _LovenseToyCard(
            key: ValueKey(toy.id),
            hub: hub,
            toy: toy,
            globalLimit: settings.deviceMaxPower,
            onChanged: (prefs) {
              store.saveToyPrefs(toy.id, prefs);
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => hub.toyPrefsChanged(toy.id),
              );
            },
          ),
      ],
    );
  }
}

class _LovenseToyCard extends StatefulWidget {
  const _LovenseToyCard({
    super.key,
    required this.hub,
    required this.toy,
    required this.globalLimit,
    required this.onChanged,
  });

  final LovenseHub hub;
  final LovenseToy toy;
  final int globalLimit;
  final ValueChanged<LovenseToyPrefs> onChanged;

  @override
  State<_LovenseToyCard> createState() => _LovenseToyCardState();
}

class _LovenseToyCardState extends State<_LovenseToyCard> {
  double? _dragPower;
  final _dragMotor = <int, double>{};

  Future<void> _rename() async {
    final toy = widget.toy;
    final controller = TextEditingController(text: toy.prefs.name);
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('Toy name'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 30,
          decoration: InputDecoration(hintText: toy.model),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (name != null) widget.onChanged(toy.prefs.copyWith(name: name));
  }

  Widget _motors(LovenseToy toy, LovenseToyPrefs prefs, bool usable) {
    final motors = math.max(2, toy.reportedMotors);
    final rejected = widget.hub.motorsRejected(toy.id);
    final split = toy.splitMotors;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Motors', style: TextStyle(fontWeight: FontWeight.w700)),
          Text(
            rejected
                ? 'Lovense Remote refused separate motor commands here. Both '
                      'motors run together. Intiface Central can address them '
                      'one by one.'
                : toy.reportedMotors >= 2
                ? 'Lovense Remote reports $motors separate motors.'
                : 'This model has two motors, but Lovense does not document '
                      'controlling them separately on this connection. Test '
                      'each one: turn this on only if a single motor runs.',
            style: const TextStyle(color: _muted, fontSize: 12),
          ),
          if (!rejected) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 1; i <= motors; i++)
                  OutlinedButton(
                    onPressed: usable
                        ? () => widget.hub.testMotor(toy, i)
                        : null,
                    child: Text('Test motor $i'),
                  ),
              ],
            ),
            Row(
              children: [
                const Expanded(child: Text('Control motors separately')),
                Switch(
                  value: split,
                  onChanged: prefs.enabled
                      ? (value) => widget.onChanged(
                          prefs.copyWith(motorMode: value ? 'split' : 'joint'),
                        )
                      : null,
                ),
              ],
            ),
          ],
          if (split)
            for (var i = 0; i < motors; i++) ...[
              Text(
                'Motor ${i + 1}: '
                '${(_dragMotor[i] ?? prefs.powerOfMotor(i).toDouble()).round()}%',
                style: const TextStyle(fontSize: 13),
              ),
              Slider(
                value: _dragMotor[i] ?? prefs.powerOfMotor(i).toDouble(),
                max: 100,
                divisions: 20,
                onChanged: (value) => setState(() => _dragMotor[i] = value),
                onChangeEnd: (value) {
                  setState(() => _dragMotor.remove(i));
                  widget.onChanged(
                    prefs.copyWith(
                      motorPower: prefs.withMotorPower(
                        i,
                        value.round(),
                        motors,
                      ),
                    ),
                  );
                },
              ),
            ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final toy = widget.toy;
    final prefs = toy.prefs;
    final battery = toy.battery;
    final low = battery != null && battery <= lovenseLowBattery;
    final power = _dragPower ?? prefs.maxPower.toDouble();
    final usable = prefs.enabled && toy.online;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: _glassBox,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.vibration_rounded,
                color: toy.online ? accentLight(accent) : _muted,
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      toy.displayName,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      [
                        toy.model,
                        if (toy.version.isNotEmpty) 'v${toy.version}',
                        toy.online ? 'connected' : 'not connected',
                      ].join(' · '),
                      style: const TextStyle(color: _muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Rename',
                onPressed: _rename,
                icon: const Icon(Icons.edit_rounded, size: 18),
              ),
              Switch(
                value: prefs.enabled,
                onChanged: (value) =>
                    widget.onChanged(prefs.copyWith(enabled: value)),
              ),
            ],
          ),
          if (battery != null && battery >= 0) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: battery.clamp(0, 100) / 100,
                      minHeight: 6,
                      backgroundColor: SagittarixColors.glassBorder,
                      color: low ? const Color(0xFFFF8FA0) : accent,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '$battery%',
                  style: TextStyle(
                    fontSize: 12,
                    color: low ? const Color(0xFFFF8FA0) : _muted,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'Power limit: ${power.round()}%'
            '${power.round() > widget.globalLimit ? ' (global limit ${widget.globalLimit}% applies)' : ''}',
            style: const TextStyle(fontSize: 13),
          ),
          Slider(
            value: power,
            min: 10,
            max: 100,
            divisions: 18,
            label: '${power.round()}%',
            onChanged: prefs.enabled
                ? (value) => setState(() => _dragPower = value)
                : null,
            onChangeEnd: (value) {
              setState(() => _dragPower = null);
              widget.onChanged(prefs.copyWith(maxPower: value.round()));
            },
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final function in toy.functions)
                FilterChip(
                  label: Text(function),
                  selected: !prefs.disabledFunctions.contains(function),
                  onSelected: prefs.enabled
                      ? (on) => widget.onChanged(
                          prefs.copyWith(
                            disabledFunctions: on
                                ? ({...prefs.disabledFunctions}
                                    ..remove(function))
                                : {...prefs.disabledFunctions, function},
                          ),
                        )
                      : null,
                ),
              OutlinedButton.icon(
                onPressed: usable ? () => widget.hub.testToy(toy) : null,
                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                label: const Text('Test 2 s'),
              ),
            ],
          ),
          if (toy.mayHaveTwoMotors) _motors(toy, prefs, usable),
        ],
      ),
    );
  }
}

// ---- Settings: Intiface motors ----------------------------------------------

/// Devices with several motors: Intiface addresses each one directly.
class IntifaceMotorsPanel extends StatelessWidget {
  const IntifaceMotorsPanel({
    super.key,
    required this.hub,
    required this.store,
  });

  final IntifaceHub hub;
  final ToyPanelStore store;

  LovenseToyPrefs _prefs(IntifaceDevice device) =>
      store.settings.prefsFor(intifaceMotorKey(device));

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final device in hub.devices.values)
        if (device.vibrators.length >= 2)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: _glassBox,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${device.name} · ${device.vibrators.length} motors',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                for (var i = 0; i < device.vibrators.length; i++)
                  Row(
                    children: [
                      SizedBox(
                        width: 112,
                        child: Text(
                          'Motor ${i + 1}: '
                          '${_prefs(device).powerOfMotor(i)}%',
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          value: _prefs(device).powerOfMotor(i).toDouble(),
                          max: 100,
                          divisions: 20,
                          onChanged: (value) {
                            final prefs = _prefs(device);
                            store.saveToyPrefs(
                              intifaceMotorKey(device),
                              prefs.copyWith(
                                motorPower: prefs.withMotorPower(
                                  i,
                                  value.round(),
                                  device.vibrators.length,
                                ),
                              ),
                            );
                            hub.motorPrefsChanged();
                          },
                        ),
                      ),
                      TextButton(
                        onPressed: () => hub.testMotor(device, i),
                        child: const Text('Test'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
    ],
  );
}

// ---- Settings: own patterns ------------------------------------------------

/// The user's own patterns, drawn step by step.
class ToyPatternsPanel extends StatelessWidget {
  const ToyPatternsPanel({super.key, required this.store});

  final ToyPanelStore store;

  Future<void> _edit(BuildContext context, [CustomToyPattern? existing]) async {
    final saved = await showDialog<CustomToyPattern>(
      context: context,
      builder: (_) => _ToyPatternEditor(existing: existing),
    );
    if (saved == null) return;
    final patterns = store.patterns;
    store.savePatterns(
      existing == null
          ? [...patterns, saved]
          : [for (final item in patterns) item.id == saved.id ? saved : item],
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('My patterns', style: TextStyle(fontWeight: FontWeight.w700)),
      const Text(
        'Draw your own rhythm. Patterns appear in Toy control and always '
        'respect your power limits.',
        style: TextStyle(color: _muted, fontSize: 13),
      ),
      for (final pattern in store.patterns)
        Row(
          children: [
            Expanded(
              child: Text(
                '${pattern.name} · ${pattern.levels.length} steps · '
                '${pattern.stepMs} ms',
              ),
            ),
            IconButton(
              tooltip: 'Edit',
              onPressed: () => _edit(context, pattern),
              icon: const Icon(Icons.edit_rounded, size: 18),
            ),
            IconButton(
              tooltip: 'Delete',
              onPressed: () => store.savePatterns([
                for (final item in store.patterns)
                  if (item.id != pattern.id) item,
              ]),
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
            ),
          ],
        ),
      const SizedBox(height: 6),
      OutlinedButton.icon(
        onPressed: () => _edit(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New pattern'),
      ),
    ],
  );
}

class _ToyPatternEditor extends StatefulWidget {
  const _ToyPatternEditor({this.existing});

  final CustomToyPattern? existing;

  @override
  State<_ToyPatternEditor> createState() => _ToyPatternEditorState();
}

class _ToyPatternEditorState extends State<_ToyPatternEditor> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late int _stepMs = widget.existing?.stepMs ?? 400;
  late final List<int> _levels = [
    ...?widget.existing?.levels,
    if (widget.existing == null) ...List.filled(12, 50),
  ];

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _paint(Offset at, Size size) {
    final index = (at.dx / size.width * _levels.length).floor();
    if (index < 0 || index >= _levels.length) return;
    final raw = (1 - at.dy / size.height).clamp(0.0, 1.0);
    setState(() => _levels[index] = (raw * 20).round() * 5);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.existing == null ? 'New pattern' : 'Edit pattern'),
    content: SizedBox(
      width: 460,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _name,
            maxLength: 30,
            decoration: const InputDecoration(labelText: 'Name'),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 150,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = constraints.biggest;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => _paint(d.localPosition, size),
                  onPanStart: (d) => _paint(d.localPosition, size),
                  onPanUpdate: (d) => _paint(d.localPosition, size),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final level in _levels)
                        Expanded(
                          child: Container(
                            height: math.max(3, size.height * level / 100),
                            margin: const EdgeInsets.symmetric(horizontal: 1.5),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('${_levels.length} steps'),
              IconButton(
                tooltip: 'Remove step',
                onPressed: _levels.length > 2
                    ? () => setState(_levels.removeLast)
                    : null,
                icon: const Icon(Icons.remove_rounded),
              ),
              IconButton(
                tooltip: 'Add step',
                onPressed: _levels.length < 32
                    ? () => setState(() => _levels.add(50))
                    : null,
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
          Text('Step length: $_stepMs ms'),
          Slider(
            value: _stepMs.toDouble(),
            min: 100,
            max: 2000,
            divisions: 19,
            onChanged: (value) => setState(() => _stepMs = value.round()),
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
        onPressed: () => Navigator.pop(
          context,
          CustomToyPattern(
            id: widget.existing?.id ?? _patternId(),
            name: _name.text.trim().isEmpty ? 'Pattern' : _name.text.trim(),
            stepMs: _stepMs,
            levels: List.of(_levels),
          ),
        ),
        child: const Text('Save'),
      ),
    ],
  );
}
