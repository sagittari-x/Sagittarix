import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';

import '../api/booru_client.dart';
import '../data/library_store.dart';
import '../data/offline_library.dart';
import 'folder_dialogs.dart';
import 'post_selection.dart';
import '../models/post.dart';

import 'package:sagittarix_core/sagittarix_core.dart';

/// Network image with client headers, a dark placeholder
/// and a smooth fade-in once loaded.
class NetImage extends StatelessWidget {
  const NetImage(
    this.url, {
    super.key,
    this.fit = BoxFit.cover,
    this.placeholder,
  });

  final String url;
  final BoxFit fit;
  final Widget? placeholder;

  Widget _fadeIn(BuildContext context, Widget child, int? frame, bool sync) {
    if (sync) return child;
    return AnimatedOpacity(
      opacity: frame == null ? 0 : 1,
      duration: sxMs(320),
      curve: Curves.easeOut,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (url.isEmpty) return _fallback();
    // Posts of offline folders come from disk; a damaged file falls back to
    // the network.
    final local = OfflineLibrary.instance?.localFor(url);
    if (local != null) {
      return Image.file(
        local,
        fit: fit,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        frameBuilder: _fadeIn,
        errorBuilder: (_, _, _) => _network(),
      );
    }
    return _network();
  }

  Widget _network() {
    return Image.network(
      url,
      headers: requestHeaders,
      fit: fit,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      frameBuilder: _fadeIn,
      loadingBuilder: (context, child, progress) => progress == null
          ? child
          : Stack(
              fit: StackFit.expand,
              children: [
                placeholder ?? const _Shimmer(),
                Center(
                  child: SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      value: progress.expectedTotalBytes == null
                          ? null
                          : progress.cumulativeBytesLoaded /
                                progress.expectedTotalBytes!,
                    ),
                  ),
                ),
              ],
            ),
      errorBuilder: (_, _, _) => _fallback(),
    );
  }

  Widget _fallback() => const ColoredBox(
    color: SagittarixColors.card,
    child: Center(
      child: Icon(Icons.broken_image_outlined, color: SagittarixColors.muted),
    ),
  );
}

/// Moving shimmer in place of a loading thumbnail.
class _Shimmer extends StatefulWidget {
  const _Shimmer();

