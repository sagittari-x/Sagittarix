import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../app/dom_controller.dart';
import '../app/dom_theme.dart';
import 'connection_screen.dart';
import 'discipline_screen.dart';
import 'history_screen.dart';
import 'orders_screen.dart';
import 'overview_screen.dart';
import 'rituals_screen.dart';
import 'session_screen.dart';
import 'suggestions_screen.dart';
import 'toy_screen.dart';

extension SectionIcon on Section {
  IconData get icon => switch (this) {
    Section.overview => Icons.space_dashboard_rounded,
    Section.session => Icons.lock_rounded,
    Section.orders => Icons.assignment_rounded,
    Section.discipline => Icons.gavel_rounded,
    Section.toy => Icons.vibration_rounded,
    Section.suggestions => Icons.mark_email_unread_rounded,
    Section.rituals => Icons.event_repeat_rounded,
    Section.history => Icons.history_rounded,
    Section.connection => Icons.wifi_tethering_rounded,
  };
}

const _phoneSections = [
  Section.overview,
  Section.session,
  Section.orders,
  Section.toy,
];

/// Main layout, as in the other Sagittarix apps: a floating glass navigation
/// panel, a top bar with the section title, the living backdrop behind.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final _scaffold = GlobalKey<ScaffoldState>();

  /// Keeps the page, and what was typed in it, when the layout changes.
  final _content = GlobalKey();

  Widget _page(Section section) => switch (section) {
    Section.overview => const OverviewScreen(),
    Section.session => const SessionScreen(),
    Section.orders => const OrdersScreen(),
    Section.discipline => const DisciplineScreen(),
    Section.toy => const ToyScreen(),
    Section.suggestions => const SuggestionsScreen(),
    Section.rituals => const RitualsScreen(),
    Section.history => const HistoryScreen(),
    Section.connection => const ConnectionScreen(),
  };

  @override
  Widget build(BuildContext context) {
    final dom = context.dom;
    final wide = isWideLayout(context);
    final section = dom.section;

    final content = Column(
      key: _content,
      children: [
        _TopBar(section: section, compact: !wide),
        Expanded(
          child: AnimatedSwitcher(
            duration: sagittarixMs(240),
            child: Material(
              key: ValueKey(section),
              type: MaterialType.transparency,
              child: _page(section),
            ),
          ),
        ),
      ],
    );

    return PopScope(
      canPop: section == Section.overview,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_scaffold.currentState?.isDrawerOpen ?? false) {
          _scaffold.currentState?.closeDrawer();
        } else {
          dom.go(Section.overview);
        }
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.f11):
              toggleSagittarixFullScreen,
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              dom.go(Section.overview),
          for (final s in Section.values)
            SingleActivator(
              LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + s.index),
              control: true,
            ): () =>
                dom.go(s),
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            key: _scaffold,
            backgroundColor: SagittarixColors.bg,
            drawer: wide
                ? null
                : Drawer(
                    width: 280,
                    backgroundColor: Colors.transparent,
                    elevation: 0,
                    child: SafeArea(
                      child: _NavigationPanel(
                        onSelected: () => _scaffold.currentState?.closeDrawer(),
                      ),
                    ),
                  ),
            // Behind the bar too; notices then show above it.
            extendBody: true,
            bottomNavigationBar: wide
                ? null
                : SafeArea(
                    top: false,
                    child: _CompactNavigation(
                      onMenu: () => _scaffold.currentState?.openDrawer(),
                    ),
                  ),
            body: SagittarixBackdrop(
              overContent: true,
              child: SafeArea(
                child: wide
                    ? Row(
                        children: [
                          const _NavigationPanel(),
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

// ---------------------------------------------------------------------------
// Top bar

class _TopBar extends StatelessWidget {
  const _TopBar({required this.section, required this.compact});

  final Section section;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final dom = context.dom;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: SizedBox(
        height: 68,
        child: Padding(
          padding: EdgeInsets.fromLTRB(compact ? 16 : 28, 12, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: WindowDragArea(
                  child: SizedBox(
                    height: 56,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: AnimatedSwitcher(
                        duration: sagittarixMs(220),
                        child: Text(
                          section.title,
                          key: ValueKey(section),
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
              Flexible(
                child: _LinkPill(
                  demo: dom.isDemo,
                  connected: dom.connected,
                  pending: dom.outbox.length,
                  onTap: () => dom.go(Section.connection),
                ),
              ),
              if (dom.suggestions.any((s) => s.state.name == 'waiting')) ...[
                const SizedBox(width: 8),
                _PillAction(
                  tooltip: 'Suggestions waiting for an answer',
                  icon: Icons.mark_email_unread_rounded,
                  label:
                      '${dom.suggestions.where((s) => s.state.name == 'waiting').length}',
                  onTap: () => dom.go(Section.suggestions),
                ),
              ],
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
}

/// Whether the sub's hub answers, and what waits to be sent.
class _LinkPill extends StatelessWidget {
  const _LinkPill({
    required this.demo,
    required this.connected,
    required this.pending,
    required this.onTap,
  });

  /// No sub paired: the screens show a demo sub.
  final bool demo;
  final bool connected;
  final int pending;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _PillAction(
    tooltip: demo
        ? 'No sub paired: this is a demo. Tap to pair yours.'
        : connected
        ? 'Connected to your sub'
        : 'Your sub is out of reach; commands wait',
    icon: demo
        ? Icons.add_link_rounded
        : connected
        ? Icons.link_rounded
        : Icons.link_off_rounded,
    label: demo
        ? (connected ? 'Demo · pair your sub' : 'Demo · offline')
        : connected
        ? (pending > 0 ? 'Live · $pending waiting' : 'Live')
        : 'Offline · $pending waiting',
    color: connected && !demo ? null : const Color(0xFF8C88A0),
    onTap: onTap,
  );
}

/// The ecosystem's accent stat pill, made tappable.
class _PillAction extends StatelessWidget {
  const _PillAction({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.label,
    this.color,
  });

  final String tooltip;
  final IconData icon;
  final String? label;
  final Color? color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = color ?? Theme.of(context).colorScheme.primary;
    final radius = BorderRadius.circular(999);
    return Tooltip(
      message: tooltip,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: .14),
              borderRadius: radius,
              border: Border.all(color: accent.withValues(alpha: .45)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: accentLight(accent)),
                if (label != null) ...[
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: SagittarixColors.ink,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Floating glass navigation

class DomBrand extends StatelessWidget {
  const DomBrand({super.key});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: domAccent.withValues(alpha: .18),
          boxShadow: sagittarixGlow(.45, 18),
        ),
        child: Icon(Icons.key_rounded, size: 18, color: accentLight(domAccent)),
      ),
      const SizedBox(width: 10),
      Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: const Text.rich(
            TextSpan(
              children: [
                TextSpan(text: 'Sagitt.'),
                TextSpan(
                  text: 'Dom',
                  style: TextStyle(color: domAccent),
                ),
              ],
            ),
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
          ),
        ),
      ),
    ],
  );
}

class _NavigationPanel extends StatelessWidget {
  const _NavigationPanel({this.onSelected});

  /// Set when shown in the phone drawer.
  final VoidCallback? onSelected;

  @override
  Widget build(BuildContext context) {
    final dom = context.dom;
    final accent = Theme.of(context).colorScheme.primary;
    const radius = BorderRadius.all(Radius.circular(24));

    void select(Section section) {
      dom.go(section);
      onSelected?.call();
    }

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
              const WindowDragArea(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: DomBrand(),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Padding(
                padding: const EdgeInsets.only(left: 12, bottom: 8),
                child: Text(
                  'IN CONTROL',
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(letterSpacing: 1.6, fontSize: 10),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    for (final section in Section.values)
                      _NavButton(
                        section: section,
                        selected: dom.section == section,
                        badge: switch (section) {
                          Section.suggestions =>
                            dom.suggestions
                                .where((s) => s.state.name == 'waiting')
                                .length,
                          Section.session =>
                            dom.sub.session?.releaseRequested ?? false ? 1 : 0,
                          Section.history => dom.unseen,
                          _ => 0,
                        },
                        onPressed: () => select(section),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _SubCard(onTap: () => select(Section.overview)),
            ],
          ),
        ),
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

  final Section section;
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
              duration: sagittarixMs(160),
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
                        '${widget.badge}',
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

/// Bottom of the panel: the sub this app controls.
class _SubCard extends StatelessWidget {
  const _SubCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final sub = context.dom.sub;
    final accent = Theme.of(context).colorScheme.primary;
    final radius = BorderRadius.circular(16);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: radius,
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
              CircleAvatar(
                radius: 17,
                backgroundColor: accent.withValues(alpha: .25),
                child: Icon(
                  Icons.pets_rounded,
                  size: 18,
                  color: accentLight(accent),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      sub.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      '${sub.app.appName} · level ${sub.level}',
                      maxLines: 1,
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
        ),
      ),
    );
  }
}

/// Phone layout: floating glass pill with the main sections.
class _CompactNavigation extends StatelessWidget {
  const _CompactNavigation({required this.onMenu});

  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final dom = context.dom;
    final accent = Theme.of(context).colorScheme.primary;
    const radius = BorderRadius.all(Radius.circular(999));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: FrostedPanel(
        radius: radius,
        tint: const Color(0x99120F1C),
        border: Border.all(color: SagittarixColors.glassBorder),
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: SizedBox(
            height: 60,
            child: Row(
              children: [
                for (final section in _phoneSections)
                  Expanded(
                    child: InkWell(
                      borderRadius: radius,
                      onTap: () => dom.go(section),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            section.icon,
                            size: 20,
                            color: dom.section == section
                                ? accentLight(accent)
                                : const Color(0xFF8C88A0),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              section.label,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: dom.section == section
                                    ? SagittarixColors.ink
                                    : const Color(0xFF8C88A0),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Expanded(
                  child: InkWell(
                    borderRadius: radius,
                    onTap: onMenu,
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.menu_rounded,
                          size: 20,
                          color: Color(0xFF8C88A0),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'More',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF8C88A0),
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
