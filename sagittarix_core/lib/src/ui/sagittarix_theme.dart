// Shared look of the Sagittarix ecosystem.
// Deliberately self-contained (depends only on Flutter and window_manager).
// Lives in the shared `sagittarix_core` package used by every app in the
// ecosystem (sagitt.puppy, SagittBrowser, ...). Palette and shapes follow
// sagitt.puppy's "dark glass + neon accent" theme.
export 'sagittarix_effects.dart';
export 'sagittarix_window.dart';

import 'package:flutter/material.dart';

abstract final class SagittarixColors {
  static const defaultAccent = Color(0xFF8B5CF6);
  static const accentChoices = <String, Color>{
    'Violet': Color(0xFF8B5CF6),
    'Hot pink': Color(0xFFFF4FA3),
    'Cyan': Color(0xFF22D3EE),
    'Lime': Color(0xFFA3E635),
    'Amber': Color(0xFFFBBF24),
  };

  static const ink = Color(0xFFEDEBF5); // primary text on dark surfaces
  static const onAccent = Color(0xFF0B0A12); // text on accent fills
  static const muted = Color(0xFFA7A3B8);
  static const bg = Color(0xFF0B0A12);
  static const card = Color(0xFF16131F);
  static const glass = Color(0x0DFFFFFF);
  static const glassBorder = Color(0x1AFFFFFF);
  static const menu = Color(0xFF1C1830);
  static const dialog = Color(0xFF17142A);
  static const snack = Color(0xFF221D33);
}

abstract final class SagittarixShapes {
  static const radius = BorderRadius.all(Radius.circular(20));
  static const smallRadius = BorderRadius.all(Radius.circular(12));
  static const border = BorderSide(color: SagittarixColors.glassBorder);
}

/// Lighter accent for text and icons on dark surfaces.
Color accentLight(Color accent) => Color.lerp(accent, Colors.white, .3)!;

List<BoxShadow> accentGlow(
  Color accent, [
  double alpha = .35,
  double blur = 24,
]) => [
  BoxShadow(
    color: accent.withValues(alpha: alpha),
    blurRadius: blur,
  ),
];

/// The calendar in the look of the other dialogs.
DatePickerThemeData sagittarixDatePicker() => const DatePickerThemeData(
  backgroundColor: SagittarixColors.dialog,
  surfaceTintColor: Colors.transparent,
  shape: RoundedRectangleBorder(
    borderRadius: SagittarixShapes.radius,
    side: SagittarixShapes.border,
  ),
);

/// The clock in the look of the other dialogs.
TimePickerThemeData sagittarixTimePicker(Color accent) {
  final selected = WidgetStateColor.resolveWith(
    (s) => s.contains(WidgetState.selected)
        ? accent.withValues(alpha: .35)
        : SagittarixColors.glass,
  );
  return TimePickerThemeData(
    backgroundColor: SagittarixColors.dialog,
    shape: const RoundedRectangleBorder(
      borderRadius: SagittarixShapes.radius,
      side: SagittarixShapes.border,
    ),
    dialBackgroundColor: SagittarixColors.glass,
    hourMinuteColor: selected,
    hourMinuteTextColor: SagittarixColors.ink,
    dayPeriodColor: selected,
    dayPeriodTextColor: SagittarixColors.ink,
    dayPeriodBorderSide: SagittarixShapes.border,
  );
}

