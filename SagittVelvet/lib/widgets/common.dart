import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../app/scope.dart';
import '../app/velvet_theme.dart';
import '../models/models.dart';
import 'photo_view.dart';

/// Generated Sagittarix artwork (ComfyUI, violet neon on black).
abstract final class VelvetArt {
  static const appIcon = 'assets/art/app_icon.png';
  static const search = 'assets/art/empty_search.png';
  static const favorites = 'assets/art/empty_favorites.png';
  static const messages = 'assets/art/empty_messages.png';
  static const meetups = 'assets/art/empty_meetups.png';
  static const quiet = 'assets/art/empty_quiet.png';
}

/// App icon and name, as in the other Sagittarix apps.
class VelvetBrand extends StatelessWidget {
  const VelvetBrand({super.key, this.iconSize = 40, this.fontSize = 20});

  final double iconSize;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        NeonPulse(
          radius: 12,
          intensity: .8,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.asset(
              VelvetArt.appIcon,
              width: iconSize,
              height: iconSize,
              filterQuality: FilterQuality.medium,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  text: 'Sagitt',
                  children: [
                    TextSpan(
                      text: '.',
                      style: TextStyle(color: accent),
                    ),
                    const TextSpan(text: 'Velvet'),
                  ],
                ),
                maxLines: 1,
                style: TextStyle(
                  color: SagittarixColors.ink,
                  fontSize: fontSize,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.4,
                ),
              ),
              const Text(
                'sagittarix ecosystem',
                maxLines: 1,
                style: TextStyle(color: SagittarixColors.muted, fontSize: 11),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Glass card with a glowing dot and a small caps title.
class GlassSection extends StatelessWidget {
  const GlassSection({
    super.key,
    required this.title,
    required this.children,
    this.trailing,
    this.order = 0,
  });

  final String title;
  final List<Widget> children;
  final Widget? trailing;
  final int order;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Reveal(
        order: order,
        child: SizedBox(
          width: double.infinity,
          child: GlassBox(
            blur: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      margin: const EdgeInsets.only(right: 10),
                      decoration: BoxDecoration(
                        color: accent,
                        shape: BoxShape.circle,
                        boxShadow: accentGlow(accent, .9, 10),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        title.toUpperCase(),
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(letterSpacing: 1.4),
                      ),
                    ),
                    ?trailing,
                  ],
                ),
                const SizedBox(height: 12),
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class StatusDot extends StatelessWidget {
  const StatusDot({super.key, required this.online, this.size = 8});

  final bool online;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: online ? VelvetColors.online : SagittarixColors.muted,
      boxShadow: online
          ? [
              BoxShadow(
                color: VelvetColors.online.withValues(alpha: .6),
                blurRadius: 8,
              ),
            ]
          : null,
    ),
  );
}

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.profile,
    this.size = 44,
    this.showStatus = true,
  });

  final Profile profile;
  final double size;
  final bool showStatus;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Stack(
      children: [
        Positioned.fill(
          child: ClipOval(
            child: PhotoView(
              photo: profile.mainPhoto,
              alignment: const Alignment(0, -.5),
            ),
          ),
        ),
        if (showStatus && profile.online)
          Positioned(
            right: size * .02,
            bottom: size * .02,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(
                color: VelvetColors.surface,
                shape: BoxShape.circle,
              ),
              child: const StatusDot(online: true),
            ),
          ),
      ],
    ),
  );
}

class VelvetTag extends StatelessWidget {
  const VelvetTag(this.label, {super.key, this.icon});

  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: SagittarixColors.glass,
      borderRadius: BorderRadius.circular(99),
      border: Border.all(color: SagittarixColors.glassBorder),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: VelvetColors.neon),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12.5),
          ),
        ),
      ],
    ),
  );
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: const TextStyle(
      color: SagittarixColors.muted,
      fontSize: 11,
      fontWeight: FontWeight.w600,
      letterSpacing: 1.8,
    ),
  );
}

/// One line under the top bar, which already shows the section title.
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, this.subtitle, this.trailing});

  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          subtitle ?? '',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
      if (trailing != null) ...[const SizedBox(width: 12), trailing!],
    ],
  );
}

