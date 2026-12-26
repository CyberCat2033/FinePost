import 'package:flutter/material.dart';

import '../motion/app_motion.dart';
import '../theme/app_semantic_colors.dart';

/// Rounded pill filter/toggle chip with clipped ink and keyboard/mouse parity.
class FpFilterChip extends StatefulWidget {
  const FpFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.icon,
    this.enabled = true,
    this.tooltip,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final IconData? icon;
  final bool enabled;
  final String? tooltip;

  @override
  State<FpFilterChip> createState() => _FpFilterChipState();
}

class _FpFilterChipState extends State<FpFilterChip> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final interactive = widget.enabled && widget.onSelected != null;

    final Color bg = widget.selected
        ? scheme.primaryContainer
        : (_hovered && interactive
              ? scheme.surfaceContainerHigh
              : scheme.surfaceContainer);
    final Color fg = widget.selected
        ? scheme.onPrimaryContainer
        : (_hovered && interactive
              ? scheme.onSurface
              : scheme.onSurfaceVariant);

    final BorderSide side;
    if (_focused) {
      side = BorderSide(color: scheme.primary, width: 1.5);
    } else if (widget.selected) {
      side = const BorderSide(color: Colors.transparent);
    } else if (_hovered && interactive) {
      side = BorderSide(color: scheme.outline);
    } else {
      side = BorderSide(color: scheme.outlineVariant);
    }

    Widget chip = AnimatedContainer(
      duration: AppMotion.duration(context, AppMotion.fast),
      curve: AppMotion.standard,
      constraints: const BoxConstraints(minHeight: 30),
      decoration: ShapeDecoration(
        color: bg,
        shape: StadiumBorder(side: side),
      ),
      child: Material(
        color: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        shape: const StadiumBorder(),
        child: InkWell(
          onTap: interactive
              ? () => widget.onSelected!(!widget.selected)
              : null,
          canRequestFocus: interactive,
          onHover: (value) {
            if (_hovered != value) setState(() => _hovered = value);
          },
          onFocusChange: (value) {
            if (_focused != value) setState(() => _focused = value);
          },
          customBorder: const StadiumBorder(),
          hoverColor: Colors.transparent,
          focusColor: Colors.transparent,
          child: Opacity(
            opacity: interactive ? 1.0 : 0.45,
            child: ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (widget.icon != null) ...<Widget>[
                      Icon(widget.icon, size: 14, color: fg),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.labelMedium?.copyWith(
                          color: fg,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (widget.tooltip != null) {
      chip = Tooltip(
        message: widget.tooltip!,
        excludeFromSemantics: true,
        child: chip,
      );
    }

    return Semantics(
      container: true,
      button: true,
      selected: widget.selected,
      enabled: interactive,
      label: widget.label,
      hint: !interactive ? widget.tooltip : null,
      child: chip,
    );
  }
}
