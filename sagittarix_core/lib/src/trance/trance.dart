import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../sagittarix_core.dart';
import '../dom/dom_commands.dart' show DomMedia, formatDomMinutes;
import '../library/library.dart' show libraryHost;
import '../library/webdav.dart';
import '../toys/toy_safety.dart';

/// The longest session; the Dom cannot order more either.
const tranceMaxMinutes = 60;

/// What one trance session plays.
class TranceSettings {
  const TranceSettings({
    this.minutes = 10,
    this.mantras = const [],
    this.speak = true,
    this.spiral = true,
    this.toy = false,
    this.media,
    this.mantraSeconds = 10,
  });

  final int minutes;

  /// Shown (and read aloud) in turn; the first one is typed at the end.
  final List<String> mantras;
  final bool speak;
  final bool spiral;
  final bool toy;

  /// A video or audio file from the Library under everything else.
  final DomMedia? media;

  /// How long each mantra stays.
  final int mantraSeconds;

  String get finalMantra => mantras.isEmpty ? '' : mantras.first;
}

/// How a session went.
class TranceResult {
  const TranceResult({
    required this.plannedMinutes,
    required this.seconds,
    required this.completed,
    required this.mantra,
    required this.typed,
  });

  final int plannedMinutes;
  final int seconds;

  /// Ran to the end (not stopped, no panic).
  final bool completed;
  final String mantra;
  final String typed;

  double get accuracy => mantraAccuracy(mantra, typed);

  /// 1 XP a full minute (max 30), +10 for typing the mantra back right.
  /// Nothing for a session that was stopped.
  int get xp => !completed
      ? 0
      : math.min(30, plannedMinutes) + (accuracy >= .9 ? 10 : 0);

  /// How it reads in the logs and for the Dom.
  String get summary => completed
      ? 'Trance ${formatDomMinutes(plannedMinutes)} · mantra '
            '${(accuracy * 100).round()}%'
      : 'Trance stopped after ${formatDomMinutes(seconds ~/ 60)}';
}

String _normalize(String text) => text
    .toLowerCase()
    .replaceAll(RegExp(r"[^\p{L}\p{N}\s']", unicode: true), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// How close [typed] is to [expected] (0–1), ignoring case, punctuation and
/// extra spaces.
double mantraAccuracy(String expected, String typed) {
  final a = _normalize(expected), b = _normalize(typed);
  if (a.isEmpty) return b.isEmpty ? 1 : 0;
  final longest = math.max(a.length, b.length);
  return (1 - _distance(a, b) / longest).clamp(0.0, 1.0);
}

int _distance(String a, String b) {
  var row = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final next = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      next[j] = math.min(
        math.min(next[j - 1] + 1, row[j] + 1),
        row[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1),
      );
    }
    row = next;
  }
  return row[b.length];
}

/// Toy level at [t] into a session: a slow 8 s swell between a quarter and
/// all of [cap], like breathing in and out.
double tranceToyLevel(Duration t, double cap) {
  final phase = (t.inMilliseconds % 8000) / 8000;
  return cap * (.25 + .75 * (.5 - .5 * math.cos(2 * math.pi * phase)));
}

const _warnedKey = 'sagittarix_trance_spiral_warned';

/// Shown once before the first spiral.
const tranceSpiralWarning =
    'The spiral turns slowly and never flashes. Still: if you have '
    'epilepsy or get dizzy from moving patterns, turn the spiral off. '
    'Stop ends the session at any time, and your panic always works.';

/// Opens the trance setup. [mantras] are the app's suggestions; a Dom order
/// passes [orderedMinutes] and [orderedMantra], which the sub cannot change.
/// [speak] reads a mantra aloud. Returns null when the sub leaves the setup.
Future<TranceResult?> openTrance(
  BuildContext context, {
  required List<String> mantras,
  required List<DomMedia> media,
  required Future<void> Function(String text) speak,
  required Future<void> Function() stopSpeaking,
  bool toysAvailable = false,
  int? orderedMinutes,
  String? orderedMantra,
  String domName = 'Your Dom',
}) => Navigator.of(context).push<TranceResult>(
  MaterialPageRoute(
    builder: (_) => Theme(
      data: Theme.of(context),
      child: _TranceSetupPage(
        mantras: mantras,
        media: media,
        speak: speak,
        stopSpeaking: stopSpeaking,
        toysAvailable: toysAvailable,
        orderedMinutes: orderedMinutes,
        orderedMantra: orderedMantra,
        domName: domName,
      ),
    ),
  ),
);

