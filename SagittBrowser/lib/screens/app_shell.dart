import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/library_store.dart';
import '../widgets/empty_state.dart';

import 'package:sagittarix_core/sagittarix_core.dart';

import 'browse_screen.dart';
import 'favorites_screen.dart';
import 'folder_screens.dart';
import 'following_screen.dart';
import 'settings_screen.dart';
import 'shell_navigation.dart';

/// Main layout (as in sagitt.puppy): a floating glass navigation panel, a top
/// bar with the draggable title and window controls, the living backdrop
/// behind. The panel stays visible for every section and every search opened
/// inside one; only the post viewer covers the whole window.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  /// Keeps every tab, and what was typed there, when the layout changes.
  final _content = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final nav = ShellNavigation.of(context);
    return ListenableBuilder(
      listenable: nav,
      builder: (context, _) => _buildShell(context, nav),
    );
  }

  Widget _buildShell(BuildContext context, ShellNavigation nav) {
    final store = LibraryScope.of(context);
    final size = MediaQuery.sizeOf(context);
    // A phone on its side is wide but too low for the side panel.
    final wide = size.width >= 860 && size.height >= 500;
    final newTotal = store.followed.fold<int>(
      0,
      (n, f) => n + store.newCount(f),
    );

    final pages = IndexedStack(
      index: nav.section.index,
      children: [
        for (final s in AppSection.values)
          _TabFade(
            active: s == nav.section,
            child: _SectionStack(section: s, navigation: nav),
          ),
      ],
    );

    final content = Column(
      key: _content,
      children: [
        _TopBar(navigation: nav, compact: !wide),
        Expanded(child: pages),
      ],
    );

    return PopScope(
      // System back (Android) closes an opened search before leaving the app.
      canPop: !nav.canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) nav.back();
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.f11):
              toggleSagittarixFullScreen,
          const SingleActivator(LogicalKeyboardKey.escape): nav.pop,
          for (final s in AppSection.values)
            SingleActivator(
              LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + s.index),
              control: true,
            ): () =>
                nav.select(s),
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            backgroundColor: SagittarixColors.bg,
            // Behind the bar too; notices then show above it.
            extendBody: true,
            bottomNavigationBar: wide
                ? null
                : SafeArea(
                    top: false,
                    child: _CompactNavigation(
                      selected: nav.section,
                      newCount: newTotal,
                      onSelect: nav.select,
                    ),
                  ),
            body: SagittarixBackdrop(
              child: SafeArea(
                child: wide
                    ? Row(
                        children: [
                          _NavigationPanel(
                            selected: nav.section,
                            newCount: newTotal,
                            onSelect: nav.select,
                          ),
                          Expanded(child: content),
                        ],
                      )
                    : content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One section: its root screen with the searches opened on top of it.
/// Every page stays alive underneath, so going back keeps results and scroll.
class _SectionStack extends StatelessWidget {
  const _SectionStack({required this.section, required this.navigation});

  final AppSection section;
  final ShellNavigation navigation;

  static const _roots = {
    AppSection.browse: BrowseScreen(),
    AppSection.following: FollowingScreen(),
    AppSection.favorites: FavoritesScreen(),
    AppSection.settings: SettingsScreen(),
  };

  @override
  Widget build(BuildContext context) {
    final stack = navigation.stackOf(section);
    return IndexedStack(
      index: stack.length,
      children: [
        _TabFade(active: stack.isEmpty, child: _roots[section]!),
        for (final (i, page) in stack.indexed)
          _TabFade(
            key: page.key,
            active: i == stack.length - 1,
            child: switch (page.kind) {
              ShellPageKind.search => BrowseScreen(
                initialQuery: page.query,
                sourceId: page.sourceId,
                standalone: true,
                onResults: page.onResults,
                onSearch: (q, source) => navigation.retitle(
                  page,
                  q.isEmpty ? source.name : q,
                  source.name,
                ),
              ),
              ShellPageKind.followFolder => FollowFolderScreen(
                folderId: page.folderId!,
              ),
              ShellPageKind.favoriteFolder => FavoriteFolderScreen(
                folderId: page.folderId!,
              ),
            },
          ),
      ],
    );
  }
}

class _TabFade extends StatelessWidget {
  const _TabFade({super.key, required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: active ? 1 : 0,
    duration: sxMs(240),
    curve: Curves.easeOut,
    child: AnimatedSlide(
      offset: active ? Offset.zero : const Offset(0, .015),
      duration: sxMs(280),
      curve: Curves.easeOutCubic,
      child: child,
    ),
  );
}

// ---------------------------------------------------------------------------
// Top bar

class _TopBar extends StatelessWidget {
  const _TopBar({required this.navigation, required this.compact});

  final ShellNavigation navigation;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final store = LibraryScope.of(context);
    final section = navigation.section;
    final page = navigation.top;
    final title = switch (page?.kind) {
      null => section.label,
      ShellPageKind.search => page!.title,
      ShellPageKind.followFolder =>
        store.followFolder(page!.folderId!)?.name ?? 'Folder',
      ShellPageKind.favoriteFolder =>
        store.favoriteFolder(page!.folderId!)?.name ?? 'Folder',
    };
    return SizedBox(
      height: 68,
      child: Padding(
        padding: EdgeInsets.fromLTRB(compact ? 16 : 28, 12, 16, 0),
        child: Row(
          children: [
            if (page != null) ...[
              IconButton.outlined(
                tooltip: 'Back (Esc)',
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: navigation.pop,
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: WindowDragArea(
                child: SizedBox(
                  height: 56,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: AnimatedSwitcher(
                      duration: sxMs(220),
                      transitionBuilder: (child, a) => FadeTransition(
                        opacity: a,
                        child: SlideTransition(
                          position: Tween(
                            begin: const Offset(0, .3),
                            end: Offset.zero,
                          ).animate(a),
                          child: child,
                        ),
                      ),
                      child: Text(
                        title,
                        key: ValueKey(page?.key ?? section),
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
            ),
            if (!compact) ...[
              StatPill(
                icon: Icons.public_rounded,
                label: (page?.sourceName ?? store.activeSource.name)
                    .toUpperCase(),
              ),
              const SizedBox(width: 8),
            ],
            StatPill(
              icon: Icons.favorite_rounded,
              label: '${store.favorites.length}',
            ),
            if (sagittarixDesktop) ...[
              const SizedBox(width: 12),
              const WindowControls(),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Floating glass navigation

class _NavigationPanel extends StatelessWidget {
  const _NavigationPanel({
    required this.selected,
    required this.newCount,
    required this.onSelect,
  });

  final AppSection selected;
  final int newCount;
  final ValueChanged<AppSection> onSelect;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(24));
    final accent = Theme.of(context).colorScheme.primary;
    return Container(
      width: 248,
      margin: const EdgeInsets.fromLTRB(16, 16, 0, 16),
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .45),
            blurRadius: 40,
            offset: const Offset(0, 18),
          ),
          BoxShadow(color: accent.withValues(alpha: .08), blurRadius: 60),
        ],
      ),
      child: FrostedPanel(
        radius: radius,
        tint: const Color(0x66120F1C),
        border: Border.all(color: SagittarixColors.glassBorder),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 22, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const WindowDragArea(child: _Brand()),
              const SizedBox(height: 22),
              Padding(
                padding: const EdgeInsets.only(left: 12, bottom: 8),
                child: Text(
                  'MENU',
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(letterSpacing: 1.6, fontSize: 10),
                ),
              ),
              for (final section in AppSection.values)
                _NavButton(
                  section: section,
                  selected: selected == section,
                  badge: section == AppSection.following ? newCount : 0,
                  onPressed: () => onSelect(section),
                ),
              const Spacer(),
              const _SourceCard(),
            ],
          ),
        ),
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          NeonPulse(
            radius: 12,
            intensity: .8,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.asset(
                SagittAssets.appIcon,
                width: 40,
                height: 40,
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
                    text: 'sagitt',
                    children: [
                      TextSpan(
                        text: '.',
                        style: TextStyle(color: accent),
                      ),
                      const TextSpan(text: 'browser'),
                    ],
                  ),
                  maxLines: 1,
                  style: const TextStyle(
                    color: SagittarixColors.ink,
                    fontSize: 20,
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
      ),
    );
  }
}

class _NavButton extends StatefulWidget {
  const _NavButton({
    required this.section,
    required this.selected,
    required this.badge,
    required this.onPressed,
  });

  final AppSection section;
  final bool selected;
  final int badge;
  final VoidCallback onPressed;

  @override
  State<_NavButton> createState() => _NavButtonState();
}

class _NavButtonState extends State<_NavButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final on = widget.selected;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: widget.onPressed,
            borderRadius: BorderRadius.circular(12),
            child: AnimatedContainer(
              duration: sxMs(160),
              curve: Curves.easeOutCubic,
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              transform: Matrix4.translationValues(
                _hover && !on && sagittarixMotion ? 3 : 0,
                0,
                0,
              ),
              decoration: BoxDecoration(
                color: on
                    ? accent
                    : _hover
                    ? SagittarixColors.glass
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                boxShadow: on ? accentGlow(accent, .45, 22) : null,
              ),
              child: Row(
                children: [
                  Icon(
                    widget.section.icon,
                    size: 18,
                    color: on
                        ? SagittarixColors.onAccent
                        : const Color(0xFF8C88A0),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.section.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: on
                            ? SagittarixColors.onAccent
                            : const Color(0xFFC9C4DA),
                        fontSize: 14,
                        fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (widget.badge > 0)
                    Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: on ? SagittarixColors.onAccent : accent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        widget.badge > 99 ? '99+' : '${widget.badge}',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: on ? accent : SagittarixColors.onAccent,
                        ),
                      ),
                    ),
                  if (sagittarixDesktop)
                    Text(
                      'Ctrl ${widget.section.index + 1}',
                      style: TextStyle(
                        fontSize: 10,
                        color: on
                            ? SagittarixColors.onAccent.withValues(alpha: .7)
                            : const Color(0x668C88A0),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom of the panel: the active source and whether it has an API key.
class _SourceCard extends StatelessWidget {
  const _SourceCard();

  @override
  Widget build(BuildContext context) {
    final store = LibraryScope.of(context);
    final source = store.activeSource;
    final keyed = store.credentialsFor(source.id).isSet;
    final accent = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: .22),
            accent.withValues(alpha: .04),
          ],
        ),
        border: Border.all(color: accent.withValues(alpha: .3)),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: keyed ? const Color(0xFF4ADE80) : const Color(0xFFFBBF24),
              boxShadow: [
                BoxShadow(
                  color:
                      (keyed
                              ? const Color(0xFF4ADE80)
                              : const Color(0xFFFBBF24))
                          .withValues(alpha: .7),
                  blurRadius: 8,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  source.name,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  keyed ? 'API key connected' : 'No API key',
                  style: const TextStyle(
                    fontSize: 11,
                    color: SagittarixColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Phone layout: floating glass pill with the sections.
class _CompactNavigation extends StatelessWidget {
  const _CompactNavigation({
    required this.selected,
    required this.newCount,
    required this.onSelect,
  });

  final AppSection selected;
  final int newCount;
  final ValueChanged<AppSection> onSelect;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: FrostedPanel(
        radius: const BorderRadius.all(Radius.circular(22)),
        tint: const Color(0x99120F1C),
        border: Border.all(color: SagittarixColors.glassBorder),
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.2,
          child: SizedBox(
            height: 62,
            child: Row(
              children: [
                for (final s in AppSection.values)
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => onSelect(s),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AnimatedContainer(
                            duration: sxMs(220),
                            curve: Curves.easeOutCubic,
                            width: s == selected ? 52 : 36,
                            height: 28,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              color: s == selected
                                  ? accent
                                  : Colors.transparent,
                              boxShadow: s == selected
                                  ? accentGlow(accent, .45, 16)
                                  : null,
                            ),
                            alignment: Alignment.center,
                            child: Badge(
                              isLabelVisible:
                                  s == AppSection.following && newCount > 0,
                              label: Text('$newCount'),
                              child: Icon(
                                s.icon,
                                size: 18,
                                color: s == selected
                                    ? SagittarixColors.onAccent
                                    : SagittarixColors.muted,
                              ),
                            ),
                          ),
                          const SizedBox(height: 3),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              s.label,
                              style: TextStyle(
                                fontSize: 11,
                                height: 1.2,
                                fontWeight: s == selected
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: s == selected
                                    ? accentLight(accent)
                                    : SagittarixColors.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
