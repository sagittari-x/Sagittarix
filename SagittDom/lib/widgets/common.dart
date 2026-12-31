import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../app/dom_theme.dart';

/// Artwork bundled in assets/art/, by name. Missing files fall back to a
/// striped placeholder, so the layout never breaks.
class ArtImage extends StatelessWidget {
  const ArtImage(this.name, {super.key, this.fit = BoxFit.cover});

  final String name;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/art/$name.webp',
    fit: fit,
    errorBuilder: (_, _, _) =>
        CustomPaint(painter: StripePainter(), child: const SizedBox.expand()),
  );
}

/// A wide picture at the top of a screen, with the title over it.
class SectionBanner extends StatelessWidget {
  const SectionBanner({
    super.key,
    required this.art,
    required this.eyebrow,
    required this.title,
    required this.text,
  });

  final String art;
  final String eyebrow;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final wide = isWideLayout(context);
    return ClipRRect(
      borderRadius: SagittarixShapes.radius,
      // A minimum height, not a fixed one: long text on a phone grows it.
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: double.infinity,
          minHeight: wide ? 210 : 170,
        ),
        child: Stack(
          alignment: AlignmentDirectional.bottomStart,
          children: [
            Positioned.fill(child: ArtImage(art)),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [Color(0xEE0B0A12), Color(0x330B0A12)],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    eyebrow,
                    style: TextStyle(
                      color: accentLight(domAccent),
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.6,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Text(
                      text,
                      style: const TextStyle(color: SagittarixColors.muted),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A scrolling page with the app's padding and a banner on top.
class DomPage extends StatelessWidget {
  const DomPage({super.key, required this.banner, required this.children});

  final Widget banner;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final pad = pagePadding(context);
    return ListView(
      padding: EdgeInsets.fromLTRB(pad, 8, pad, pad + 8),
      children: [
        Reveal(child: banner),
        for (final (i, child) in children.indexed) ...[
          const SizedBox(height: 16),
          Reveal(order: i + 1, child: child),
        ],
      ],
    );
  }
}

/// A heading inside a glass card.
class CardTitle extends StatelessWidget {
  const CardTitle(this.title, {super.key, this.trailing, this.subtitle});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: LayoutBuilder(
      builder: (context, constraints) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleLarge),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      subtitle!,
                      style: const TextStyle(
                        color: SagittarixColors.muted,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (trailing != null)
            ConstrainedBox(
              // The title keeps its share of a narrow card.
              constraints: BoxConstraints(maxWidth: constraints.maxWidth * .55),
              child: trailing,
            ),
        ],
      ),
    ),
  );
}

/// A big number with a label, for the overview.
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: sagittarixGlass(),
    child: Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: domAccent.withValues(alpha: .16),
            boxShadow: sagittarixGlow(.3, 16),
          ),
          child: Icon(icon, color: accentLight(domAccent), size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                label,
                style: const TextStyle(
                  color: SagittarixColors.muted,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Lays children out in columns on wide screens, stacked on phones.
class Columns extends StatelessWidget {
  const Columns({super.key, required this.children, this.minWidth = 260});

  final List<Widget> children;
  final double minWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final perRow = (constraints.maxWidth / minWidth).floor().clamp(
        1,
        children.length,
      );
      final width = (constraints.maxWidth - (perRow - 1) * 12) / perRow;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
        ],
      );
    },
  );
}

/// Shows that something only changes the demo data in this skeleton.
/// After an order: says it went out, or (on demo data) that it only
/// changed the demo.
void orderNotice(BuildContext context, String text) {
  final demo = DomScope.read(context).isDemo;
  demoNotice(context, demo ? 'Demo: $text' : 'Sent: $text');
}

void demoNotice(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}
