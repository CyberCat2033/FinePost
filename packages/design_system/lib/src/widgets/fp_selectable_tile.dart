import 'package:flutter/material.dart';

import '../motion/app_motion.dart';
import '../theme/app_radii.dart';
import '../theme/app_semantic_colors.dart';

/// Selectable tile with keyboard + mouse parity, strict rounded-shape clipping,
/// unified hover/focus/selected styling, and drag-target visual feedback.
class FpSelectableTile extends StatefulWidget {
  const FpSelectableTile({
    super.key,
    required this.child,
    this.selected = false,
    this.enabled = true,
    this.isDragTargetActive = false,
    this.onTap,
    this.onHoverChanged,
    this.onFocusChanged,
    this.focusNode,
    this.autofocus = false,
    this.borderRadius = AppRadii.mdBorder,
    this.padding = const EdgeInsets.all(8),
    this.semanticLabel,
    this.tooltip,
  });

  final Widget child;
  final bool selected;
  final bool enabled;
  final bool isDragTargetActive;
  final VoidCallback? onTap;
  final ValueChanged<bool>? onHoverChanged;
  final ValueChanged<bool>? onFocusChanged;
  final FocusNode? focusNode;
  final bool autofocus;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final String? semanticLabel;
  final String? tooltip;

  @override
  State<FpSelectableTile> createState() => _FpSelectableTileState();
}

class _FpSelectableTileState extends State<FpSelectableTile> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final interactive = widget.enabled && widget.onTap != null;
    final emphasized = widget.selected || widget.isDragTargetActive;

    final Color backgroundColor;
    if (emphasized) {
      backgroundColor = scheme.primaryContainer;
    } else if (_hovered || _focused) {
      backgroundColor = scheme.surfaceContainerHigh;
    } else {
      backgroundColor = Colors.transparent;
    }

    final Color foregroundColor = emphasized
        ? scheme.onPrimaryContainer
        : scheme.onSurface;

    final BorderSide borderSide;
    if (widget.isDragTargetActive) {
      borderSide = BorderSide.none;
    } else if (_focused) {
      borderSide = BorderSide(color: scheme.primary, width: 2);
    } else if (widget.selected) {
      borderSide = BorderSide(color: scheme.primary, width: 1.5);
    } else if (_hovered) {
      borderSide = BorderSide(color: scheme.outline);
    } else {
      borderSide = const BorderSide(color: Colors.transparent);
    }

    final shape = RoundedRectangleBorder(
      borderRadius: widget.borderRadius,
      side: borderSide,
    );

    Widget tile = AnimatedContainer(
      duration: AppMotion.duration(context, AppMotion.fast),
      curve: AppMotion.standard,
      decoration: ShapeDecoration(color: backgroundColor, shape: shape),
      child: Material(
        color: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: widget.borderRadius),
        child: InkWell(
          focusNode: widget.focusNode,
          autofocus: widget.autofocus,
          canRequestFocus: widget.enabled,
          onTap: interactive ? widget.onTap : null,
          onHover: (value) {
            if (_hovered != value) {
              setState(() => _hovered = value);
              widget.onHoverChanged?.call(value);
            }
          },
          onFocusChange: (value) {
            if (_focused != value) {
              setState(() => _focused = value);
              widget.onFocusChanged?.call(value);
            }
          },
          customBorder: RoundedRectangleBorder(
            borderRadius: widget.borderRadius,
          ),
          splashColor: scheme.primary.withValues(alpha: 0.12),
          hoverColor: Colors.transparent,
          focusColor: Colors.transparent,
          child: Opacity(
            opacity: widget.enabled ? 1.0 : 0.5,
            child: IconTheme.merge(
              data: IconThemeData(color: foregroundColor),
              child: DefaultTextStyle.merge(
                style: TextStyle(color: foregroundColor),
                child: Padding(
                  padding: widget.padding,
                  child: ExcludeSemantics(
                    excluding: widget.semanticLabel != null,
                    child: widget.child,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (widget.isDragTargetActive) {
      tile = CustomPaint(
        foregroundPainter: _DashedRRectPainter(
          color: scheme.primary,
          borderRadius: widget.borderRadius,
        ),
        child: tile,
      );
    }

    if (widget.tooltip != null) {
      tile = Tooltip(
        message: widget.tooltip!,
        excludeFromSemantics: widget.semanticLabel != null,
        child: tile,
      );
    }

    return Semantics(
      container: true,
      button: true,
      selected: widget.selected,
      enabled: widget.enabled,
      label: widget.semanticLabel,
      child: tile,
    );
  }
}

class _DashedRRectPainter extends CustomPainter {
  const _DashedRRectPainter({required this.color, required this.borderRadius});

  final Color color;
  final BorderRadius borderRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    final rect = Offset.zero & size;
    final rrect = borderRadius.toRRect(rect).deflate(1);
    final path = Path()..addRRect(rrect);

    const dashLength = 6.0;
    const gapLength = 4.0;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = (distance + dashLength).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashLength + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRRectPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.borderRadius != borderRadius;
  }
}
