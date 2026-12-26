import 'dart:io';

import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_desktop/src/app.dart';
import 'package:finepost_desktop/src/state/studio_view_model.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'studio_shell_test.dart' show keyed, press, tap;

Future<StudioViewModel> _mountScaled(
  WidgetTester tester, {
  required Size size,
  Locale locale = const Locale('en'),
  double textScale = 2.0,
  bool disableAnimations = true,
  StudioViewModel? viewModel,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);

  final vm = viewModel ?? StudioViewModel();
  if (viewModel == null) {
    addTearDown(vm.dispose);
  }

  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(
        size: size,
        textScaler: TextScaler.linear(textScale),
        disableAnimations: disableAnimations,
      ),
      child: FinePostApp(viewModel: vm, locale: locale),
    ),
  );
  await tester.pumpAndSettle();
  return vm;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final engine = File(Platform.resolvedExecutable).uri;
    final fonts = engine.resolve('../../material_fonts/');
    final loader = FontLoader('Roboto');
    for (final weight in ['Regular', 'Medium', 'Bold']) {
      final file = File.fromUri(fonts.resolve('Roboto-$weight.ttf'));
      loader.addFont(
        file.readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
      );
    }
    await loader.load();
  });

  group('Stage 6 — 2.0x text scale & 900/1280/1600/2560 responsive layout', () {
    for (final size in const <Size>[
      Size(900, 700),
      Size(1280, 800),
      Size(1600, 900),
      Size(2560, 1440),
    ]) {
      for (final locale in const <Locale>[Locale('en'), Locale('ru')]) {
        testWidgets(
          'Studio, History, Settings, and Shortcuts fit at $size ${locale.languageCode} 2.0x',
          (tester) async {
            final vm = await _mountScaled(
              tester,
              size: size,
              locale: locale,
              textScale: 2.0,
              disableAnimations: true,
            );

            // All 3 Studio zones stay cleanly separated within viewport bounds.
            final reel = tester.getRect(keyed('group_tile_g1'));
            final editor = tester.getRect(keyed('sensitivity_slider'));
            final stage = tester.getRect(keyed('preview_device_frame'));
            expect(reel.right, lessThan(editor.left));
            expect(editor.right, lessThan(stage.left));
            expect(stage.right, lessThanOrEqualTo(size.width));
            expect(find.byType(FpKbdBadge), findsNothing);

            // Cycle through all 3 live previews at 2.0x without overflow.
            for (final channel in PlatformKind.values) {
              vm.setPreviewChannel(channel);
              await tester.pumpAndSettle();
            }

            // Open ShortcutsDialog at 2.0x and close with Escape.
            await tap(tester, keyed('btn_shortcuts'));
            expect(keyed('shortcuts_dialog'), findsOneWidget);
            await press(tester, LogicalKeyboardKey.escape);
            expect(keyed('shortcuts_dialog'), findsNothing);

            // History and Settings with expanded platforms at 2.0x.
            await tap(tester, keyed('nav_history'));
            expect(keyed('history_list'), findsOneWidget);

            await tap(tester, keyed('nav_settings'));
            expect(keyed('settings_canvas_switcher'), findsOneWidget);
            await tap(tester, keyed('platform_tile_pinterest'));
            expect(keyed('secret_pin_token'), findsOneWidget);

            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });

  group('Stage 6 — Keyboard traversal, channel shortcuts & focus hygiene', () {
    testWidgets(
      'Tab traverses focus cleanly; 1/2/3, [/], and Ctrl+Tab switch preview channels',
      (tester) async {
        final vm = await _mountScaled(
          tester,
          size: const Size(1280, 800),
          textScale: 1.0,
        );
        expect(vm.activePreviewChannel, PlatformKind.instagram);

        // Standard Tab must move focus rather than hijacking preview channels.
        final initialFocus = FocusManager.instance.primaryFocus;
        await press(tester, LogicalKeyboardKey.tab);
        expect(vm.activePreviewChannel, PlatformKind.instagram);
        expect(FocusManager.instance.primaryFocus, isNot(initialFocus));

        // Tab once more past the search TextField onto a non-text button so
        // single-character channel shortcuts are active outside text inputs.
        await press(tester, LogicalKeyboardKey.tab);
        expect(vm.activePreviewChannel, PlatformKind.instagram);

        // Direct 1 / 2 / 3 selection.
        await press(tester, LogicalKeyboardKey.digit1);
        expect(vm.activePreviewChannel, PlatformKind.telegram);
        await press(tester, LogicalKeyboardKey.digit3);
        expect(vm.activePreviewChannel, PlatformKind.pinterest);
        await press(tester, LogicalKeyboardKey.digit2);
        expect(vm.activePreviewChannel, PlatformKind.instagram);

        // [ and ] cycle backward / forward.
        await press(tester, LogicalKeyboardKey.bracketRight);
        expect(vm.activePreviewChannel, PlatformKind.pinterest);
        await press(tester, LogicalKeyboardKey.bracketLeft);
        expect(vm.activePreviewChannel, PlatformKind.instagram);

        // Ctrl+Tab and Ctrl+Shift+Tab cycle forward / backward.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await press(tester, LogicalKeyboardKey.tab);
        expect(vm.activePreviewChannel, PlatformKind.pinterest);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await press(tester, LogicalKeyboardKey.tab);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        expect(vm.activePreviewChannel, PlatformKind.instagram);

        // Text-only post keeps Telegram even when pressing 2 or 3.
        await tap(tester, keyed('btn_text_post'));
        expect(vm.activePreviewChannel, PlatformKind.telegram);
        await press(tester, LogicalKeyboardKey.digit2);
        await press(tester, LogicalKeyboardKey.digit3);
        expect(vm.activePreviewChannel, PlatformKind.telegram);
      },
    );

    testWidgets(
      'ShortcutsDialog restores focus to trigger and Import menu guards arrow keys',
      (tester) async {
        final vm = await _mountScaled(
          tester,
          size: const Size(1280, 800),
          textScale: 1.0,
        );

        // Focus shortcuts button, activate via Space, close via Esc -> focus returns.
        final shortcutsBtnFinder = keyed('btn_shortcuts');
        final focusNode = Focus.of(
          tester.element(
            find.descendant(
              of: shortcutsBtnFinder,
              matching: find.byType(Icon),
            ),
          ),
        );
        focusNode.requestFocus();
        await tester.pumpAndSettle();
        expect(focusNode.hasFocus, isTrue);
        await press(tester, LogicalKeyboardKey.space);
        expect(keyed('shortcuts_dialog'), findsOneWidget);
        await press(tester, LogicalKeyboardKey.escape);
        expect(keyed('shortcuts_dialog'), findsNothing);
        expect(focusNode.hasFocus, isTrue);

        // Open Import menu: ArrowDown must NOT switch active group; Esc closes menu.
        final initialGroup = vm.activeGroup.id;
        await tap(tester, keyed('btn_import_photos'));
        expect(keyed('menu_import_files'), findsOneWidget);
        await press(tester, LogicalKeyboardKey.arrowDown);
        expect(vm.activeGroup.id, initialGroup);
        await press(tester, LogicalKeyboardKey.escape);
        expect(keyed('menu_import_files'), findsNothing);

        // Open Merge menu: P must NOT trigger publishing; Esc closes menu cleanly.
        await tap(tester, keyed('btn_merge_group'));
        expect(keyed('merge_target_g2'), findsOneWidget);
        await press(tester, LogicalKeyboardKey.keyP);
        expect(vm.publishRunFor(vm.activeGroup.id), isNull);
        await press(tester, LogicalKeyboardKey.escape);
        expect(keyed('merge_target_g2'), findsNothing);

        // ShortcutsDialog scrolls via ArrowDown at 2.0x text scale.
        await _mountScaled(
          tester,
          size: const Size(900, 700),
          textScale: 2.0,
          disableAnimations: true,
        );
        await tap(tester, keyed('btn_shortcuts'));
        final scroll = tester.widget<SingleChildScrollView>(
          keyed('shortcuts_scroll_view'),
        );
        expect(scroll.controller!.offset, 0);
        await press(tester, LogicalKeyboardKey.arrowDown);
        expect(scroll.controller!.offset, greaterThan(0));
        await press(tester, LogicalKeyboardKey.escape);
      },
    );

    testWidgets(
      'Custom controls preserve SemanticsAction.tap for screen readers',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          await _mountScaled(
            tester,
            size: const Size(1280, 800),
            textScale: 1.0,
          );
          for (final key in const <String>[
            'group_tile_g1',
            'crop_chip_crop4x5',
            'checkbox_tg_originals',
            'nav_keys',
          ]) {
            final node = tester.getSemantics(keyed(key));
            expect(
              node.getSemanticsData().hasAction(SemanticsAction.tap),
              isTrue,
              reason: '$key must retain SemanticsAction.tap',
            );
          }
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'Inline checkboxes expose a single focus stop and reduced-motion progress stays static',
      (tester) async {
        final vm = await _mountScaled(
          tester,
          size: const Size(1280, 800),
          textScale: 1.0,
          disableAnimations: true,
        );

        // Inner Checkbox widgets are wrapped in ExcludeFocus so Tab hits one stop.
        final tgCheckbox = keyed('checkbox_tg_originals');
        final excludeFocus = find.descendant(
          of: tgCheckbox,
          matching: find.byType(ExcludeFocus),
        );
        expect(excludeFocus, findsOneWidget);

        // Start demo AI generation while disableAnimations=true: progress stays static.
        await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
        await tester.pump();
        expect(vm.aiLoading, isTrue);
        final linear = tester.widget<LinearProgressIndicator>(
          find.descendant(
            of: keyed('ai_progress_banner'),
            matching: find.byType(LinearProgressIndicator),
          ),
        );
        expect(linear.value, isNotNull);
        final circular = tester.widget<CircularProgressIndicator>(
          find.descendant(
            of: keyed('btn_generate_ai'),
            matching: find.byType(CircularProgressIndicator),
          ),
        );
        expect(circular.value, isNotNull);
        await tester.pump(StudioViewModel.defaultAiDelay);
        await tester.pumpAndSettle();
      },
    );
  });

  group('Stage 6 — WCAG accessibility guidelines & Afterglow branding', () {
    for (final brightness in const <AppBrightnessPreference>[
      AppBrightnessPreference.dark,
      AppBrightnessPreference.light,
    ]) {
      testWidgets(
        'passes textContrastGuideline and labeledTapTargetGuideline in ${brightness.name} mode',
        (tester) async {
          final handle = tester.ensureSemantics();
          try {
            final vm = StudioViewModel();
            addTearDown(vm.dispose);
            vm.setBrightness(brightness);

            await _mountScaled(
              tester,
              size: const Size(1280, 840),
              textScale: 1.0,
              viewModel: vm,
            );

            await expectLater(tester, meetsGuideline(textContrastGuideline));
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
            );

            await tap(tester, keyed('nav_history'));
            await expectLater(tester, meetsGuideline(textContrastGuideline));
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
            );

            await tap(tester, keyed('nav_settings'));
            await expectLater(tester, meetsGuideline(textContrastGuideline));
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
            );
          } finally {
            handle.dispose();
          }
        },
      );
    }

    testWidgets(
      'Afterglow brand icon asset is rendered in top bar and all 3 live previews',
      (tester) async {
        final vm = await _mountScaled(
          tester,
          size: const Size(1280, 800),
          textScale: 1.0,
        );

        int countBrandIcons() => tester
            .widgetList<Image>(find.byType(Image))
            .where(
              (img) =>
                  img.image is AssetImage &&
                  (img.image as AssetImage).assetName ==
                      'assets/branding/app_icon.png',
            )
            .length;

        for (final channel in PlatformKind.values) {
          vm.setPreviewChannel(channel);
          await tester.pumpAndSettle();
          // 1 in DesktopShell header + 1 in _ProofAuthorRow of active preview.
          expect(
            countBrandIcons(),
            greaterThanOrEqualTo(2),
            reason: 'Expected Afterglow icon in header + ${channel.name} proof',
          );
        }
      },
    );
  });
}
