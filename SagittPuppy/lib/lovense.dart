part of 'main.dart';

// ---- Lovense: connection start ------------------------------------------------
//
// The backend (Lovense Remote's Game Mode API) and the toy settings panels
// are in sagittarix_core. Lovense's built-in presets and uploaded patterns are not
// used: they run on the toy, outside the power limits and the auto-expiring
// commands the app relies on.

final _lovense = LovenseHub(_toyHost);

/// Connects at start when the user asked for it.
void _autoConnectLovense() =>
    autoConnectLovense(_lovense, _toyHost.settings());

@visibleForTesting
Future<void> debugDisconnectLovense() => _lovense.disconnect();

@visibleForTesting
void debugUseAppData(LocalAppData data) => _readData = () => data;


/// Gives the shared toy panels in sagittarix_core this app's toy settings.
class _AppToyStore implements ToyPanelStore {
  const _AppToyStore(this.onSave);

  final ValueChanged<LocalAppData> onSave;

  @override
  ToySettings get settings => _toyHost.settings();

  @override
  List<CustomToyPattern> get patterns => _readData().customToyPatterns;

  @override
  void saveToyPrefs(String key, LovenseToyPrefs prefs) => onSave(
    _readData().copyWith(
      lovenseToyPrefs: {..._readData().lovenseToyPrefs, key: prefs},
    ),
  );

  @override
  void saveAutoConnect(bool value) =>
      onSave(_readData().copyWith(lovenseAutoConnect: value));

  @override
  void savePatterns(List<CustomToyPattern> patterns) =>
      onSave(_readData().copyWith(customToyPatterns: patterns));
}


// ---- Training: what the toy does in each mode -------------------------------

enum _TrainerToyLink {
  off('Off', 'The toy stays still.'),
  pulse('Pulse', 'A short pulse on every beat or rep.'),
  accent('Accent', 'Every fourth beat hits harder.'),
  build('Build up', 'Gets stronger as you approach the target.'),
  steady('Steady', 'Runs constantly.'),
  wave('Waves', 'Rises and falls slowly.'),
  tease('Tease', 'Random bursts and pauses.'),
  ramp('Ramp', 'Climbs for a minute after each cool-down.'),
  milestone('Every 10', 'A long burst every ten reps.'),
  cue('Gentle cue', 'A soft pulse when the phase changes.');

  const _TrainerToyLink(this.title, this.hint);
  final String title;
  final String hint;
}

List<_TrainerToyLink> _trainerToyLinks(String mode) => switch (mode) {
  'beat' => const [
    _TrainerToyLink.off,
    _TrainerToyLink.pulse,
    _TrainerToyLink.accent,
    _TrainerToyLink.build,
  ],
  'hold' => const [
    _TrainerToyLink.off,
    _TrainerToyLink.steady,
    _TrainerToyLink.build,
    _TrainerToyLink.wave,
    _TrainerToyLink.tease,
  ],
  'count' => const [
    _TrainerToyLink.off,
    _TrainerToyLink.pulse,
    _TrainerToyLink.build,
    _TrainerToyLink.milestone,
  ],
  'edge' => const [
    _TrainerToyLink.off,
    _TrainerToyLink.steady,
    _TrainerToyLink.ramp,
    _TrainerToyLink.tease,
  ],
  'pelvic' => const [_TrainerToyLink.off, _TrainerToyLink.cue],
  'mantra' => const [_TrainerToyLink.off, _TrainerToyLink.pulse],
  _ => const [_TrainerToyLink.off],
};

_TrainerToyLink _savedTrainerToyLink(String mode) {
  final options = _trainerToyLinks(mode);
  final saved = _readData().trainerToyLinks[mode];
  for (final option in options) {
    if (option.name == saved) return option;
  }
  return switch (mode) {
    'beat' => _TrainerToyLink.pulse,
    'edge' => _TrainerToyLink.steady,
    _ => _TrainerToyLink.off,
  };
}

LocalAppData _withTrainerToyLink(String mode, _TrainerToyLink link) =>
    _readData().copyWith(
      trainerToyLinks: {..._readData().trainerToyLinks, mode: link.name},
    );

/// Toy options shown before a training starts.
class _TrainerToySetup extends StatelessWidget {
  const _TrainerToySetup({
    required this.mode,
    required this.link,
    required this.power,
    required this.onLink,
    required this.onPower,
    required this.onPowerEnd,
  });

  final String mode;
  final _TrainerToyLink link;
  final double power;
  final ValueChanged<_TrainerToyLink> onLink;
  final ValueChanged<double> onPower;
  final ValueChanged<double> onPowerEnd;

  @override
  Widget build(BuildContext context) {
    if (!_readData().devicesEnabled) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: _toys,
      builder: (context, _) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: SizedBox(
          width: 460,
          child: Column(
            children: [
              const Text('Toy', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              if (!_toys.connected)
                Text(
                  '${_toys.label} is not connected. Connect it in Settings → '
                  'Devices.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _muted),
                )
              else ...[
                _PillTabs<_TrainerToyLink>(
                  value: link,
                  options: {
                    for (final option in _trainerToyLinks(mode))
                      option: option.title,
                  },
                  onChanged: onLink,
                ),
                const SizedBox(height: 6),
                Text(
                  link.hint,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
                if (link != _TrainerToyLink.off)
                  _TrainerToyPower(
                    power: power,
                    onChanged: onPower,
                    onChangeEnd: onPowerEnd,
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TrainerToyPower extends StatelessWidget {
  const _TrainerToyPower({
    required this.power,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final double power;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(
        width: 150,
        child: Text(
          'Toy strength ${(power * 100).round()}%',
          style: const TextStyle(fontSize: 13),
        ),
      ),
      Expanded(
        child: Slider(
          value: power,
          min: .1,
          divisions: 9,
          onChanged: onChanged,
          onChangeEnd: onChangeEnd,
        ),
      ),
    ],
  );
}
