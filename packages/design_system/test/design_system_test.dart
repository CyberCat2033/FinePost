import 'dart:math' as math;

import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

int _channelByte(double component) => (component * 255).round();

double _contrastRatio(Color fg, Color bg) {
  final effectiveFg = fg.a < 1.0 ? Color.alphaBlend(fg, bg) : fg;
  final l1 = effectiveFg.computeLuminance();
  final l2 = bg.computeLuminance();
  final hi = math.max(l1, l2);
  final lo = math.min(l1, l2);
  return (hi + 0.05) / (lo + 0.05);
}

void _expectAchromatic(Color color, String label, {int maxChannelDelta = 6}) {
  final r = _channelByte(color.r);
  final g = _channelByte(color.g);
  final b = _channelByte(color.b);
  final spread = math.max(r, math.max(g, b)) - math.min(r, math.min(g, b));
  expect(
    spread,
    lessThanOrEqualTo(maxChannelDelta),
    reason: '$label ($color) should be achromatic (spread=$spread)',
  );
  expect(
    (r - g).abs(),
    lessThanOrEqualTo(maxChannelDelta),
    reason: '$label ($color) r-g delta should be <= $maxChannelDelta',
  );
}

Widget _wrapWithTheme(
  Widget child, {
  Brightness brightness = Brightness.dark,
  ThemeCanvasMode canvasMode = ThemeCanvasMode.neutral,
  Color? seedColor,
  bool disableAnimations = false,
}) {
  return MediaQuery(
    data: MediaQueryData(disableAnimations: disableAnimations),
    child: MaterialApp(
      theme: AppTheme.create(
        brightness: brightness,
        canvasMode: canvasMode,
        dynamicSeedColor: seedColor,
      ),
      home: Scaffold(body: Center(child: child)),
    ),
  );
}

