import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../app/format.dart';
import '../app/scope.dart';
import '../app/velvet_theme.dart';
import '../models/models.dart';
import '../screens/profile_screen.dart';
import 'common.dart';
import 'photo_view.dart';

class ProfileCard extends StatefulWidget {
  const ProfileCard({super.key, required this.profile});

  final Profile profile;

  @override
  State<ProfileCard> createState() => _ProfileCardState();
}

class _ProfileCardState extends State<ProfileCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    final p = widget.profile;
    final favorite = repo.isFavorite(p.id);
    // Touch screens have no hover, so the actions simply stay visible.
    final showActions =
        _hover || !RendererBinding.instance.mouseTracker.mouseIsConnected;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: sxMs(200),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(
          0,
          _hover && sagittarixMotion ? -4 : 0,
          0,
        ),
        // Hover effects are paint-only, so neighbours never move.
        decoration: BoxDecoration(
          borderRadius: velvetTileRadius,
          boxShadow: _hover ? accentGlow(VelvetColors.violet, .4, 26) : null,
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: velvetTileRadius,
          border: Border.all(
            color: _hover
                ? VelvetColors.violet.withValues(alpha: .7)
                : favorite
                ? VelvetColors.violet.withValues(alpha: .35)
                : SagittarixColors.glassBorder,
            width: _hover ? 1.5 : 1,
          ),
        ),
        child: ClipRRect(
          borderRadius: velvetTileRadius,
          child: Material(
            color: VelvetColors.surface,
            child: InkWell(
              onTap: () => openProfile(context, p.id),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AnimatedScale(
                    scale: _hover && sagittarixMotion ? 1.05 : 1,
                    duration: sxMs(320),
                    curve: Curves.easeOutCubic,
                    child: PhotoView(photo: p.mainPhoto),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [.42, 1],
                        colors: [Colors.transparent, Color(0xEB2B1E4A)],
                      ),
                    ),
                  ),
                  Positioned(
                    top: 10,
                    right: 10,
                    child: _CardButton(
                      tooltip: favorite
                          ? 'Remove from favorites'
                          : 'Add to favorites',
                      icon: favorite ? Icons.favorite : Icons.favorite_border,
                      active: favorite,
                      onPressed: () => repo.toggleFavorite(p.id),
                    ),
                  ),
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 16,
                    child: _CardText(
                      profile: p,
                      distance: repo.distanceKm(p),
                      showActions: showActions,
                      match: p.id == repo.me.id ? null : kinkMatch(repo.me, p),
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

class _CardText extends StatelessWidget {
  const _CardText({
    required this.profile,
    required this.distance,
    required this.showActions,
    this.match,
  });

  final Profile profile;
  final double distance;
  final bool showActions;

  /// How well they fit the viewer in bed (0–100), when both said.
  final int? match;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    const muted = TextStyle(color: Color(0xCCEDEBF5), fontSize: 12.5);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                '${p.nick}, ${p.age}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: SagittarixColors.ink,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (p.verified) ...[
              const SizedBox(width: 6),
              const Tooltip(
                message: 'Verified',
                child: Icon(
                  Icons.verified_outlined,
                  size: 15,
                  color: VelvetColors.neon,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 3),
        Text(
          [
            p.city,
            formatDistance(distance),
            ?p.role?.label,
            if (match != null) '$match% match',
          ].join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: muted,
        ),
        const SizedBox(height: 3),
        Row(
          children: [
            StatusDot(online: p.online, size: 7),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                presenceLabel(p),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: muted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          p.expectations,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: SagittarixColors.ink,
            fontSize: 13,
            height: 1.35,
          ),
        ),
        AnimatedSize(
          duration: sxMs(220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: showActions
              ? Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        backgroundColor: VelvetColors.violet.withValues(
                          alpha: .9,
                        ),
                      ),
                      onPressed: () => showQuickMessage(context, p),
                      icon: const Icon(Icons.send_rounded, size: 15),
                      label: const Text('Message'),
                    ),
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

class _CardButton extends StatelessWidget {
  const _CardButton({
    required this.tooltip,
    required this.icon,
    required this.active,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final bool active;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0x66000000),
    shape: const CircleBorder(),
    child: IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      iconSize: 18,
      color: active ? VelvetColors.neon : SagittarixColors.ink,
      icon: Icon(icon),
      onPressed: onPressed,
    ),
  );
}

/// Responsive grid of profile cards as a sliver.
class ProfileGrid extends StatelessWidget {
  const ProfileGrid({super.key, required this.profiles});

  final List<Profile> profiles;

  @override
  Widget build(BuildContext context) {
    final wide = isWideLayout(context);
    return SliverGrid.builder(
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: wide ? 300 : 230,
        mainAxisSpacing: wide ? 14 : 12,
        crossAxisSpacing: wide ? 14 : 12,
        childAspectRatio: wide ? .68 : .6,
      ),
      itemCount: profiles.length,
      itemBuilder: (context, i) => Reveal(
        key: ValueKey(profiles[i].id),
        // Only the first screenful is staggered; later cards appear at once.
        order: i < 12 ? i : 0,
        child: ProfileCard(profile: profiles[i]),
      ),
    );
  }
}
