import 'package:flutter/material.dart';

/// Controls whether UI surfaces stay strictly achromatic for color-accurate
/// photo curation or adapt dynamically to the active photo group's palette.
enum ThemeCanvasMode { neutral, dynamicMaterialYou }

/// FinePost semantic colors extending Material 3 [ColorScheme].
@immutable
class AppSemanticColors extends ThemeExtension<AppSemanticColors> {
  const AppSemanticColors({
    required this.ok,
    required this.okContainer,
    required this.warning,
    required this.warningContainer,
    required this.photoMatte,
    required this.photoPaper,
    required this.studioWash,
    required this.studioDot,
    required this.surfaceLowest,
    required this.surfaceHighest,
  });

  final Color ok;
  final Color okContainer;
  final Color warning;
  final Color warningContainer;
  final Color photoMatte;
  final Color photoPaper;
  final Color studioWash;
  final Color studioDot;
  final Color surfaceLowest;
  final Color surfaceHighest;

  /// Builds harmonized semantic tokens from a [ColorScheme] and [canvasMode].
  factory AppSemanticColors.fromColorScheme(
    ColorScheme scheme, {
    required ThemeCanvasMode canvasMode,
  }) {
    final isDark = scheme.brightness == Brightness.dark;
    final okColor = isDark ? const Color(0xFF81C995) : const Color(0xFF1B7F42);
    final okCont = isDark
        ? okColor.withValues(alpha: 0.16)
        : okColor.withValues(alpha: 0.12);
    final warnColor = isDark
        ? const Color(0xFFFDD663)
        : const Color(0xFF9E6500);
    final warnCont = isDark
        ? warnColor.withValues(alpha: 0.15)
        : const Color(0xFFBA7800).withValues(alpha: 0.14);

    // Matte stays neutral even in dynamic mode so white-balance inspection
    // around photos remains reliable.
    final matte = isDark ? const Color(0xFF101012) : const Color(0xFFEBEBF0);
    final wash = Color.alphaBlend(
      scheme.primaryContainer.withValues(alpha: 0.22),
      scheme.surfaceContainerLow,
    );

    return AppSemanticColors(
      ok: okColor,
      okContainer: okCont,
      warning: warnColor,
      warningContainer: warnCont,
      photoMatte: matte,
      photoPaper: const Color(0xFFFFFFFF),
      studioWash: wash,
      studioDot: scheme.outline.withValues(alpha: 0.48),
      surfaceLowest: scheme.surfaceContainerLowest,
      surfaceHighest: scheme.surfaceContainerHighest,
    );
  }

  @override
  AppSemanticColors copyWith({
    Color? ok,
    Color? okContainer,
    Color? warning,
    Color? warningContainer,
    Color? photoMatte,
    Color? photoPaper,
    Color? studioWash,
    Color? studioDot,
    Color? surfaceLowest,
    Color? surfaceHighest,
  }) {
    return AppSemanticColors(
      ok: ok ?? this.ok,
      okContainer: okContainer ?? this.okContainer,
      warning: warning ?? this.warning,
      warningContainer: warningContainer ?? this.warningContainer,
      photoMatte: photoMatte ?? this.photoMatte,
      photoPaper: photoPaper ?? this.photoPaper,
      studioWash: studioWash ?? this.studioWash,
      studioDot: studioDot ?? this.studioDot,
      surfaceLowest: surfaceLowest ?? this.surfaceLowest,
      surfaceHighest: surfaceHighest ?? this.surfaceHighest,
    );
  }

  @override
  AppSemanticColors lerp(
    covariant ThemeExtension<AppSemanticColors>? other,
    double t,
  ) {
    if (other is! AppSemanticColors) return this;
    return AppSemanticColors(
      ok: Color.lerp(ok, other.ok, t) ?? ok,
      okContainer: Color.lerp(okContainer, other.okContainer, t) ?? okContainer,
      warning: Color.lerp(warning, other.warning, t) ?? warning,
      warningContainer:
          Color.lerp(warningContainer, other.warningContainer, t) ??
          warningContainer,
      photoMatte: Color.lerp(photoMatte, other.photoMatte, t) ?? photoMatte,
      photoPaper: Color.lerp(photoPaper, other.photoPaper, t) ?? photoPaper,
      studioWash: Color.lerp(studioWash, other.studioWash, t) ?? studioWash,
      studioDot: Color.lerp(studioDot, other.studioDot, t) ?? studioDot,
      surfaceLowest:
          Color.lerp(surfaceLowest, other.surfaceLowest, t) ?? surfaceLowest,
      surfaceHighest:
          Color.lerp(surfaceHighest, other.surfaceHighest, t) ?? surfaceHighest,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppSemanticColors &&
        other.ok == ok &&
        other.okContainer == okContainer &&
        other.warning == warning &&
        other.warningContainer == warningContainer &&
        other.photoMatte == photoMatte &&
        other.photoPaper == photoPaper &&
        other.studioWash == studioWash &&
        other.studioDot == studioDot &&
        other.surfaceLowest == surfaceLowest &&
        other.surfaceHighest == surfaceHighest;
  }

  @override
  int get hashCode => Object.hash(
    ok,
    okContainer,
    warning,
    warningContainer,
    photoMatte,
    photoPaper,
    studioWash,
    studioDot,
    surfaceLowest,
    surfaceHighest,
  );
}

/// Convenience theme getters for screens and shared widgets.
extension FpThemeContext on BuildContext {
  ColorScheme get colorScheme => Theme.of(this).colorScheme;

  TextTheme get textTheme => Theme.of(this).textTheme;

  AppSemanticColors get semanticColors {
    final theme = Theme.of(this);
    return theme.extension<AppSemanticColors>() ??
        AppSemanticColors.fromColorScheme(
          theme.colorScheme,
          canvasMode: ThemeCanvasMode.neutral,
        );
  }
}
