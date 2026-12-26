import 'package:flutter/material.dart';

import 'app_radii.dart';
import 'app_semantic_colors.dart';

/// Named Material You seed colors so app screens never hardcode [Color] literals.
abstract final class FpPaletteSeeds {
  static const Color defaultSeed = Color(0xFF1A5FC4);
  static const Color autumn = Color(0xFFD86C1F);
  static const Color neon = Color(0xFF3F5CE6);
  static const Color alpine = Color(0xFF18805B);

  /// Resolves a named seed (`autumn`, `neon`, `alpine`) or `#RRGGBB` hex string.
  static Color resolve(String? seed) {
    if (seed == null || seed.isEmpty) return defaultSeed;
    switch (seed) {
      case 'autumn':
        return autumn;
      case 'neon':
        return neon;
      case 'alpine':
        return alpine;
    }
    final hex = seed.startsWith('#') ? seed.substring(1) : seed;
    if (hex.length == 6) {
      final rgb = int.tryParse(hex, radix: 16);
      if (rgb != null) {
        return Color(0xFF000000 | rgb);
      }
    }
    return defaultSeed;
  }
}

/// Single source of truth for FinePost Material 3 themes.
abstract final class AppTheme {
  static ThemeData create({
    required Brightness brightness,
    required ThemeCanvasMode canvasMode,
    Color? dynamicSeedColor,
  }) {
    final scheme = switch (canvasMode) {
      ThemeCanvasMode.neutral =>
        brightness == Brightness.dark
            ? _neutralDarkScheme
            : _neutralLightScheme,
      ThemeCanvasMode.dynamicMaterialYou => ColorScheme.fromSeed(
        seedColor: dynamicSeedColor ?? FpPaletteSeeds.defaultSeed,
        brightness: brightness,
      ),
    };

    final semantic = AppSemanticColors.fromColorScheme(
      scheme,
      canvasMode: canvasMode,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      visualDensity: VisualDensity.standard,
      scaffoldBackgroundColor: scheme.surface,
      extensions: <ThemeExtension<dynamic>>[semantic],
    );

    final textTheme = base.textTheme;
    final labelStyle = textTheme.labelLarge?.copyWith(
      fontWeight: FontWeight.w600,
    );

    return base.copyWith(
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.mdBorder,
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainer,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        border: OutlineInputBorder(
          borderRadius: AppRadii.smBorder,
          borderSide: BorderSide(color: scheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadii.smBorder,
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadii.smBorder,
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppRadii.smBorder,
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: AppRadii.smBorder,
          borderSide: BorderSide(color: scheme.error, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 36),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          shape: const StadiumBorder(),
          textStyle: labelStyle,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 36),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          shape: const StadiumBorder(),
          foregroundColor: scheme.onSurface,
          side: BorderSide(color: scheme.outline),
          textStyle: labelStyle,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 36),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          shape: const StadiumBorder(),
          textStyle: labelStyle,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: const WidgetStatePropertyAll<OutlinedBorder>(StadiumBorder()),
          side: WidgetStatePropertyAll<BorderSide>(
            BorderSide(color: scheme.outlineVariant),
          ),
          backgroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.selected)) {
              return scheme.primaryContainer;
            }
            return scheme.surfaceContainer;
          }),
          foregroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.selected)) {
              return scheme.onPrimaryContainer;
            }
            return scheme.onSurfaceVariant;
          }),
          textStyle: WidgetStatePropertyAll<TextStyle?>(
            textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: scheme.surfaceContainer,
        selectedColor: scheme.primaryContainer,
        disabledColor: scheme.surfaceContainer,
        side: BorderSide(color: scheme.outlineVariant),
        shape: const StadiumBorder(),
        labelStyle: textTheme.labelMedium?.copyWith(
          color: scheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
        secondaryLabelStyle: textTheme.labelMedium?.copyWith(
          color: scheme.onPrimaryContainer,
          fontWeight: FontWeight.w600,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 4,
        activeTrackColor: scheme.primary,
        inactiveTrackColor: scheme.surfaceContainerHighest,
        thumbColor: scheme.primary,
        overlayColor: scheme.primary.withValues(alpha: 0.14),
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 15),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.xlBorder,
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: scheme.inverseSurface,
          borderRadius: AppRadii.xsBorder,
        ),
        textStyle: textTheme.labelSmall?.copyWith(
          color: scheme.onInverseSurface,
        ),
        waitDuration: const Duration(milliseconds: 450),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        indicatorColor: scheme.primaryContainer,
        indicatorShape: const StadiumBorder(),
        selectedIconTheme: IconThemeData(color: scheme.onPrimaryContainer),
        unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
        selectedLabelTextStyle: textTheme.labelSmall?.copyWith(
          color: scheme.onSurface,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelTextStyle: textTheme.labelSmall?.copyWith(
          color: scheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll<double>(6),
        radius: const Radius.circular(AppRadii.pill),
        thumbColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.dragged) ||
              states.contains(WidgetState.hovered)) {
            return scheme.outline;
          }
          return scheme.outline.withValues(alpha: 0.55);
        }),
      ),
    );
  }

  static const ColorScheme _neutralDarkScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: Color(0xFF8AB4F8),
    onPrimary: Color(0xFF0B254A),
    primaryContainer: Color(0xFF1D3557),
    onPrimaryContainer: Color(0xFFD3E3FD),
    secondary: Color(0xFFB4C0D3),
    onSecondary: Color(0xFF1E242D),
    secondaryContainer: Color(0xFF282C34),
    onSecondaryContainer: Color(0xFFD8DEE9),
    tertiary: Color(0xFFA8C7FA),
    onTertiary: Color(0xFF0B254A),
    tertiaryContainer: Color(0xFF252A34),
    onTertiaryContainer: Color(0xFFD3E3FD),
    error: Color(0xFFF28B82),
    onError: Color(0xFF601410),
    errorContainer: Color(0xFF3F2220),
    onErrorContainer: Color(0xFFF9DEDC),
    surface: Color(0xFF141416),
    onSurface: Color(0xFFECECEF),
    onSurfaceVariant: Color(0xFFA2A2AB),
    surfaceDim: Color(0xFF101012),
    surfaceBright: Color(0xFF313137),
    surfaceContainerLowest: Color(0xFF101012),
    surfaceContainerLow: Color(0xFF1A1A1D),
    surfaceContainer: Color(0xFF202024),
    surfaceContainerHigh: Color(0xFF28282D),
    surfaceContainerHighest: Color(0xFF313137),
    outline: Color(0xFF3F3F48),
    outlineVariant: Color(0xFF2B2B32),
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    inverseSurface: Color(0xFFECECEF),
    onInverseSurface: Color(0xFF1A1A1D),
    inversePrimary: Color(0xFF1A5FC4),
    surfaceTint: Colors.transparent,
  );

  static const ColorScheme _neutralLightScheme = ColorScheme(
    brightness: Brightness.light,
    primary: Color(0xFF1A5FC4),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFD6E4FF),
    onPrimaryContainer: Color(0xFF0B2C63),
    secondary: Color(0xFF4A5161),
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFE4E6ED),
    onSecondaryContainer: Color(0xFF262933),
    tertiary: Color(0xFF3C5C8E),
    onTertiary: Color(0xFFFFFFFF),
    tertiaryContainer: Color(0xFFDCE5F5),
    onTertiaryContainer: Color(0xFF162847),
    error: Color(0xFFC42B1C),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFFCE8E6),
    onErrorContainer: Color(0xFF690005),
    surface: Color(0xFFF7F7F9),
    onSurface: Color(0xFF18181B),
    onSurfaceVariant: Color(0xFF5A5A66),
    surfaceDim: Color(0xFFDCDCE2),
    surfaceBright: Color(0xFFFFFFFF),
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFF7F7F9),
    surfaceContainer: Color(0xFFF0F0F3),
    surfaceContainerHigh: Color(0xFFE6E6EB),
    surfaceContainerHighest: Color(0xFFDCDCE2),
    outline: Color(0xFFBDBDC7),
    outlineVariant: Color(0xFFDFDFE6),
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    inverseSurface: Color(0xFF242428),
    onInverseSurface: Color(0xFFF7F7F9),
    inversePrimary: Color(0xFF8AB4F8),
    surfaceTint: Colors.transparent,
  );
}