/// Illustrated empty state: artwork melting into the backdrop, a neon title,
/// a short message and an optional action.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.image,
    required this.title,
    required this.message,
    this.action,
  });

  final String image;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: 340,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Reveal(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(alpha: .18),
                          blurRadius: 80,
                          spreadRadius: 10,
                        ),
                      ],
                    ),
                    child: Image.asset(
                      image,
                      width: 190,
                      height: 190,
                      filterQuality: FilterQuality.medium,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Reveal(
                  order: 1,
                  child: NeonTitle(
                    title,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                const SizedBox(height: 8),
                Reveal(
                  order: 2,
                  child: Text(
                    message,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                if (action != null) ...[
                  const SizedBox(height: 18),
                  Reveal(order: 3, child: action!),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Side panel on wide screens, bottom sheet on phones.
Future<T?> showVelvetPanel<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
  bool dimBackground = true,
}) {
  Widget body(BuildContext context) =>
      _PanelBody(title: title, builder: builder);

  if (!isWideLayout(context)) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: .9,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: body(context),
        ),
      ),
    );
  }
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: dimBackground
        ? const Color(0x8C000000)
        : const Color(0x33000000),
    transitionDuration: sxMs(240),
    pageBuilder: (context, _, _) => Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: SizedBox(
          width: 430,
          child: FrostedPanel(
            radius: velvetCardRadius,
            tint: VelvetColors.panelGlass,
            border: Border.fromBorderSide(SagittarixShapes.border),
            child: Material(
              type: MaterialType.transparency,
              child: body(context),
            ),
          ),
        ),
      ),
    ),
    transitionBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(.06, 0),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _PanelBody extends StatelessWidget {
  const _PanelBody({required this.title, required this.builder});

  final String title;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 12, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(title, style: Theme.of(context).textTheme.titleLarge),
            ),
            IconButton(
              tooltip: 'Close',
              icon: const Icon(Icons.close, size: 20),
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
      Expanded(child: Builder(builder: builder)),
    ],
  );
}

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

Future<bool> confirmBlock(BuildContext context, Profile profile) async {
  final repo = context.readRepo;
  final confirmed = await confirmAction(
    context,
    title: 'Block ${profile.nick}?',
    message:
        'You will no longer see each other, and your conversation will be '
        'hidden. You can undo this in Settings.',
    action: 'Block',
  );
  if (confirmed) await repo.block(profile.id);
  return confirmed;
}

/// Sends a first message without leaving the current page.
void showQuickMessage(BuildContext context, Profile profile) {
  showVelvetPanel<void>(
    context,
    title: 'Message ${profile.nick}',
    builder: (_) => _QuickMessage(profile: profile),
  );
}

class _QuickMessage extends StatefulWidget {
  const _QuickMessage({required this.profile});

  final Profile profile;

  @override
  State<_QuickMessage> createState() => _QuickMessageState();
}

class _QuickMessageState extends State<_QuickMessage> {
  static const _openers = [
    'Your profile caught my eye.',
    'Free this week?',
    'Tell me something unexpected.',
  ];

  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty) return;
    final repo = context.readRepo;
    final shell = context.readShell;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final peer = widget.profile;
    final id = await repo.ensureConversation(peer.id);
    await repo.sendText(id, body);
    navigator.pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text('Message sent to ${peer.nick}'),
        action: SnackBarAction(
          label: 'Open chat',
          textColor: VelvetColors.neon,
          onPressed: () => shell.openChat(peer.id),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
    children: [
      Row(
        children: [
          ProfileAvatar(profile: widget.profile, size: 52),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              widget.profile.expectations,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
      const SizedBox(height: 20),
      TextField(
        controller: _text,
        autofocus: true,
        minLines: 3,
        maxLines: 5,
        maxLength: 500,
        decoration: const InputDecoration(hintText: 'Say something memorable'),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final opener in _openers)
            ActionChip(
              label: Text(opener),
              onPressed: () => _text.text = opener,
            ),
        ],
      ),
      const SizedBox(height: 20),
      FilledButton.icon(
        onPressed: _send,
        icon: const Icon(Icons.send_rounded, size: 18),
        label: const Text('Send'),
      ),
    ],
  );
}
