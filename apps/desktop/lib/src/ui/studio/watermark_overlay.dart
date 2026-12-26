import 'dart:io';

import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';

import '../l10n_helpers.dart';

/// Uses the export canvas bounds: a fraction of width, at most half of height,
/// with a separate inset on each axis. The proof never intercepts gestures.
class WatermarkOverlay extends StatelessWidget {
  const WatermarkOverlay({super.key, required this.config});
  final WatermarkConfig config;

  @override
  Widget build(BuildContext context) {
    final mark = config;
    if (!mark.isEnabled || mark.validate() != null) {
      return const SizedBox.shrink();
    }
    final index = mark.anchor.index;
    final alignment = Alignment((index % 3) - 1.0, (index ~/ 3) - 1.0);
    final scheme = context.colorScheme;
    return IgnorePointer(
      child: ClipRect(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            return Padding(
              padding: EdgeInsets.symmetric(
                horizontal: size.width * mark.marginRatio,
                vertical: size.height * mark.marginRatio,
              ),
              child: Align(
                alignment: alignment,
                child: Opacity(
                  opacity: mark.opacity,
                  child: SizedBox(
                    width: size.width * mark.scale,
                    height: size.height / 2,
                    child: mark.mode == WatermarkMode.text
                        ? FittedBox(
                            alignment: alignment,
                            child: Text(
                              mark.text.trim(),
                              textScaler: TextScaler.noScaling,
                              style: context.textTheme.titleLarge?.copyWith(
                                color: scheme.brightness == Brightness.dark
                                    ? scheme.onSurface
                                    : scheme.surface,
                                shadows: [
                                  Shadow(
                                    color: scheme.shadow,
                                    offset: const Offset(1, 1),
                                    blurRadius: 3,
                                  ),
                                ],
                              ),
                            ),
                          )
                        : Image.file(
                            File(mark.logoPath!),
                            alignment: alignment,
                            fit: BoxFit.contain,
                            cacheWidth:
                                (size.width *
                                        mark.scale *
                                        MediaQuery.devicePixelRatioOf(context))
                                    .ceil()
                                    .clamp(1, 1200),
                            errorBuilder: (context, _, _) => Align(
                              alignment: alignment,
                              child: Icon(
                                Icons.broken_image_outlined,
                                semanticLabel:
                                    context.l10n.watermarkMissingLogo,
                              ),
                            ),
                          ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
