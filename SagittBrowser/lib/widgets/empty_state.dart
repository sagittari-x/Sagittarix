import 'package:flutter/material.dart';

import 'package:sagittarix_core/sagittarix_core.dart';

/// Generated Sagittarix artwork (ComfyUI, violet neon on black).
abstract final class SagittAssets {
  static const appIcon = 'assets/images/app_icon.png';
  static const welcome = 'assets/images/welcome.png';
  static const emptyFavorites = 'assets/images/empty_favorites.png';
  static const emptyFollowing = 'assets/images/empty_following.png';
  static const error = 'assets/images/error.png';
}

/// Illustrated empty / error state: artwork that fades into the backdrop,
/// a neon title, a short message and an optional action.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.image,
    required this.title,
    required this.message,
    this.action,
    this.imageHeight = 220,
    this.wide = false,
  });

  final String image;
  final String title;
  final String message;
  final Widget? action;
  final double imageHeight;

  /// Wide artwork (landscape) instead of a centred square.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    // The artwork's black background was turned into transparency with a soft
    // vignette, so it melts into the living backdrop.
    final art = Image.asset(
      image,
      height: imageHeight,
      width: wide ? imageHeight * 1.46 : imageHeight,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(24),
          // Scrolls only where the text needs more room than there is.
          child: SingleChildScrollView(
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
                    child: art,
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
