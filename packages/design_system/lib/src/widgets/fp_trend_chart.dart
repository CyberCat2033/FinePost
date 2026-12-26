import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../motion/app_motion.dart';
import '../theme/app_radii.dart';
import '../theme/app_semantic_colors.dart';

/// A snapshot with caller-localized display text. A null value is unavailable.
@immutable
class FpTrendPoint {
  const FpTrendPoint({
    required this.label,
    required this.value,
    this.formattedValue,
    this.tooltip,
  });

  final String label;
  final double? value;
  final String? formattedValue;
  final String? tooltip;

  double? get _reading => value?.isFinite == true ? value : null;

  String get _readout =>
      tooltip ?? '$label · ${_reading == null ? '—' : formattedValue ?? value}';
}

/// A single series in chronological order, initially showing its latest reading.
class FpTrendChart extends StatefulWidget {
  const FpTrendChart({
    super.key,
    required this.points,
    required this.emptyLabel,
    this.semanticsLabel,
    this.height = 160,
  });

  final List<FpTrendPoint> points;
  final String emptyLabel;
  final String? semanticsLabel;
  final double height;

  @override
  State<FpTrendChart> createState() => _FpTrendChartState();
}

class _FpTrendChartState extends State<FpTrendChart> {
  final _focus = FocusNode();
  int? _selection;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final points = widget.points;
    final values = points.map((p) => p._reading).toList();
    final latest = values.lastIndexWhere((v) => v != null);
    if (latest < 0) {
      return SizedBox(
        height: widget.height,
        child: Center(
          child: Text(
            widget.emptyLabel,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    final last = points.length - 1;
    final index = math.min(_selection ?? latest, last);
    void select(int slot) {
      final next = slot.clamp(0, last);
      if (next != index) {
        setState(() => _selection = next == latest ? null : next);
      }
    }

    final readout = points[index]._readout;
    String summary(int i) =>
        '${points[i]._readout} (${i + 1}/${points.length})';
    final finite = values.whereType<double>();
    final low = finite.reduce(math.min);
    final high = finite.reduce(math.max);
    final heights = [
      for (final v in values)
        v == null
            ? null
            : high == low
            ? 0.5
            : (high - v) / (high - low),
    ];
    final reduced = MediaQuery.disableAnimationsOf(context);

    return Focus(
      focusNode: _focus,
      onFocusChange: (_) => setState(() {}),
      onKeyEvent: (_, event) {
        final keyboard = HardwareKeyboard.instance;
        if (event is KeyUpEvent ||
            keyboard.isAltPressed ||
            keyboard.isControlPressed ||
            keyboard.isMetaPressed) {
          return KeyEventResult.ignored;
        }
        final delta = switch (event.logicalKey) {
          LogicalKeyboardKey.arrowLeft => -1,
          LogicalKeyboardKey.arrowRight => 1,
          _ => 0,
        };
        if (delta == 0) return KeyEventResult.ignored;
        select(index + delta);
        return KeyEventResult.handled;
      },
      child: Semantics(
        excludeSemantics: true,
        slider: true,
        label:
            widget.semanticsLabel ??
            '${points.first.label} – ${points.last.label}',
        value: summary(index),
        increasedValue: index < last ? summary(index + 1) : null,
        decreasedValue: index > 0 ? summary(index - 1) : null,
        onIncrease: index < last ? () => select(index + 1) : null,
        onDecrease: index > 0 ? () => select(index - 1) : null,
        child: Container(
          height: widget.height,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            borderRadius: AppRadii.mdBorder,
            border: Border.all(
              color: _focus.hasFocus
                  ? scheme.primary
                  : scheme.primary.withValues(alpha: 0),
              width: 2,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                readout,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    void pick(Offset position) {
                      final fraction =
                          (position.dx - _inset) /
                          math.max(1, constraints.maxWidth - 2 * _inset);
                      select((fraction * last).round());
                    }

                    Widget plot(double progress, double active) => CustomPaint(
                      painter: _TrendPainter(scheme, heights, progress, active),
                    );

                    return MouseRegion(
                      cursor: SystemMouseCursors.precise,
                      onHover: (event) => pick(event.localPosition),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (event) {
                          _focus.requestFocus();
                          pick(event.localPosition);
                        },
                        child: reduced
                            ? plot(1, index.toDouble())
                            : TweenAnimationBuilder<double>(
                                key: ValueKey(Object.hashAll(values)),
                                tween: Tween(begin: 0, end: 1),
                                curve: AppMotion.standard,
                                duration: AppMotion.medium,
                                builder: (_, progress, _) =>
                                    TweenAnimationBuilder<double>(
                                      tween: Tween(end: index.toDouble()),
                                      curve: AppMotion.standard,
                                      duration: AppMotion.fast,
                                      builder: (_, active, _) =>
                                          plot(progress, active),
                                    ),
                              ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const _inset = 8.0;

class _TrendPainter extends CustomPainter {
  const _TrendPainter(this.scheme, this.heights, this.progress, this.active);

  final ColorScheme scheme;
  final List<double?> heights;
  final double progress;
  final double active;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(_inset);
    if (rect.isEmpty) return;
    final paint = Paint()
      ..color = scheme.outlineVariant
      ..strokeWidth = 1;
    final last = heights.length - 1;
    for (var i = 0; i <= 4; i++) {
      if (last == 0 && i != 2) continue;
      final y = rect.top + rect.height * i / 4;
      canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), paint);
    }
    double x(int i) =>
        last == 0 ? rect.center.dx : rect.left + rect.width * i / last;
    final dots = [
      for (final (i, height) in heights.indexed)
        height == null
            ? null
            : Offset(
                x(i),
                rect.center.dy + (height - 0.5) * rect.height * progress,
              ),
    ];
    final line = Path();
    final area = Path();
    for (var i = 1; i <= last; i++) {
      final a = dots[i - 1];
      final b = dots[i];
      if (a == null || b == null) continue;
      if (i == 1 || dots[i - 2] == null) {
        line.moveTo(a.dx, a.dy);
        area
          ..moveTo(a.dx, rect.bottom)
          ..lineTo(a.dx, a.dy);
      }
      final dx = (b.dx - a.dx) * 0.42;
      line.cubicTo(a.dx + dx, a.dy, b.dx - dx, b.dy, b.dx, b.dy);
      area.cubicTo(a.dx + dx, a.dy, b.dx - dx, b.dy, b.dx, b.dy);
      if (i == last || dots[i + 1] == null) {
        area
          ..lineTo(b.dx, rect.bottom)
          ..close();
      }
    }
    if (last > 0) {
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              scheme.primary.withValues(alpha: 0.2),
              scheme.primary.withValues(alpha: 0),
            ],
          ).createShader(rect),
      );
      canvas.drawPath(
        line,
        Paint()
          ..color = scheme.primary
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
    }
    paint.color = scheme.primary;
    for (var i = 0; i <= last; i++) {
      final weight = 1 - (i - active).abs().clamp(0.0, 1.0);
      final dot = dots[i];
      if (dot == null) {
        if (weight > 0) {
          canvas.drawLine(
            Offset(x(i), rect.top),
            Offset(x(i), rect.bottom),
            Paint()
              ..color = scheme.outline.withValues(alpha: weight)
              ..strokeWidth = 0,
          );
        }
        continue;
      }
      if (weight > 0) {
        canvas.drawCircle(
          dot,
          _inset,
          Paint()..color = scheme.primary.withValues(alpha: 0.16 * weight),
        );
      }
      canvas.drawCircle(dot, 3 + 2 * weight, paint);
    }
  }

  @override
  bool shouldRepaint(_TrendPainter oldDelegate) =>
      scheme != oldDelegate.scheme ||
      heights != oldDelegate.heights ||
      progress != oldDelegate.progress ||
      active != oldDelegate.active;
}
