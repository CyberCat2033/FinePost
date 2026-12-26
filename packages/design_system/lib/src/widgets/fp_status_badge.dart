import 'package:flutter/material.dart';

import '../theme/app_radii.dart';
import '../theme/app_semantic_colors.dart';

/// Semantic status tone for [FpStatusBadge].
enum FpStatusTone { neutral, ok, warning, error }

/// Pill status badge with a leading dot (or icon) using FinePost semantic colors.
class FpStatusBadge extends StatelessWidget {
  const FpStatusBadge({
    super.key,
    required this.label,
    this.tone = FpStatusTone.neutral,
    this.showDot = true,
    this.icon,
  });

  final String label;
  final FpStatusTone tone;
  final bool showDot;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final semantic = context.semanticColors;

    final (Color bg, Color fg) = switch (tone) {
      FpStatusTone.neutral => (
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
      ),
      FpStatusTone.ok => (semantic.okContainer, semantic.ok),
      FpStatusTone.warning => (semantic.warningContainer, semantic.warning),
      FpStatusTone.error => (scheme.errorContainer, scheme.error),
    };

    return DecoratedBox(
      decoration: BoxDecoration(color: bg, borderRadius: AppRadii.pillBorder),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon, size: 13, color: fg),
              const SizedBox(width: 5),
            ] else if (showDot) ...<Widget>[
              DecoratedBox(
                decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
                child: const SizedBox(width: 6, height: 6),
              ),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.labelSmall?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
