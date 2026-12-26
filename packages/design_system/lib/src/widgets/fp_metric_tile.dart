import 'package:flutter/material.dart';

import '../theme/app_semantic_colors.dart';
import 'fp_selectable_tile.dart';
import 'fp_status_badge.dart';
import 'fp_surface_card.dart';

/// A compact metric with an optional action to select the active trend.
class FpMetricTile extends StatelessWidget {
  const FpMetricTile({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.subtitle,
    this.tone,
    this.selected = false,
    this.onTap,
    this.semanticsLabel,
  });

  final String label;
  final String value;
  final IconData? icon;
  final String? subtitle;
  final FpStatusTone? tone;
  final bool selected;
  final VoidCallback? onTap;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final text = context.textTheme;
    final muted = selected
        ? scheme.onPrimaryContainer
        : scheme.onSurfaceVariant;
    final tint = switch (tone) {
      FpStatusTone.ok => context.semanticColors.ok,
      FpStatusTone.warning => context.semanticColors.warning,
      FpStatusTone.error => scheme.error,
      FpStatusTone.neutral || null => muted,
    };
    const padding = EdgeInsets.symmetric(horizontal: 12, vertical: 10);
    final content = DefaultTextStyle.merge(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 17,
                  color: tone == null ? scheme.primary : tint,
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  style: text.labelMedium?.copyWith(
                    color: subtitle == null && icon == null ? tint : muted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: text.headlineSmall?.copyWith(
              color: selected ? scheme.onPrimaryContainer : scheme.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (subtitle != null)
            Text(subtitle!, style: text.labelSmall?.copyWith(color: tint)),
        ],
      ),
    );
    if (onTap != null) {
      return FpSurfaceCard(
        child: FpSelectableTile(
          selected: selected,
          onTap: onTap,
          semanticLabel: semanticsLabel,
          padding: padding,
          child: content,
        ),
      );
    }
    return Semantics(
      label: semanticsLabel,
      excludeSemantics: semanticsLabel != null,
      child: FpSurfaceCard(
        padding: padding,
        borderColor: selected ? scheme.primary : null,
        child: content,
      ),
    );
  }
}
