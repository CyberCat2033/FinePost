import 'package:animations/animations.dart';
import 'package:flutter/material.dart';

/// Standard Material 3 motion timings and curves for FinePost.
abstract final class AppMotion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 240);
  static const Duration slow = Duration(milliseconds: 300);

  static const Curve standard = Curves.easeOutCubic;
  static const Curve emphasized = Cubic(0.2, 0, 0, 1);

  /// Returns [Duration.zero] when reduced motion is active.
  static Duration duration(BuildContext context, Duration base) {
    return MediaQuery.disableAnimationsOf(context) ? Duration.zero : base;
  }
}

/// Fade-through transition switcher respecting [MediaQuery.disableAnimationsOf].
class FpFadeThroughSwitcher extends StatelessWidget {
  const FpFadeThroughSwitcher({
    super.key,
    required this.child,
    this.duration = AppMotion.medium,
    this.fillColor = Colors.transparent,
    this.layoutBuilder = PageTransitionSwitcher.defaultLayoutBuilder,
  });

  final Widget child;
  final Duration duration;
  final Color fillColor;
  final PageTransitionSwitcherLayoutBuilder layoutBuilder;

  @override
  Widget build(BuildContext context) {
    return PageTransitionSwitcher(
      duration: AppMotion.duration(context, duration),
      layoutBuilder: layoutBuilder,
      transitionBuilder: (child, primaryAnimation, secondaryAnimation) {
        return FadeThroughTransition(
          animation: primaryAnimation,
          secondaryAnimation: secondaryAnimation,
          fillColor: fillColor,
          child: child,
        );
      },
      child: child,
    );
  }
}

/// Shared-axis transition switcher respecting [MediaQuery.disableAnimationsOf].
class FpSharedAxisSwitcher extends StatelessWidget {
  const FpSharedAxisSwitcher({
    super.key,
    required this.child,
    this.transitionType = SharedAxisTransitionType.horizontal,
    this.duration = AppMotion.medium,
    this.reverse = false,
    this.fillColor = Colors.transparent,
    this.layoutBuilder = PageTransitionSwitcher.defaultLayoutBuilder,
  });

  final Widget child;
  final SharedAxisTransitionType transitionType;
  final Duration duration;
  final bool reverse;
  final Color fillColor;
  final PageTransitionSwitcherLayoutBuilder layoutBuilder;

  @override
  Widget build(BuildContext context) {
    return PageTransitionSwitcher(
      duration: AppMotion.duration(context, duration),
      reverse: reverse,
      layoutBuilder: layoutBuilder,
      transitionBuilder: (child, primaryAnimation, secondaryAnimation) {
        return SharedAxisTransition(
          animation: primaryAnimation,
          secondaryAnimation: secondaryAnimation,
          transitionType: transitionType,
          fillColor: fillColor,
          child: child,
        );
      },
      child: child,
    );
  }
}

/// Linear progress bar that renders statically when reduced motion is enabled.
class FpLinearProgress extends StatelessWidget {
  const FpLinearProgress({
    super.key,
    this.value,
    this.minHeight,
    this.semanticsLabel,
  });

  final double? value;
  final double? minHeight;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (value == null && reducedMotion) {
      return Semantics(
        label: semanticsLabel,
        child: ExcludeSemantics(
          child: LinearProgressIndicator(value: 0.35, minHeight: minHeight),
        ),
      );
    }
    return LinearProgressIndicator(
      value: value,
      minHeight: minHeight,
      semanticsLabel: semanticsLabel,
    );
  }
}

/// Circular progress indicator that stays static when reduced motion is enabled.
class FpCircularProgress extends StatelessWidget {
  const FpCircularProgress({
    super.key,
    this.value,
    this.strokeWidth = 2,
    this.color,
    this.semanticsLabel,
  });

  final double? value;
  final double strokeWidth;
  final Color? color;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (value == null && reducedMotion) {
      return Semantics(
        label: semanticsLabel,
        child: ExcludeSemantics(
          child: CircularProgressIndicator(
            value: 0.75,
            strokeWidth: strokeWidth,
            color: color,
          ),
        ),
      );
    }
    return CircularProgressIndicator(
      value: value,
      strokeWidth: strokeWidth,
      color: color,
      semanticsLabel: semanticsLabel,
    );
  }
}