void main() {
  group('AppTheme & AppSemanticColors', () {
    test('Neutral Canvas Dark & Light have true achromatic surfaces', () {
      for (final brightness in Brightness.values) {
        final theme = AppTheme.create(
          brightness: brightness,
          canvasMode: ThemeCanvasMode.neutral,
        );
        expect(theme.useMaterial3, isTrue);

        final scheme = theme.colorScheme;
        _expectAchromatic(scheme.surface, '$brightness surface');
        _expectAchromatic(
          scheme.surfaceContainerLowest,
          '$brightness surfaceContainerLowest',
        );
        _expectAchromatic(
          scheme.surfaceContainerLow,
          '$brightness surfaceContainerLow',
        );
        _expectAchromatic(
          scheme.surfaceContainer,
          '$brightness surfaceContainer',
        );
        _expectAchromatic(
          scheme.surfaceContainerHigh,
          '$brightness surfaceContainerHigh',
        );
        _expectAchromatic(
          scheme.surfaceContainerHighest,
          '$brightness surfaceContainerHighest',
        );

        final semantic = theme.extension<AppSemanticColors>();
        expect(semantic, isNotNull);
        expect(semantic!.photoPaper, const Color(0xFFFFFFFF));
        expect(semantic.surfaceLowest, scheme.surfaceContainerLowest);
        expect(semantic.surfaceHighest, scheme.surfaceContainerHighest);
      }
    });

    test('Dynamic Material You produces distinct palettes for named seeds', () {
      for (final brightness in Brightness.values) {
        final autumn = AppTheme.create(
          brightness: brightness,
          canvasMode: ThemeCanvasMode.dynamicMaterialYou,
          dynamicSeedColor: FpPaletteSeeds.autumn,
        );
        final neon = AppTheme.create(
          brightness: brightness,
          canvasMode: ThemeCanvasMode.dynamicMaterialYou,
          dynamicSeedColor: FpPaletteSeeds.neon,
        );
        final alpine = AppTheme.create(
          brightness: brightness,
          canvasMode: ThemeCanvasMode.dynamicMaterialYou,
          dynamicSeedColor: FpPaletteSeeds.alpine,
        );

        expect(autumn.colorScheme.primary, isNot(neon.colorScheme.primary));
        expect(neon.colorScheme.primary, isNot(alpine.colorScheme.primary));
        expect(autumn.colorScheme.primary, isNot(alpine.colorScheme.primary));

        expect(
          autumn.colorScheme.surfaceContainerLow,
          isNot(neon.colorScheme.surfaceContainerLow),
        );
        expect(
          neon.colorScheme.surfaceContainerLow,
          isNot(alpine.colorScheme.surfaceContainerLow),
        );
      }
    });

    test('AppSemanticColors supports copyWith and lerp', () {
      final dark = AppTheme.create(
        brightness: Brightness.dark,
        canvasMode: ThemeCanvasMode.neutral,
      ).extension<AppSemanticColors>()!;
      final light = AppTheme.create(
        brightness: Brightness.light,
        canvasMode: ThemeCanvasMode.neutral,
      ).extension<AppSemanticColors>()!;

      final midpoint = dark.lerp(light, 0.5);
      expect(
        midpoint.photoMatte,
        Color.lerp(dark.photoMatte, light.photoMatte, 0.5),
      );
      expect(midpoint.ok, Color.lerp(dark.ok, light.ok, 0.5));

      final modified = dark.copyWith(ok: const Color(0xFF00FF00));
      expect(modified.ok, const Color(0xFF00FF00));
      expect(modified.warning, dark.warning);
    });

    test('Neutral Dark & Light meet WCAG AA text & 3:1 outline contrast', () {
      for (final brightness in Brightness.values) {
        final theme = AppTheme.create(
          brightness: brightness,
          canvasMode: ThemeCanvasMode.neutral,
        );
        final scheme = theme.colorScheme;
        final semantic = theme.extension<AppSemanticColors>()!;
        final okBg = Color.alphaBlend(
          semantic.okContainer,
          scheme.surfaceContainer,
        );
        final warnBg = Color.alphaBlend(
          semantic.warningContainer,
          scheme.surfaceContainer,
        );
        expect(
          _contrastRatio(semantic.ok, okBg),
          greaterThanOrEqualTo(4.5),
          reason: '$brightness ok on okContainer',
        );
        expect(
          _contrastRatio(semantic.warning, warnBg),
          greaterThanOrEqualTo(4.5),
          reason: '$brightness warning on warningContainer',
        );
        expect(
          _contrastRatio(semantic.onWarning, semantic.warning),
          greaterThanOrEqualTo(4.5),
          reason: '$brightness onWarning on warning',
        );
        expect(
          _contrastRatio(scheme.outline, scheme.surfaceContainer),
          greaterThanOrEqualTo(3.0),
          reason: '$brightness outline on surfaceContainer',
        );
      }
    });
  });

  group('AppMotion', () {
    testWidgets('returns Duration.zero when disableAnimations is true', (
      tester,
    ) async {
      late Duration resolvedDisabled;
      late Duration resolvedEnabled;

      await tester.pumpWidget(
        _wrapWithTheme(
          disableAnimations: true,
          Builder(
            builder: (context) {
              resolvedDisabled = AppMotion.duration(context, AppMotion.medium);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(resolvedDisabled, Duration.zero);

      await tester.pumpWidget(
        _wrapWithTheme(
          disableAnimations: false,
          Builder(
            builder: (context) {
              resolvedEnabled = AppMotion.duration(context, AppMotion.medium);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(resolvedEnabled, AppMotion.medium);
    });

    testWidgets(
      'FpLinearProgress and FpCircularProgress stay static without fake percentages when animations are disabled',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          await tester.pumpWidget(
            _wrapWithTheme(
              disableAnimations: true,
              const Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  FpLinearProgress(semanticsLabel: 'Loading'),
                  FpCircularProgress(semanticsLabel: 'Busy'),
                ],
              ),
            ),
          );
          final linear = tester.widget<LinearProgressIndicator>(
            find.byType(LinearProgressIndicator),
          );
          final circular = tester.widget<CircularProgressIndicator>(
            find.byType(CircularProgressIndicator),
          );
          expect(linear.value, isNotNull);
          expect(circular.value, isNotNull);
          expect(
            tester.getSemantics(find.byType(FpLinearProgress)).value,
            isEmpty,
          );
          expect(
            tester.getSemantics(find.byType(FpCircularProgress)).value,
            isEmpty,
          );
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'FpFadeThroughSwitcher and FpSharedAxisSwitcher swap children',
      (tester) async {
        await tester.pumpWidget(
          _wrapWithTheme(
            disableAnimations: true,
            const Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                FpFadeThroughSwitcher(
                  child: Text('Fade A', key: ValueKey('a')),
                ),
                FpSharedAxisSwitcher(
                  child: Text('Axis A', key: ValueKey('xa')),
                ),
              ],
            ),
          ),
        );
        expect(find.text('Fade A'), findsOneWidget);
        expect(find.text('Axis A'), findsOneWidget);

        await tester.pumpWidget(
          _wrapWithTheme(
            disableAnimations: true,
            const Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                FpFadeThroughSwitcher(
                  child: Text('Fade B', key: ValueKey('b')),
                ),
                FpSharedAxisSwitcher(
                  transitionType: SharedAxisTransitionType.vertical,
                  child: Text('Axis B', key: ValueKey('xb')),
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Fade B'), findsOneWidget);
        expect(find.text('Axis B'), findsOneWidget);
      },
    );
  });

  group('Widgets', () {
    testWidgets(
      'FpSelectableTile handles tap, disabled, and drag target state',
      (tester) async {
        var taps = 0;
        await tester.pumpWidget(
          _wrapWithTheme(
            Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                FpSelectableTile(
                  selected: true,
                  onTap: () => taps++,
                  child: const Text('Active Tile'),
                ),
                FpSelectableTile(
                  enabled: false,
                  onTap: () => taps += 100,
                  child: const Text('Disabled Tile'),
                ),
                FpSelectableTile(
                  isDragTargetActive: true,
                  onTap: () {},
                  child: const Text('Drag Target Tile'),
                ),
              ],
            ),
          ),
        );

        await tester.tap(find.text('Active Tile'));
        await tester.tap(find.text('Disabled Tile'));
        await tester.pump();

        expect(taps, 1);
        expect(find.text('Drag Target Tile'), findsOneWidget);
      },
    );

    testWidgets('FpSegmentedPill switches enabled items and ignores disabled', (
      tester,
    ) async {
      var selected = 'tg';
      await tester.pumpWidget(
        _wrapWithTheme(
          StatefulBuilder(
            builder: (context, setState) {
              return FpSegmentedPill<String>(
                selected: selected,
                onSelected: (value) => setState(() => selected = value),
                items: const <FpSegmentItem<String>>[
                  FpSegmentItem<String>(
                    value: 'tg',
                    label: 'Telegram',
                    icon: Icons.send,
                  ),
                  FpSegmentItem<String>(
                    value: 'ig',
                    label: 'Instagram',
                    enabled: false,
                  ),
                  FpSegmentItem<String>(value: 'pin', label: 'Pinterest'),
                ],
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('Instagram'));
      await tester.pump();
      expect(selected, 'tg');

      await tester.tap(find.text('Pinterest'));
      await tester.pump();
      expect(selected, 'pin');
    });

    testWidgets('FpFilterChip toggles only when enabled', (tester) async {
      var checked = false;
      await tester.pumpWidget(
        _wrapWithTheme(
          StatefulBuilder(
            builder: (context, setState) {
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  FpFilterChip(
                    label: '4:5',
                    selected: checked,
                    onSelected: (value) => setState(() => checked = value),
                  ),
                  FpFilterChip(
                    label: 'Disabled',
                    selected: false,
                    enabled: false,
                    onSelected: (_) => setState(() => checked = true),
                  ),
                ],
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('Disabled'));
      await tester.pump();
      expect(checked, isFalse);

      await tester.tap(find.text('4:5'));
      await tester.pump();
      expect(checked, isTrue);
    });

    testWidgets(
      'FpStatusBadge, FpStudioBackdrop, FpSurfaceCard, FpKbdBadge, FpEmptyState render',
      (tester) async {
        await tester.pumpWidget(
          _wrapWithTheme(
            const SizedBox(
              width: 500,
              height: 400,
              child: FpStudioBackdrop(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Wrap(
                      spacing: 8,
                      children: <Widget>[
                        FpStatusBadge(label: 'Draft'),
                        FpStatusBadge(label: 'Ready', tone: FpStatusTone.ok),
                        FpStatusBadge(
                          label: 'Large File',
                          tone: FpStatusTone.warning,
                        ),
                        FpStatusBadge(
                          label: 'Failed',
                          tone: FpStatusTone.error,
                        ),
                      ],
                    ),
                    SizedBox(height: 12),
                    FpSurfaceCard(
                      tone: FpSurfaceCardTone.wash,
                      padding: EdgeInsets.all(12),
                      child: FpKbdBadge('Shift+Enter'),
                    ),
                    SizedBox(height: 12),
                    FpEmptyState(
                      icon: Icons.photo_library_outlined,
                      title: 'No photos yet',
                      subtitle: 'Drop files here to start curating.',
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        expect(find.text('Draft'), findsOneWidget);
        expect(find.text('Ready'), findsOneWidget);
        expect(find.text('Large File'), findsOneWidget);
        expect(find.text('Failed'), findsOneWidget);
        expect(find.text('Shift+Enter'), findsOneWidget);
        expect(find.text('No photos yet'), findsOneWidget);
      },
    );
  });
}
