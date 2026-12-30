import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../app/format.dart';
import '../app/scope.dart';
import '../app/velvet_theme.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import 'account_screens.dart';
import 'browse_screens.dart';
import 'meetups_screen.dart';
import 'messages_screen.dart';
import 'profile_screen.dart';

const _phoneSections = [
  Section.discover,
  Section.nearby,
  Section.meetups,
  Section.messages,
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

  Widget _page(Section section) => switch (section) {
    Section.discover => const DiscoverScreen(),
    Section.nearby => const NearbyScreen(),
    Section.online => const OnlineScreen(),
    Section.meetups => const MeetupsScreen(),
    Section.messages => const MessagesScreen(),
    Section.favorites => const FavoritesScreen(),
    Section.myProfile => const MyProfileScreen(),
    Section.settings => const SettingsScreen(),
  };

  void _back(ShellController shell) {
    if (shell.repository.activeConversationId != null) {
      shell.repository.setActiveConversation(null);
    } else if (shell.section != Section.discover) {
      shell.go(Section.discover);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shell = context.shell;
    final repo = context.repo;
    final media = MediaQuery.of(context);
    final wide = isWideLayout(context);
    final section = shell.section;
    final threadOpen =
        section == Section.messages && repo.activeConversationId != null;
    final phoneThread = !wide && threadOpen;
    final keyboardOpen = media.viewInsets.bottom > 0;

    final content = Column(
      children: [
        if (!phoneThread) _TopBar(section: section, compact: !wide),
        Expanded(
          child: AnimatedSwitcher(
            duration: sxMs(240),
            // Lets list tiles paint above the backdrop.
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
      canPop: section == Section.discover && !threadOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back(shell);
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.f11):
              toggleSagittarixFullScreen,
          const SingleActivator(LogicalKeyboardKey.escape): () => _back(shell),
          for (final s in Section.values)
            SingleActivator(
              LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + s.index),
              control: true,
            ): () =>
                shell.go(s),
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
                    : Column(
                        children: [
                          Expanded(child: content),
                          if (!phoneThread && !keyboardOpen)
                            _CompactNavigation(
                              onMenu: () =>
                                  _scaffold.currentState?.openDrawer(),
                            ),
                        ],
                      ),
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
    final repo = context.repo;
    final shell = context.readShell;
    return SizedBox(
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
                        section.label,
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
            _PillAction(
              tooltip: 'Search',
              icon: Icons.search_rounded,
              onTap: shell.focusSearch,
            ),
            const SizedBox(width: 8),
            _PillAction(
              tooltip: 'Messages',
              icon: Icons.chat_bubble_rounded,
              label: '${repo.unreadMessages}',
              onTap: () => shell.go(Section.messages),
            ),
            const SizedBox(width: 8),
            _PillAction(
              tooltip: 'Notifications',
              icon: Icons.notifications_rounded,
              label: '${repo.unreadNotifications}',
              onTap: () => showVelvetPanel<void>(
                context,
                title: 'Notifications',
                builder: (_) => const _NotificationsPanel(),
              ),
            ),
            const SizedBox(width: 10),
            PopupMenuButton<VoidCallback>(
              tooltip: 'Account',
              onSelected: (action) => action(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: () => shell.go(Section.myProfile),
                  child: const Text('My profile'),
                ),
                PopupMenuItem(
                  value: () => shell.go(Section.settings),
                  child: const Text('Settings'),
                ),
                PopupMenuItem(
                  value: () {
                    shell.reset();
                    repo.signOut();
                  },
                  child: const Text('Sign out'),
                ),
              ],
              child: ProfileAvatar(
                profile: repo.me,
                size: 36,
                showStatus: false,
              ),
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

/// The ecosystem's accent stat pill, made tappable.
class _PillAction extends StatelessWidget {
  const _PillAction({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.label,
  });

  final String tooltip;
  final IconData icon;
  final String? label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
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
                  Text(
                    label!,
                    style: const TextStyle(
                      color: SagittarixColors.ink,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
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

class _NavigationPanel extends StatelessWidget {
  const _NavigationPanel({this.onSelected});

  /// Set when shown in the phone drawer.
  final VoidCallback? onSelected;

  @override
  Widget build(BuildContext context) {
    final shell = context.shell;
    final repo = context.repo;
    final accent = Theme.of(context).colorScheme.primary;
    const radius = BorderRadius.all(Radius.circular(24));

    void select(Section section) {
      shell.go(section);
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
                    child: VelvetBrand(),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Padding(
                padding: const EdgeInsets.only(left: 12, bottom: 8),
                child: Text(
                  'MENU',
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
                        selected: shell.section == section,
                        badge: section == Section.messages
                            ? repo.unreadMessages
                            : 0,
                        onPressed: () => select(section),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _MeCard(onTap: () => select(Section.myProfile)),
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

/// Bottom of the panel: who is signed in.
class _MeCard extends StatelessWidget {
  const _MeCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final me = context.repo.me;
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
              ProfileAvatar(profile: me, size: 34),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      me.nick,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      me.city,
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
    final shell = context.shell;
    final unread = context.repo.unreadMessages;
    final inBar = _phoneSections.contains(shell.section);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: FrostedPanel(
        radius: const BorderRadius.all(Radius.circular(22)),
        tint: const Color(0x99120F1C),
        border: Border.all(color: SagittarixColors.glassBorder),
        child: SizedBox(
          height: 62,
          child: Material(
            type: MaterialType.transparency,
            child: Row(
              children: [
                for (final s in _phoneSections)
                  _CompactItem(
                    icon: s.icon,
                    label: s.label,
                    selected: shell.section == s,
                    badge: s == Section.messages ? unread : 0,
                    onTap: () => shell.go(s),
                  ),
                _CompactItem(
                  icon: Icons.menu_rounded,
                  label: 'Menu',
                  selected: !inBar,
                  onTap: onMenu,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactItem extends StatelessWidget {
  const _CompactItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge = 0,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: sxMs(220),
              curve: Curves.easeOutCubic,
              width: selected ? 52 : 36,
              height: 28,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: selected ? accent : Colors.transparent,
                boxShadow: selected ? accentGlow(accent, .45, 16) : null,
              ),
              child: Badge(
                isLabelVisible: badge > 0,
                label: Text('$badge'),
                child: Icon(
                  icon,
                  size: 18,
                  color: selected
                      ? SagittarixColors.onAccent
                      : SagittarixColors.muted,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? accentLight(accent) : SagittarixColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotificationsPanel extends StatelessWidget {
  const _NotificationsPanel();

  void _open(BuildContext context, VelvetNotification n) {
    final repo = context.readRepo;
    final shell = context.readShell;
    final navigator = Navigator.of(context);
    repo.markNotificationRead(n.id);
    navigator.pop();
    final profileId = n.profileId;
    switch (n.kind) {
      case NotificationKind.message when profileId != null:
        shell.openChat(profileId);
      case NotificationKind.meetup:
        shell.go(Section.meetups);
      case NotificationKind.gallery when profileId != null:
        openProfile(navigator.context, profileId);
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    final items = repo.notifications;
    if (items.isEmpty) {
      return const EmptyState(
        image: VelvetArt.quiet,
        title: 'All quiet',
        message: 'New messages and invitations will appear here.',
      );
    }
    return Column(
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(right: 16),
            child: TextButton(
              onPressed: repo.unreadNotifications == 0
                  ? null
                  : repo.markAllNotificationsRead,
              child: const Text('Mark all as read'),
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            itemCount: items.length,
            itemBuilder: (context, i) {
              final n = items[i];
              return ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                tileColor: n.read
                    ? null
                    : VelvetColors.violet.withValues(alpha: .14),
                leading: Icon(
                  switch (n.kind) {
                    NotificationKind.message => Icons.chat_bubble_outline,
                    NotificationKind.meetup => Icons.local_bar_outlined,
                    NotificationKind.gallery => Icons.lock_open_outlined,
                  },
                  size: 20,
                  color: VelvetColors.neon,
                ),
                title: Text(n.title, maxLines: 1),
                subtitle: Text(
                  '${n.body}\n${formatAgo(n.at)}',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                onTap: () => _open(context, n),
              );
            },
          ),
        ),
      ],
    );
  }
}