ThemeData buildSagittarixTheme([
  Color accent = SagittarixColors.defaultAccent,
]) {
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  const inputRadius = SagittarixShapes.smallRadius;
  const strong = TextStyle(fontWeight: FontWeight.w700);
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: SagittarixColors.bg,
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        for (final p in TargetPlatform.values)
          p: const FadeForwardsPageTransitionsBuilder(),
      },
    ),
    colorScheme: ColorScheme.fromSeed(
      seedColor: accent,
      brightness: Brightness.dark,
      surface: SagittarixColors.card,
      primary: accent,
      onPrimary: SagittarixColors.onAccent,
      secondary: accent,
      onSecondary: SagittarixColors.onAccent,
      onSurface: SagittarixColors.ink,
      outline: SagittarixColors.glassBorder,
    ),
    fontFamilyFallback: const ['Segoe UI', 'Roboto', 'Helvetica Neue', 'Arial'],
    textTheme: const TextTheme(
      displayMedium: TextStyle(
        color: SagittarixColors.ink,
        fontWeight: FontWeight.w800,
      ),
      headlineMedium: TextStyle(
        color: SagittarixColors.ink,
        fontWeight: FontWeight.w800,
        letterSpacing: -.4,
      ),
      headlineSmall: TextStyle(
        color: SagittarixColors.ink,
        fontWeight: FontWeight.w800,
      ),
      titleLarge: TextStyle(
        color: SagittarixColors.ink,
        fontWeight: FontWeight.w800,
      ),
      titleMedium: TextStyle(
        color: SagittarixColors.ink,
        fontWeight: FontWeight.w700,
      ),
      bodyMedium: TextStyle(color: SagittarixColors.ink, height: 1.5),
      bodySmall: TextStyle(color: SagittarixColors.muted, height: 1.4),
      labelLarge: TextStyle(
        color: SagittarixColors.ink,
        fontWeight: FontWeight.w700,
      ),
      labelSmall: TextStyle(
        color: SagittarixColors.muted,
        fontWeight: FontWeight.w600,
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: SagittarixColors.glassBorder,
      thickness: 1,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: SagittarixColors.glass,
      isDense: true,
      border: const OutlineInputBorder(
        borderRadius: inputRadius,
        borderSide: SagittarixShapes.border,
      ),
      enabledBorder: const OutlineInputBorder(
        borderRadius: inputRadius,
        borderSide: SagittarixShapes.border,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: inputRadius,
        borderSide: BorderSide(color: accent, width: 2),
      ),
    ),
    cardTheme: const CardThemeData(
      color: SagittarixColors.card,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: SagittarixShapes.radius,
        side: SagittarixShapes.border,
      ),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: SagittarixColors.dialog,
      shape: RoundedRectangleBorder(
        borderRadius: SagittarixShapes.radius,
        side: SagittarixShapes.border,
      ),
    ),
    datePickerTheme: sagittarixDatePicker(),
    timePickerTheme: sagittarixTimePicker(accent),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: SagittarixColors.dialog,
      showDragHandle: true,
    ),
    canvasColor: SagittarixColors.menu,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      foregroundColor: SagittarixColors.ink,
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: Colors.transparent,
      indicatorColor: accent.withValues(alpha: .22),
      selectedIconTheme: IconThemeData(color: accentLight(accent)),
      unselectedIconTheme: const IconThemeData(color: SagittarixColors.muted),
      selectedLabelTextStyle: TextStyle(
        color: accentLight(accent),
        fontWeight: FontWeight.w700,
      ),
      unselectedLabelTextStyle: const TextStyle(color: SagittarixColors.muted),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: SagittarixColors.card,
      indicatorColor: accent.withValues(alpha: .22),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected)
              ? accentLight(accent)
              : SagittarixColors.muted,
        ),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: SagittarixColors.glass,
        foregroundColor: SagittarixColors.ink,
        selectedBackgroundColor: accent,
        selectedForegroundColor: SagittarixColors.onAccent,
        side: const BorderSide(color: SagittarixColors.glassBorder),
      ),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: const WidgetStatePropertyAll(SagittarixColors.menu),
        shape: WidgetStatePropertyAll(shape),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: SagittarixColors.menu,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: SagittarixColors.glassBorder),
      ),
      textStyle: const TextStyle(color: SagittarixColors.ink, fontSize: 12),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: SagittarixColors.menu,
      shape: shape,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: SagittarixColors.snack,
      contentTextStyle: const TextStyle(color: SagittarixColors.ink),
      shape: shape,
      behavior: SnackBarBehavior.floating,
    ),
    switchTheme: SwitchThemeData(
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      trackColor: WidgetStateProperty.resolveWith(
        (s) =>
            s.contains(WidgetState.selected) ? accent : const Color(0x26FFFFFF),
      ),
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? SagittarixColors.onAccent
            : SagittarixColors.ink,
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: accent,
      linearTrackColor: const Color(0x14FFFFFF),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: SagittarixColors.glass,
      selectedColor: accent.withValues(alpha: .25),
      side: SagittarixShapes.border,
      shape: const StadiumBorder(),
      labelStyle: const TextStyle(color: SagittarixColors.ink),
      secondaryLabelStyle: const TextStyle(color: SagittarixColors.ink),
      checkmarkColor: accentLight(accent),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        foregroundColor: SagittarixColors.onAccent,
        backgroundColor: accent,
        disabledBackgroundColor: const Color(0x14FFFFFF),
        disabledForegroundColor: SagittarixColors.muted,
        elevation: 0,
        textStyle: const TextStyle(fontWeight: FontWeight.w800),
        shape: shape,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: SagittarixColors.ink,
        backgroundColor: SagittarixColors.glass,
        side: const BorderSide(color: Color(0x24FFFFFF)),
        textStyle: strong,
        shape: shape,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: accentLight(accent),
        shape: shape,
        textStyle: strong,
      ),
    ),
  );
}
