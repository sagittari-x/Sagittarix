// Borderless desktop window shared by Sagittarix apps (same as Good Boy):
// the system title bar is hidden and the app draws its own drag area and
// glass window controls.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'sagittarix_theme.dart';

/// True on desktop platforms where we draw our own window chrome.
bool get sagittarixDesktop =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

bool _windowReady = false;

/// Call before `runApp`. Never blocks the first frame for long.
Future<void> initSagittarixWindow() async {
  if (!sagittarixDesktop) return;
  try {
    await windowManager.ensureInitialized().timeout(const Duration(seconds: 3));
    _windowReady = true;
  } catch (_) {
    // Fall back to the normal system window.
  }
}

/// Brings the app's window to the front (e.g. when SagittWidgets asks).
Future<void> showSagittarixWindow() async {
  if (!_windowReady) return;
  await windowManager.show();
  await windowManager.focus();
}

/// Call after `runApp`: hides the title bar and maximises once a frame exists.
void styleSagittarixWindow({Size minimumSize = const Size(900, 600)}) {
  if (!_windowReady) return;
  WidgetsBinding.instance.addPostFrameCallback(
    (_) => Future<void>.delayed(const Duration(milliseconds: 150), () async {
      try {
        await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
        await windowManager.setMinimumSize(minimumSize);
        await windowManager.maximize();
        await windowManager.focus();
      } catch (_) {
        // Keep the default frame if styling fails.
      }
    }),
  );
}

Future<void> toggleSagittarixFullScreen() async {
  if (!_windowReady) return;
  await windowManager.setFullScreen(!await windowManager.isFullScreen());
}

/// Area that drags the window; double-click toggles maximise.
class WindowDragArea extends StatelessWidget {
  const WindowDragArea({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      _windowReady ? DragToMoveArea(child: child) : child;
}

/// Glass pill with minimise / maximise / full screen / close.
class WindowControls extends StatefulWidget {
  const WindowControls({super.key});

  @override
  State<WindowControls> createState() => _WindowControlsState();
}

class _WindowControlsState extends State<WindowControls> with WindowListener {
  bool _maximized = true;

  @override
  void initState() {
    super.initState();
    if (!_windowReady) return;
    windowManager.addListener(this);
    windowManager.isMaximized().then((v) {
      if (mounted) setState(() => _maximized = v);
    });
  }

  @override
  void dispose() {
    if (_windowReady) windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void onWindowMaximize() => setState(() => _maximized = true);

  @override
  void onWindowUnmaximize() => setState(() => _maximized = false);

  @override
  Widget build(BuildContext context) {
    if (!_windowReady) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: SagittarixColors.glass,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: SagittarixColors.glassBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _WindowButton(
            tooltip: 'Minimize',
            icon: Icons.remove_rounded,
            onPressed: windowManager.minimize,
          ),
          _WindowButton(
            tooltip: _maximized ? 'Restore' : 'Maximize',
            icon: _maximized
                ? Icons.filter_none_rounded
                : Icons.crop_square_rounded,
            iconSize: _maximized ? 14 : 16,
            onPressed: () async {
              if (await windowManager.isMaximized()) {
                await windowManager.unmaximize();
              } else {
                await windowManager.maximize();
              }
            },
          ),
          const _WindowButton(
            tooltip: 'Full screen (F11)',
            icon: Icons.fullscreen_rounded,
            onPressed: toggleSagittarixFullScreen,
          ),
          _WindowButton(
            tooltip: 'Close',
            icon: Icons.close_rounded,
            danger: true,
            onPressed: windowManager.close,
          ),
        ],
      ),
    );
  }
}

class _WindowButton extends StatefulWidget {
  const _WindowButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.iconSize = 16,
    this.danger = false,
  });

  final String tooltip;
  final IconData icon;
  final FutureOr<void> Function() onPressed;
  final double iconSize;
  final bool danger;

  @override
  State<_WindowButton> createState() => _WindowButtonState();
}

class _WindowButtonState extends State<_WindowButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final hoverColor = widget.danger
        ? const Color(0xFFE5484D)
        : const Color(0x1FFFFFFF);
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: sxMs(120),
            width: 40,
            height: 32,
            decoration: BoxDecoration(
              color: _hover ? hoverColor : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(
              widget.icon,
              size: widget.iconSize,
              color: _hover && widget.danger
                  ? Colors.white
                  : SagittarixColors.ink,
            ),
          ),
        ),
      ),
    );
  }
}

/// Top bar for pushed pages: back button, draggable title, window controls.
class SagittarixTopBar extends StatelessWidget implements PreferredSizeWidget {
  const SagittarixTopBar({
    super.key,
    required this.title,
    this.actions = const [],
  });

  final String title;
  final List<Widget> actions;

  @override
  Size get preferredSize => const Size.fromHeight(68);

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: SizedBox(
      height: 68,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Row(
          children: [
            if (Navigator.of(context).canPop()) ...[
              IconButton.outlined(
                tooltip: 'Back (Esc)',
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: WindowDragArea(
                child: SizedBox(
                  height: 56,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: SagittarixColors.ink,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            ...actions,
            if (sagittarixDesktop) ...[
              const SizedBox(width: 12),
              const WindowControls(),
            ],
          ],
        ),
      ),
    ),
  );
}

/// Accent pill for small stats in the top bar (as in Good Boy).
class StatPill extends StatelessWidget {
  const StatPill({super.key, required this.label, this.icon});

  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: accent.withValues(alpha: .45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: accentLight(accent)),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: const TextStyle(
              color: SagittarixColors.ink,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
