import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

abstract final class VelvetColors {
  static const violet = SagittarixColors.defaultAccent;
  static const violetDeep = Color(0xFF4C2AA8);
  static const bubble = Color(0xFF6D3FE0);

  /// Light neon violet for icons and text on dark surfaces.
  static const neon = Color(0xFFAE8DF9);
  static const surface = SagittarixColors.card;
  static const surfaceHigh = SagittarixColors.menu;
  static const panelGlass = Color(0xB816131F);
  static const online = Color(0xFF7AD9A8);
}

const velvetCardRadius = SagittarixShapes.radius;
const velvetTileRadius = BorderRadius.all(Radius.circular(14));

/// Width from which the portal uses its desktop layout.
const velvetWideLayout = 860.0;

bool isWideLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= velvetWideLayout;

double pagePadding(BuildContext context) => isWideLayout(context) ? 24 : 16;

/// The shared Sagittarix look, with the few parts it leaves to each app.
ThemeData buildVelvetTheme() {
  final base = buildSagittarixTheme();
  return base.copyWith(
    sliderTheme: const SliderThemeData(
      activeTrackColor: VelvetColors.neon,
      thumbColor: VelvetColors.neon,
      overlayColor: Color(0x228B5CF6),
      inactiveTrackColor: Color(0x1FFFFFFF),
      trackHeight: 3,
    ),
    badgeTheme: const BadgeThemeData(
      backgroundColor: VelvetColors.violet,
      textColor: SagittarixColors.onAccent,
    ),
  );
}