class _TranceSetupPage extends StatefulWidget {
  const _TranceSetupPage({
    required this.mantras,
    required this.media,
    required this.speak,
    required this.stopSpeaking,
    required this.toysAvailable,
    required this.orderedMinutes,
    required this.orderedMantra,
    required this.domName,
  });

  final List<String> mantras;
  final List<DomMedia> media;
  final Future<void> Function(String text) speak;
  final Future<void> Function() stopSpeaking;
  final bool toysAvailable;
  final int? orderedMinutes;
  final String? orderedMantra;
  final String domName;

  @override
  State<_TranceSetupPage> createState() => _TranceSetupPageState();
}

class _TranceSetupPageState extends State<_TranceSetupPage> {
  late int _minutes = (widget.orderedMinutes ?? 10).clamp(1, tranceMaxMinutes);
  late final _mantras = TextEditingController(
    text: [?widget.orderedMantra, ...widget.mantras.take(3)].join('\n'),
  );
  bool _speak = true;
  bool _spiral = true;
  late bool _toy = widget.toysAvailable;
  DomMedia? _media;

  bool get _ordered => widget.orderedMinutes != null;

  @override
  void dispose() {
    _mantras.dispose();
    super.dispose();
  }

  List<String> get _lines => [
    for (final l in _mantras.text.split('\n'))
      if (l.trim().isNotEmpty) l.trim(),
  ];

  Future<void> _start() async {
    final lines = _lines;
    if (lines.isEmpty) return;
    if (_spiral && !await _spiralWarningAccepted()) return;
    if (!mounted) return;
    final settings = TranceSettings(
      minutes: _minutes,
      mantras: lines,
      speak: _speak,
      spiral: _spiral,
      toy: _toy && widget.toysAvailable,
      media: _media,
    );
    final result = await Navigator.of(context).push<TranceResult>(
      MaterialPageRoute(
        builder: (_) => Theme(
          data: Theme.of(context),
          child: TranceSessionPage(
            settings: settings,
            speak: widget.speak,
            stopSpeaking: widget.stopSpeaking,
          ),
        ),
      ),
    );
    if (mounted) Navigator.of(context).pop(result);
  }

