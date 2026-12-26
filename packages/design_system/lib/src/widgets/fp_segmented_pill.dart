import 'package:flutter/material.dart';

import '../motion/app_motion.dart';
import '../theme/app_radii.dart';
import '../theme/app_semantic_colors.dart';

/// Descriptor for a single segment inside [FpSegmentedPill].
@immutable
class FpSegmentItem<T> {
  const FpSegmentItem({
    required this.value,
    required this.label,
    this.icon,
    this.enabled = true,
    this.tooltip,
  });

  final T value;
  final String label;
  final IconData? icon;
  final bool enabled;
  final String? tooltip;
}

/// Compact Material 3 pill segmented toggle with clipped pill ink, keyboard
/// focus parity, optional icons, and disabled item support.
class FpSegmentedPill<T> extends StatelessWidget {
  const FpSegmentedPill({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
    this.expand = false,
    this.compact = false,
    this.semanticLabel,
  });

  final List<FpSegmentItem<T>> items;
  final T selected;
  final ValueChanged<T> onSelected;
  final bool expand;
  final bool compact;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;

    return Semantics(
      container: true,
      label: semanticLabel,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surfaceContainer,
          borderRadius: AppRadii.pillBorder,
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            children: <Widget>[
              for (var i = 0; i < items.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 2),
                if (expand)
                  Expanded(
                    child: _SegmentButton<T>(
                      item: items[i],
                      selected: items[i].value == selected,
                      compact: compact,
                      expand: true,
                      onPressed: () => onSelected(items[i].value),
                    ),
                  )
                else
                  _SegmentButton<T>(
                    item: items[i],
                    selected: items[i].value == selected,
                    compact: compact,
                    expand: false,
                    onPressed: () => onSelected(items[i].value),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SegmentButton<T> extends StatefulWidget {
  const _SegmentButton({
    required this.item,
    required this.selected,
    required this.compact,
    required this.expand,
    required this.onPressed,
  });

  final FpSegmentItem<T> item;
  final bool selected;
  final bool compact;
  final bool expand;
  final VoidCallback onPressed;

  @override
  State<_SegmentButton<T>> createState() => _SegmentButtonState<T>();
}

class _SegmentButtonState<T> extends State<_SegmentButton<T>> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final enabled = widget.item.enabled;
    final selected = widget.selected;

    final Color bg;
    if (selected) {
      bg = scheme.primaryContainer;
    } else if (_hovered && enabled) {
      bg = scheme.onSurface.withValues(alpha: 0.08);
    } else {
      bg = Colors.transparent;
    }

    final Color fg = selected
        ? scheme.onPrimaryContainer
        : (_hovered && enabled ? scheme.onSurface : scheme.onSurfaceVariant);

    final padding = widget.compact
        ? const EdgeInsets.symmetric(horizontal: 9, vertical: 5)
        : const EdgeInsets.symmetric(horizontal: 12, vertical: 6);

    Widget button = AnimatedContainer(
      duration: AppMotion.duration(context, AppMotion.fast),
      curve: AppMotion.standard,
      decoration: ShapeDecoration(
        color: bg,
        shape: StadiumBorder(
          side: _focused
              ? BorderSide(color: scheme.primary, width: 1.5)
              : BorderSide.none,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        shape: const StadiumBorder(),
        child: InkWell(
          onTap: enabled ? widget.onPressed : null,
          canRequestFocus: enabled,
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
            opacity: enabled ? 1.0 : 0.45,
            child: ExcludeSemantics(
              child: Padding(
                padding: padding,
                child: Row(
                  mainAxisSize: widget.expand
                      ? MainAxisSize.max
                      : MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    if (widget.item.icon != null) ...<Widget>[
                      Icon(widget.item.icon, size: 15, color: fg),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(
                        widget.item.label,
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

    if (widget.item.tooltip != null) {
      button = Tooltip(
        message: widget.item.tooltip!,
        excludeFromSemantics: true,
        child: button,
      );
    }

    return Semantics(
      container: true,
      button: true,
      selected: selected,
      enabled: enabled,
      label: widget.item.label,
      hint: !enabled ? widget.item.tooltip : null,
      child: button,
    );
  }
}
