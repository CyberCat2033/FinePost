import 'package:flutter/material.dart';

import '../theme/app_semantic_colors.dart';

/// Dotted studio backdrop used behind the live platform preview stage.
class FpStudioBackdrop extends StatelessWidget {
  const FpStudioBackdrop({
    super.key,
    required this.child,
    this.dotSpacing = 15,
    this.dotRadius = 0.85,
  });

  final Widget child;
  final double dotSpacing;
  final double dotRadius;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final semantic = context.semanticColors;

    return DecoratedBox(
      decoration: BoxDecoration(color: scheme.surfaceContainer),
      child: CustomPaint(
        painter: _StudioDotGridPainter(
          color: semantic.studioDot,
          spacing: dotSpacing,
          radius: dotRadius,
        ),
        child: child,
      ),
    );
  }
}

class _StudioDotGridPainter extends CustomPainter {
  const _StudioDotGridPainter({
    required this.color,
    required this.spacing,
    required this.radius,
  });

  final Color color;
  final double spacing;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (spacing <= 0 || radius <= 0) return;

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final offset = spacing / 2;
    for (var y = offset; y < size.height; y += spacing) {
      for (var x = offset; x < size.width; x += spacing) {
        canvas.drawCircle(Offset(x, y), radius, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_StudioDotGridPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.spacing != spacing ||
        oldDelegate.radius != radius;
  }
}