  @override
  State<_Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<_Shimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    if (sagittarixMotion) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final x = -1.5 + _c.value * 3;
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(x - .6, -.3),
              end: Alignment(x + .6, .3),
              colors: [
                SagittarixColors.card,
                Color.lerp(SagittarixColors.card, accent, .12)!,
                SagittarixColors.card,
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Hero tag for a thumbnail – [scope] separates grids alive at the same time
/// (e.g. Browse and Favorites in one IndexedStack).
String postHeroTag(String scope, Post post) => 'post:$scope:${post.key}';

class PostTile extends StatefulWidget {
  const PostTile({
    super.key,
    required this.post,
    required this.onTap,
    required this.heroScope,
    this.order = 0,
  });

  final Post post;
  final VoidCallback onTap;
  final String heroScope;
  final int order;

  @override
  State<PostTile> createState() => _PostTileState();
}

class _PostTileState extends State<PostTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    final store = LibraryScope.of(context);
    final fav = store.isFavorite(post);
    final selection = PostSelectionScope.maybeOf(context);
    final picking = selection?.active ?? false;
    final picked = selection?.contains(post) ?? false;
    final accent = Theme.of(context).colorScheme.primary;
    final lift = _hover && sagittarixMotion;
    const radius = BorderRadius.all(Radius.circular(14));

    final tile = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: sxMs(200),
        curve: Curves.easeOutCubic,
        // Hover effects are paint-only (transform, shadow, foreground border),
        // so the tile keeps its layout size and neighbours never move.
        transform: Matrix4.translationValues(0, lift ? -4 : 0, 0),
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: _hover ? accentGlow(accent, .4, 26) : null,
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(
            color: picked
                ? accentLight(accent)
                : _hover
                ? accent.withValues(alpha: .7)
                : fav
                ? accent.withValues(alpha: .35)
                : SagittarixColors.glassBorder,
            width: picked ? 3 : (_hover ? 1.5 : 1),
          ),
        ),
        child: AspectRatio(
          aspectRatio: post.aspect,
          child: ClipRRect(
            borderRadius: radius,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Hero(
                  tag: postHeroTag(widget.heroScope, post),
                  child: AnimatedScale(
                    scale: lift ? 1.05 : 1,
                    duration: sxMs(320),
                    curve: Curves.easeOutCubic,
                    child: NetImage(post.previewUrl),
                  ),
                ),
                // Neon gradient and details on hover.
                Positioned.fill(
                  child: IgnorePointer(
                    child: AnimatedOpacity(
                      opacity: _hover ? 1 : 0,
                      duration: sxMs(200),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [.45, 1],
                            colors: [
                              Colors.transparent,
                              Color.lerp(
                                SagittarixColors.bg,
                                accent,
                                .25,
                              )!.withValues(alpha: .9),
                            ],
                          ),
                        ),
                        child: Align(
                          alignment: Alignment.bottomLeft,
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Row(
                              children: [
                                _Badge(label: post.rating.short),
                                _Badge(
                                  icon: Icons.arrow_upward_rounded,
                                  label: '${post.score}',
                                ),
                                const Spacer(),
                                if (post.width > 0)
                                  Text(
                                    '${post.width}×${post.height}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: SagittarixColors.muted,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      splashColor: accent.withValues(alpha: .25),
                      onTap: () {
                        // Picking, or Ctrl/⌘+click: the tap selects.
                        final keys = HardwareKeyboard.instance;
                        if (selection != null &&
                            (picking ||
                                keys.isControlPressed ||
                                keys.isMetaPressed)) {
                          selection.toggle(post);
                        } else {
                          widget.onTap();
                        }
                      },
                      onLongPress: picking
                          ? () => selection!.toggle(post)
                          : () => _toggleFav(context),
                      onSecondaryTap: picking
                          ? () => selection!.toggle(post)
                          : () => _toggleFav(context),
                    ),
                  ),
                ),
                Positioned(
                  left: 6,
                  top: 6,
                  child: Row(
                    children: [
                      if (post.isVideo)
                        const _Badge(icon: Icons.play_arrow_rounded),
                      if (post.isGif) const _Badge(label: 'GIF'),
                      if (store.seen.contains(post))
                        const _Badge(icon: Icons.visibility_outlined),
                    ],
                  ),
                ),
                if (picking)
                  Positioned(
                    left: 6,
                    bottom: 6,
                    child: IgnorePointer(
                      child: Icon(
                        picked
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked,
                        color: picked
                            ? accentLight(accent)
                            : SagittarixColors.ink,
                        shadows: const [
                          Shadow(color: Colors.black, blurRadius: 6),
                        ],
                      ),
                    ),
                  ),
                Positioned(
                  right: 6,
                  top: 6,
                  child: AnimatedScale(
                    scale: fav ? 1 : 0,
                    duration: sxMs(260),
                    curve: Curves.easeOutBack,
                    child: _Badge(
                      icon: Icons.favorite,
                      color: accentLight(accent),
                      glow: true,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Reveal(order: widget.order, offset: 16, child: tile);
  }

  Future<void> _toggleFav(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final added = await toggleFavoritePost(context, widget.post);
    if (added == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text(
            added ? 'Added to favorites' : 'Removed from favorites',
          ),
        ),
      );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({this.icon, this.label, this.color, this.glow = false});

  final IconData? icon;
  final String? label;
  final Color? color;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Container(
      margin: const EdgeInsets.only(right: 4),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xB30B0A12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: SagittarixColors.glassBorder),
        boxShadow: glow ? accentGlow(accent, .6, 12) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null)
            Icon(icon, size: 15, color: color ?? SagittarixColors.ink),
          if (icon != null && label != null) const SizedBox(width: 2),
          if (label != null)
            Text(
              label!,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
            ),
        ],
      ),
    );
  }
}

/// Masonry grid of posts as a sliver.
class PostSliverGrid extends StatelessWidget {
  const PostSliverGrid({
    super.key,
    required this.posts,
    required this.onOpen,
    required this.heroScope,
  });

  final List<Post> posts;
  final void Function(int index) onOpen;
  final String heroScope;

  @override
  Widget build(BuildContext context) {
    final store = LibraryScope.of(context);
    return SliverMasonryGrid.extent(
      maxCrossAxisExtent: store.tileWidth,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childCount: posts.length,
      itemBuilder: (context, i) => PostTile(
        key: ValueKey(posts[i].key),
        post: posts[i],
        heroScope: heroScope,
        order: i % 8,
        onTap: () => onOpen(i),
      ),
    );
  }
}
