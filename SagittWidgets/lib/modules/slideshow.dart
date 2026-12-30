import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../data/ecosystem.dart';
import 'module.dart';

const _seconds = NumberSetting(
  'seconds',
  'Change every',
  min: 4,
  max: 60,
  fallback: 8,
  unit: ' s',
);

final slideshowModule = WidgetModule(
  id: 'slideshow',
  name: 'Slideshow',
  about: 'Pictures you shared from SagittBrowser.',
  icon: Icons.photo_library_outlined,
  cols: 2,
  rows: 3,
  need: ModuleNeed.browser,
  settings: const [_seconds],
  build: (c) => SlideshowWidget(
    s: c.s,
    neutral: c.neutral,
    motion: c.motion,
    seconds: c.data.number(_seconds),
  ),
);

class SlideshowWidget extends StatefulWidget {
  const SlideshowWidget({
    super.key,
    required this.s,
    required this.neutral,
    required this.motion,
    required this.seconds,
  });

  final EcosystemState s;
  final bool neutral;
  final bool motion;
  final int seconds;

  @override
  State<SlideshowWidget> createState() => _SlideshowWidgetState();
}

class _SlideshowWidgetState extends State<SlideshowWidget> {
  Timer? _timer;
  int _i = 0;

  @override
  void didUpdateWidget(SlideshowWidget old) {
    super.didUpdateWidget(old);
    if (old.seconds != widget.seconds) {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _sync() {
    final run = widget.motion && !widget.neutral && widget.s.slides.length > 1;
    if (run && _timer == null) {
      _timer = Timer.periodic(Duration(seconds: widget.seconds), (_) => setState(() => _i++));
    } else if (!run) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _sync();
    final slides = widget.s.slides;
    final accent = Theme.of(context).colorScheme.primary;
    final item = slides.isEmpty ? null : slides[_i % slides.length];
    final Widget picture;
    if (widget.neutral) {
      picture = const Center(
        child: Icon(Icons.visibility_off_outlined, size: 30, color: SagittarixColors.muted),
      );
    } else if (item == null) {
      picture = const Center(
        child: Icon(Icons.image_outlined, size: 30, color: SagittarixColors.ink),
      );
    } else {
      final url = item.previewUrl;
      picture = Image(
        key: ValueKey(item.id),
        image: url.startsWith('http') ? NetworkImage(url) : FileImage(File(url)),
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, _, _) => const Center(
          child: Icon(Icons.broken_image_outlined, color: SagittarixColors.muted),
        ),
      );
    }
    return Column(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: widget.neutral
                      ? const [Color(0xFF1B1830), Color(0xFF1B1830)]
                      : [accent.withValues(alpha: .55), const Color(0xFF0B0A12)],
                ),
              ),
              child: AnimatedSwitcher(
                duration: Duration(milliseconds: widget.motion ? 900 : 0),
                child: picture,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                slides.isEmpty
                    ? 'No pictures'
                    : '${widget.neutral ? 'Folder' : 'Browser'} · '
                          '${_i % slides.length + 1}/${slides.length}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