  /// The spiral moves slowly and never flashes, but a first warning still
  /// belongs in front of it.
  Future<bool> _spiralWarningAccepted() async {
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_warnedKey) == true) return true;
    } catch (_) {}
    if (!mounted) return false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Before you go under'),
        content: const Text(tranceSpiralWarning),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('I understand'),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        await prefs?.setBool(_warnedKey, true);
      } catch (_) {}
    }
    return ok == true;
  }

  @override
  Widget build(BuildContext context) {
    final ready = _lines.isNotEmpty;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            libraryHost.dragArea(
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  const Expanded(
                    child: Text(
                      'Trance',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (libraryHost.desktop) libraryHost.windowControls(),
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
                        children: _setup(context, ready),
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

  List<Widget> _setup(BuildContext context, bool ready) => [
    Text(
      _ordered
          ? '${widget.domName} sends you under for '
                '${formatDomMinutes(_minutes)}. Sink, listen, and type the '
                'first mantra back when you surface.'
          : 'Sink into the spiral, let the mantras fill your head, and type '
                'the first one back when you surface. Full session: 1 XP a '
                'minute (max 30), +10 if you get the mantra right.',
      style: const TextStyle(color: SagittarixColors.muted),
    ),
    const SizedBox(height: 16),
    const Text('Length', style: TextStyle(fontWeight: FontWeight.w700)),
    const SizedBox(height: 8),
    if (_ordered)
      AccentTag(label: '${formatDomMinutes(_minutes)} · set by ${widget.domName}')
    else
      SegmentedButton<int>(
        // No tick: with it "10 min" wraps onto two lines on a phone.
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: 5, label: Text('5 min')),
          ButtonSegment(value: 10, label: Text('10 min')),
          ButtonSegment(value: 20, label: Text('20 min')),
          ButtonSegment(value: 30, label: Text('30 min')),
        ],
        selected: {_minutes},
        onSelectionChanged: (v) => setState(() => _minutes = v.first),
      ),
    const SizedBox(height: 16),
    TextField(
      controller: _mantras,
      minLines: 2,
      maxLines: 6,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        labelText: 'Mantras, one per line',
        helperText: _ordered && widget.orderedMantra != null
            ? 'The first line is your Dom\'s. You type it back at the end.'
            : 'The first line is the one you type back at the end.',
      ),
    ),
    const SizedBox(height: 16),
    DropdownButtonFormField<DomMedia?>(
      initialValue: _media,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Underneath (from your Library)'),
      items: [
        const DropdownMenuItem(value: null, child: Text('Nothing, just the voice')),
        for (final m in widget.media)
          DropdownMenuItem(
            value: m,
            child: Text(m.title, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) => setState(() => _media = v),
    ),
    Material(
      type: MaterialType.transparency,
      child: Column(
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Read the mantras aloud'),
            value: _speak,
            onChanged: (v) => setState(() => _speak = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Spiral'),
            subtitle: const Text('Turns slowly, never flashes.'),
            value: _spiral,
            onChanged: (v) => setState(() => _spiral = v),
          ),
          if (widget.toysAvailable)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Toy breathes with you'),
              subtitle: const Text('A slow swell, never above your limit.'),
              value: _toy,
              onChanged: (v) => setState(() => _toy = v),
            ),
        ],
      ),
    ),
    const SizedBox(height: 12),
    FilledButton.icon(
      onPressed: ready ? _start : null,
      icon: const Icon(Icons.blur_on_rounded),
      label: const Text('Go under'),
    ),
  ];
}

/// The session itself: full screen, then the mantra test.
class TranceSessionPage extends StatefulWidget {
  const TranceSessionPage({
    super.key,
    required this.settings,
    required this.speak,
    required this.stopSpeaking,
  });

  final TranceSettings settings;
  final Future<void> Function(String text) speak;
  final Future<void> Function() stopSpeaking;

  @override
  State<TranceSessionPage> createState() => _TranceSessionPageState();
}

