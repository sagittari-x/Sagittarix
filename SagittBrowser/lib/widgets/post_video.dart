import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../api/booru_client.dart';
import '../data/library_store.dart';
import '../data/offline_library.dart';
import '../models/post.dart';

/// The video of a post, played in the app once the user asks for it. It is
/// laid over the post's thumbnail and sized like it, so the space around the
/// video still belongs to the viewer. Videos the app can't play (or that
/// fail) are offered to an external player.
class PostVideo extends StatefulWidget {
  const PostVideo({
    super.key,
    required this.post,
    required this.active,
    required this.togglePlayback,
    required this.onOpenExternally,
    this.onLength,
  });

  final Post post;

  /// Called with the video's length once it is known (the slideshow waits
  /// for it).
  final ValueChanged<Duration>? onLength;

  /// False while another post is on screen: playback pauses.
  final bool active;

  /// Fires when the viewer's play/pause key is pressed.
  final Listenable togglePlayback;
  final VoidCallback onOpenExternally;

  @override
  State<PostVideo> createState() => _PostVideoState();
}

class _PostVideoState extends State<PostVideo> {
  Player? _player;
  VideoController? _controller;
  StreamSubscription<String>? _errors;
  StreamSubscription<Duration>? _duration;
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    widget.togglePlayback.addListener(_onToggle);
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoplay());
  }

  /// Starts the video by itself when that is switched on.
  void _autoplay() {
    if (!mounted || !widget.active || _player != null || _failed) return;
    if (widget.post.playableVideoUrl == null) return;
    if (LibraryScope.read(context).videoAutoplay) _start();
  }

  @override
  void didUpdateWidget(PostVideo old) {
    super.didUpdateWidget(old);
    if (old.togglePlayback != widget.togglePlayback) {
      old.togglePlayback.removeListener(_onToggle);
      widget.togglePlayback.addListener(_onToggle);
    }
    if (old.active && !widget.active) _player?.pause();
    if (!old.active && widget.active) {
      if (_player != null && LibraryScope.read(context).videoAutoplay) {
        _player!.play();
      } else {
        _autoplay();
      }
    }
  }

  @override
  void dispose() {
    widget.togglePlayback.removeListener(_onToggle);
    _errors?.cancel();
    _duration?.cancel();
    _player?.dispose();
    super.dispose();
  }

  void _onToggle() {
    if (!widget.active) return;
    final player = _player;
    if (player != null) {
      player.playOrPause();
    } else if (widget.post.playableVideoUrl != null) {
      _start();
    }
  }

  Future<void> _start() async {
    setState(() => _failed = false);
    try {
      final player = Player();
      _player = player;
      _controller = VideoController(player);
      _errors = player.stream.error.listen((message) {
        debugPrint('SagittBrowser: video error: $message');
        // Later errors can be momentary; the video keeps playing through them.
        if (!_ready) _fail();
      });
      _duration = player.stream.duration.listen((d) {
        if (d > Duration.zero && !_ready && mounted) {
          setState(() => _ready = true);
          widget.onLength?.call(d);
        }
      });
      setState(() {});
      final store = LibraryScope.read(context);
      await player.setPlaylistMode(
        store.videoLoop ? PlaylistMode.single : PlaylistMode.none,
      );
      await player.setVolume(store.videoMuted ? 0 : 100);
      await player.setRate(store.videoSpeed);
      final url = widget.post.playableVideoUrl!;
      // A video of an offline folder plays from disk.
      final local = OfflineLibrary.instance?.localFor(url);
      await player.open(
        local != null
            ? Media(local.path)
            : Media(url, httpHeaders: requestHeaders),
        play: widget.active,
      );
    } catch (e) {
      debugPrint('SagittBrowser: could not start the video: $e');
      _fail();
    }
  }

  void _fail() {
    final player = _player;
    _errors?.cancel();
    _duration?.cancel();
    _player = null;
    _controller = null;
    player?.dispose();
    if (mounted) {
      setState(() {
        _ready = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final player = _player;
    if (controller == null || player == null) return _startButton();
    final post = widget.post;
    final video = Video(
      controller: controller,
      controls: NoVideoControls,
      fit: BoxFit.contain,
      fill: Colors.transparent,
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        Center(
          child: post.width > 0 && post.height > 0
              ? AspectRatio(aspectRatio: post.width / post.height, child: video)
              : video,
        ),
        if (!_ready)
          const Center(child: CircularProgressIndicator())
        else
          Positioned(
            left: 12,
            right: 12,
            bottom: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    // The viewer's arrow keys must keep changing posts.
                    child: ExcludeFocus(child: _VideoBar(player: player)),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _startButton() {
    final playable = widget.post.playableVideoUrl != null;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_failed) ...[
            const Text(
              'This video could not be played here.',
              style: TextStyle(color: SagittarixColors.ink),
            ),
            const SizedBox(height: 12),
          ],
          NeonPulse(
            radius: 14,
            intensity: 1.2,
            child: FilledButton.icon(
              onPressed: playable && !_failed
                  ? _start
                  : widget.onOpenExternally,
              icon: Icon(
                playable && !_failed
                    ? Icons.play_arrow_rounded
                    : Icons.open_in_new_rounded,
              ),
              label: Text(
                playable && !_failed ? 'Play video' : 'Open in another app',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Play/pause, position and sound of a running video.
class _VideoBar extends StatefulWidget {
  const _VideoBar({required this.player});

  final Player player;

  @override
  State<_VideoBar> createState() => _VideoBarState();
}

class _VideoBarState extends State<_VideoBar> {
  final _subscriptions = <StreamSubscription<Object>>[];
  late bool _playing = widget.player.state.playing;
  late Duration _position = widget.player.state.position;
  late Duration _duration = widget.player.state.duration;
  late double _volume = widget.player.state.volume;

  /// Slider position while it is being dragged, in milliseconds.
  double? _dragging;

  @override
  void initState() {
    super.initState();
    final s = widget.player.stream;
    _subscriptions.addAll([
      s.playing.listen((v) => setState(() => _playing = v)),
      s.position.listen((v) => setState(() => _position = v)),
      s.duration.listen((v) => setState(() => _duration = v)),
      s.volume.listen((v) => setState(() => _volume = v)),
    ]);
  }

  @override
  void dispose() {
    for (final s in _subscriptions) {
      s.cancel();
    }
    super.dispose();
  }

  static String _speed(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';

  static String _time(Duration d) {
    final seconds = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '${d.inMinutes}:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    final total = _duration.inMilliseconds.toDouble();
    final value = (_dragging ?? _position.inMilliseconds.toDouble()).clamp(
      0.0,
      total > 0 ? total : 1.0,
    );
    final muted = _volume == 0;
    return FrostedPanel(
      radius: SagittarixShapes.radius,
      border: Border.all(color: SagittarixColors.glassBorder),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: [
            IconButton(
              tooltip: _playing ? 'Pause (Space)' : 'Play (Space)',
              icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
              onPressed: player.playOrPause,
            ),
            Text(
              _time(Duration(milliseconds: value.round())),
              style: const TextStyle(fontSize: 12),
            ),
            Expanded(
              child: Slider(
                max: total > 0 ? total : 1,
                value: value,
                onChanged: total > 0
                    ? (v) => setState(() => _dragging = v)
                    : null,
                onChangeEnd: (v) async {
                  await player.seek(Duration(milliseconds: v.round()));
                  if (mounted) setState(() => _dragging = null);
                },
              ),
            ),
            Text(_time(_duration), style: const TextStyle(fontSize: 12)),
            PopupMenuButton<double>(
              tooltip: 'Speed',
              initialValue: player.state.rate,
              onSelected: (v) {
                player.setRate(v);
                LibraryScope.read(context).videoSpeed = v;
                setState(() {});
              },
              itemBuilder: (_) => [
                for (final v in LibraryStore.videoSpeeds)
                  CheckedPopupMenuItem(
                    value: v,
                    checked: v == player.state.rate,
                    child: Text('${_speed(v)}×'),
                  ),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  '${_speed(player.state.rate)}×',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: muted ? 'Unmute' : 'Mute',
              icon: Icon(muted ? Icons.volume_off : Icons.volume_up),
              onPressed: () {
                player.setVolume(muted ? 100 : 0);
                // The next videos start the same way.
                LibraryScope.read(context).videoMuted = !muted;
              },
            ),
          ],
        ),
      ),
    );
  }
}
