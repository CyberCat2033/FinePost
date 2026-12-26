import 'package:flutter/material.dart';

import '../theme/app_radii.dart';
import '../theme/app_semantic_colors.dart';

/// Visual surface elevation/tint tone for [FpSurfaceCard].
enum FpSurfaceCardTone { standard, elevated, wash }

/// Rounded Material 3 surface card with strict anti-aliased shape clipping.
class FpSurfaceCard extends StatelessWidget {
  const FpSurfaceCard({
    super.key,
    required this.child,
    this.tone = FpSurfaceCardTone.standard,
    this.padding,
    this.borderRadius = AppRadii.mdBorder,
    this.borderColor,
    this.borderWidth = 1,
    this.elevation = 0,
  });

  final Widget child;
  final FpSurfaceCardTone tone;
  final EdgeInsetsGeometry? padding;
  final BorderRadius borderRadius;
  final Color? borderColor;
  final double borderWidth;
  final double elevation;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final semantic = context.semanticColors;
    final backgroundColor = switch (tone) {
      FpSurfaceCardTone.standard => scheme.surfaceContainerLow,
      FpSurfaceCardTone.elevated => scheme.surfaceContainerHigh,
      FpSurfaceCardTone.wash => semantic.studioWash,
    };

    return Material(
      color: backgroundColor,
      surfaceTintColor: Colors.transparent,
      shadowColor: scheme.shadow,
      elevation: elevation,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: borderRadius,
        side: borderWidth > 0
            ? BorderSide(
                color: borderColor ?? scheme.outlineVariant,
                width: borderWidth,
              )
            : BorderSide.none,
      ),
      child: padding != null ? Padding(padding: padding!, child: child) : child,
    );
  }
}