class _TranceSessionPageState extends State<TranceSessionPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  );
  final _clock = Stopwatch()..start();
  final _typed = TextEditingController();
  Timer? _tick;
  Player? _player;
  VideoController? _video;
  int _mantra = 0;
  bool _surfaced = false;
  bool _ended = false;

  TranceSettings get _s => widget.settings;
  Duration get _planned => Duration(minutes: _s.minutes);

  @override
  void initState() {
    super.initState();
    if (_s.spiral && sagittarixMotion) _spin.repeat();
    ToySafety.signal.addListener(_safeStop);
    keepScreenOn(true);
    _openMedia();
    _say();
    var lastMantra = Duration.zero;
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted || _surfaced) return;
      final t = _clock.elapsed;
      if (t >= _planned) {
        _surface();
        return;
      }
      if (_s.toy) {
        final cap = ToySafety.active ? 0.0 : libraryHost.toyCap();
        libraryHost.toys.vibrate(tranceToyLevel(t, cap));
      }
      if (t - lastMantra >= Duration(seconds: _s.mantraSeconds)) {
        lastMantra = t;
        setState(() => _mantra = (_mantra + 1) % _s.mantras.length);
        _say();
      }
      setState(() {});
    });
  }

  Future<void> _openMedia() async {
    final media = _s.media;
    if (media == null) return;
    if (!media.path.startsWith('http') && !File(media.path).existsSync()) {
      return;
    }
    try {
      final player = Player();
      _player = player;
      _video = VideoController(player);
      await player.setPlaylistMode(PlaylistMode.single);
      await loadWebDavLogins();
      await player.open(
        Media(media.path, httpHeaders: webDavHeaders(media.path)),
      );
      if (mounted) setState(() {});
    } catch (_) {
      // The session goes on without it.
    }
  }

  void _say() {
    if (_s.speak && !ToySafety.active) {
      unawaited(widget.speak(_s.mantras[_mantra]).catchError((Object _) {}));
    }
  }

  void _quiet() {
    keepScreenOn(false);
    _tick?.cancel();
    _spin.stop();
    if (_s.toy) libraryHost.toys.vibrate(0);
    unawaited(_player?.pause());
    unawaited(widget.stopSpeaking().catchError((Object _) {}));
  }

  /// Panic or lock: everything stops at once and the session counts as
  /// stopped.
  void _safeStop() => _stop();

  void _surface() {
    _quiet();
    setState(() => _surfaced = true);
  }

  void _stop() {
    if (_ended) return;
    _ended = true;
    _quiet();
    if (mounted) {
      Navigator.of(context).pop(
        TranceResult(
          plannedMinutes: _s.minutes,
          seconds: _clock.elapsed.inSeconds,
          completed: false,
          mantra: _s.finalMantra,
          typed: '',
        ),
      );
    }
  }

  void _finish() {
    if (_ended) return;
    _ended = true;
    Navigator.of(context).pop(
      TranceResult(
        plannedMinutes: _s.minutes,
        seconds: _planned.inSeconds,
        completed: true,
        mantra: _s.finalMantra,
        typed: _typed.text,
      ),
    );
  }

  @override
  void dispose() {
    ToySafety.signal.removeListener(_safeStop);
    _quiet();
    _player?.dispose();
    _spin.dispose();
    _typed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final left = _planned - _clock.elapsed;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _surfaced ? _finish() : _stop();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (_video case final video?)
              Opacity(
                opacity: _s.spiral ? .55 : 1,
                child: Video(controller: video, controls: NoVideoControls),
              ),
            if (_s.spiral && !_surfaced)
              AnimatedBuilder(
                animation: _spin,
                builder: (context, _) => CustomPaint(
                  painter: SpiralPainter(_spin.value, accent),
                ),
              ),
            SafeArea(child: _surfaced ? _test(context) : _session(left)),
          ],
        ),
      ),
    );
  }

  Widget _session(Duration left) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Text(
              left.isNegative
                  ? ''
                  : '${left.inMinutes}:${(left.inSeconds % 60).toString().padLeft(2, '0')}',
              style: const TextStyle(color: Colors.white38),
            ),
            const Spacer(),
            FilledButton.tonalIcon(
              onPressed: _stop,
              icon: const Icon(Icons.stop_rounded),
              label: const Text('Stop'),
            ),
          ],
        ),
      ),
      Expanded(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: AnimatedSwitcher(
              duration: sagittarixMs(1200),
              child: Text(
                _s.mantras[_mantra],
                key: ValueKey(_mantra),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  shadows: [Shadow(blurRadius: 18)],
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _test(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Wake up slowly. What were you told?',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Type the first mantra from memory.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white60),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _typed,
              autofocus: true,
              minLines: 1,
              maxLines: 3,
              style: const TextStyle(color: Colors.white),
              onSubmitted: (_) => _finish(),
              decoration: const InputDecoration(labelText: 'Mantra'),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _finish, child: const Text('Done')),
          ],
        ),
      ),
    ),
  );
}

/// Four arms of a slowly turning spiral. Only rotation, no flashing.
class SpiralPainter extends CustomPainter {
  SpiralPainter(this.turn, this.color);

  final double turn;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final reach = size.longestSide * .75;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.shortestSide / 28
      ..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: .55);
    for (var arm = 0; arm < 4; arm++) {
      final path = Path();
      final start = turn * 2 * math.pi + arm * math.pi / 2;
      for (var a = 0.0; a < 6 * math.pi; a += .08) {
        final r = reach * a / (6 * math.pi);
        final p = center + Offset(math.cos(start + a), math.sin(start + a)) * r;
        a == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(SpiralPainter old) =>
      old.turn != turn || old.color != color;
}
