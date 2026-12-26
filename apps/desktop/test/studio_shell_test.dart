import "dart:io";

import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_desktop/src/app.dart';
import 'package:finepost_desktop/src/state/studio_view_model.dart';
import 'package:finepost_desktop/src/ui/pages/history_lightbox_dialog.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

final class _ShellFakeMediaCore implements MediaCoreClient {
  _ShellFakeMediaCore({this.probeByPath = const <String, MediaProbeResult>{}});

  final Map<String, MediaProbeResult> probeByPath;
  SiglipModelStatus siglipStatus = const SiglipModelStatus(
    state: SiglipModelState.notDownloaded,
    modelId: 'siglip-base-patch16-224-int8',
  );

  @override
  bool get isNativeAvailable => true;

  @override
  String get engineVersion => 'fake-0.1';

  @override
  Future<List<MediaProbeResult>> importBatch(
    MediaImportRequest request, {
    CancelToken? cancelToken,
    void Function(int done, int total)? onProgress,
  }) async {
    final out = <MediaProbeResult>[];
    for (var i = 0; i < request.sourcePaths.length; i++) {
      final path = request.sourcePaths[i];
      out.add(
        probeByPath[path] ??
            MediaProbeResult(
              sourcePath: path,
              fileName: p.basename(path),
              width: 1200,
              height: 900,
            ),
      );
      onProgress?.call(i + 1, request.sourcePaths.length);
    }
    return out;
  }

  @override
  Future<List<double>?> computeEmbedding(
    String sourcePath, {
    String? siglipModelPath,
  }) async => const <double>[1.0, 0.0, 0.0, 0.0];

  @override
  Future<MediaExportResult> exportForPlatform(MediaExportRequest request) {
    throw UnimplementedError();
  }

  @override
  Future<List<int>> prepareVlmImage(
    String sourcePath, {
    int maxEdge = 768,
    int jpegQuality = 82,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<SiglipModelStatus> getSiglipStatus() async => siglipStatus;

  @override
  Future<SiglipModelStatus> downloadSiglipModel({
    CancelToken? cancelToken,
    void Function(int downloaded, int? total)? onProgress,
  }) async {
    onProgress?.call(48 * 1024 * 1024, 95 * 1024 * 1024);
    siglipStatus = const SiglipModelStatus(
      state: SiglipModelState.ready,
      modelId: 'siglip-base-patch16-224-int8',
      modelPath: '/tmp/siglip.onnx',
      bytesDownloaded: 95 * 1024 * 1024,
      totalBytes: 95 * 1024 * 1024,
    );
    return siglipStatus;
  }

  @override
  void dispose() {}
}

Finder keyed(String name) => find.byKey(Key(name));

Future<StudioViewModel> mount(
  WidgetTester tester, {
  Size size = const Size(1280, 800),
  Locale? locale,
  bool scaled = false,
  StudioViewModel? viewModel,
  Future<List<String>> Function()? onPickFiles,
  Future<String?> Function()? onPickFolder,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final vm = viewModel ?? StudioViewModel();
  if (viewModel == null) {
    addTearDown(vm.dispose);
  }
  final app = FinePostApp(
    viewModel: vm,
    locale: locale,
    onPickFiles: onPickFiles,
    onPickFolder: onPickFolder,
  );
  await tester.pumpWidget(
    scaled
        ? MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(1.5),
              disableAnimations: true,
            ),
            child: app,
          )
        : app,
  );
  await tester.pumpAndSettle();
  return vm;
}

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<bool> send(WidgetTester tester, LogicalKeyboardKey key) async {
  if (key != LogicalKeyboardKey.question) return tester.sendKeyEvent(key);
  await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  final handled = await tester.sendKeyEvent(
    LogicalKeyboardKey.slash,
    character: "?",
  );
  await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  return handled;
}

Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
  await send(tester, key);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    // Ahem gives every letter a full em, distorting localized layout tests.
    final engine = File(Platform.resolvedExecutable).uri;
    final fonts = engine.resolve("../../material_fonts/");
    final loader = FontLoader("Roboto");
    for (final weight in ["Regular", "Medium", "Bold"]) {
      final file = File.fromUri(fonts.resolve("Roboto-$weight.ttf"));
      loader.addFont(
        file.readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
      );
    }
    await loader.load();
  });
  final linux = TargetPlatformVariant.only(TargetPlatform.linux);
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);
  const origin = Offset(16, 20);

  Future<void> click(WidgetTester tester, int buttons, {Offset at = origin}) =>
      tester.tapAt(at, kind: PointerDeviceKind.mouse, buttons: buttons);

  Future<void> alt(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(key);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
  }

  Future<void> mouseBack(WidgetTester tester) async {
    await click(tester, kBackMouseButton);
    await tester.pumpAndSettle();
  }

  final dismissOverlay = [
    mouseBack,
    (WidgetTester tester) => press(tester, LogicalKeyboardKey.browserBack),
    (WidgetTester tester) => alt(tester, LogicalKeyboardKey.arrowLeft),
  ];

  Future<StudioViewModel> mountWithHistory(
    WidgetTester tester,
    AppSection section,
  ) async {
    final vm = await mount(tester);
    if (section == AppSection.studio) await tap(tester, keyed('nav_settings'));
    await tap(tester, keyed('nav_${section.name}'));
    await tap(
      tester,
      keyed(section == AppSection.history ? 'nav_settings' : 'nav_history'),
    );
    await mouseBack(tester);
    expect(vm.section, section);
    expect(vm.canGoBack && vm.canGoForward, isTrue);
    return vm;
  }

  testWidgets(
    'mouse navigation dismisses help inside and outside the dialog',
    (tester) async {
      final vm = await mountWithHistory(tester, AppSection.settings);
      final dialog = keyed('shortcuts_dialog');
      await tap(tester, keyed('nav_keys'));
      final inside = tester.getCenter(dialog);
      await click(tester, kForwardMouseButton, at: inside);
      await tester.pumpAndSettle();
      expect(dialog, findsOneWidget);
      expect(vm.section, AppSection.settings);
      await click(tester, kBackMouseButton, at: inside);
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(vm.section, AppSection.settings);

      await tap(tester, keyed('nav_keys'));
      await mouseBack(tester);
      expect(dialog, findsNothing);
      expect(vm.section, AppSection.settings);
      await click(tester, kForwardMouseButton);
      await tester.pumpAndSettle();
      expect(vm.section, AppSection.history);
    },
    variant: linux,
  );

  testWidgets('mouse and keyboard Back dismiss the model dropdown first', (
    tester,
  ) async {
    final vm = await mountWithHistory(tester, AppSection.settings);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    for (final dismiss in dismissOverlay) {
      await tap(tester, keyed('settings_ai_model'));
      expect(navigator.canPop(), isTrue);
      await dismiss(tester);
      expect(navigator.canPop(), isFalse);
      expect(vm.section, AppSection.settings);
    }
  }, variant: windows);

  testWidgets('Import and Merge consume Back and block Forward', (
    tester,
  ) async {
    final vm = await mountWithHistory(tester, AppSection.studio);
    for (final (button, item) in [
      ('btn_import_photos', 'menu_import_files'),
      ('btn_merge_group', 'merge_target_g2'),
    ]) {
      await tap(tester, keyed(button));
      await click(
        tester,
        kForwardMouseButton,
        at: tester.getCenter(keyed(item)),
      );
      await tester.pumpAndSettle();
      expect(keyed(item), findsOneWidget);
      expect(vm.section, AppSection.studio);
      await mouseBack(tester);
      expect(keyed(item), findsNothing);
      expect(vm.section, AppSection.studio);
    }
  }, variant: linux);

  testWidgets(
    'rapid Back and Forward during fade-through can re-enter History',
    (tester) async {
      final vm = await mount(tester);
      await tap(tester, keyed('nav_history'));
      await tester.tap(keyed('nav_settings'));
      for (final button in [
        kBackMouseButton,
        kForwardMouseButton,
        kBackMouseButton,
      ]) {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(
          vm.section,
          button == kBackMouseButton ? AppSection.settings : AppSection.history,
        );
        await click(tester, button);
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(vm.section, AppSection.history);
      expect(keyed('history_card_hist_1'), findsOneWidget);
    },
    variant: linux,
  );

  testWidgets('browser keys and Alt arrows respect text focus and help', (
    tester,
  ) async {
    final vm = await mount(tester);
    await tap(tester, keyed('nav_settings'));
    await alt(tester, LogicalKeyboardKey.arrowLeft);
    expect(vm.section, AppSection.studio);
    await alt(tester, LogicalKeyboardKey.arrowRight);
    expect(vm.section, AppSection.settings);
    await tap(tester, keyed('search_input'));
    await alt(tester, LogicalKeyboardKey.arrowLeft);
    expect(vm.section, AppSection.settings);
    await press(tester, LogicalKeyboardKey.browserBack);
    expect(vm.section, AppSection.studio);
    await press(tester, LogicalKeyboardKey.browserForward);
    expect(vm.section, AppSection.settings);
    await tap(tester, keyed('nav_keys'));
    expect(find.text('Navigate back / forward'), findsOneWidget);
    await alt(tester, LogicalKeyboardKey.arrowLeft);
    expect(keyed('shortcuts_dialog'), findsNothing);
    await tap(tester, keyed('nav_keys'));
    await press(tester, LogicalKeyboardKey.browserBack);
    expect(keyed('shortcuts_dialog'), findsNothing);
    expect(vm.section, AppSection.settings);
  }, variant: windows);

  Future<void> swipe(
    WidgetTester tester,
    List<Offset> updates, {
    Offset start = origin,
    String? indicator,
  }) async {
    final pad = await tester.createGesture(kind: PointerDeviceKind.trackpad);
    await pad.panZoomStart(start);
    for (final pan in updates) {
      await pad.panZoomUpdate(start, pan: pan);
    }
    if (indicator != null) {
      await tester.pump();
      final slide = tester.widget<AnimatedSlide>(keyed(indicator));
      expect(slide.offset.dx, updates.last.dx < 0 ? 0.25 : -0.25);
    }
    await pad.panZoomEnd();
    await tester.pumpAndSettle();
  }

  const back = Offset(-120, 0);
  const forward = Offset(120, 0);

  testWidgets(
    'History inspector blocks Forward and consumes Back before the section',
    (tester) async {
      final vm = await mountWithHistory(tester, AppSection.history);
      final card = keyed('history_card_hist_1');
      void checkDrawer(bool open) {
        expect(vm.historyController.isDrawerOpen, open);
        expect(vm.section, AppSection.history);
      }

      await tap(tester, card);
      checkDrawer(true);
      await click(tester, kForwardMouseButton);
      await tester.pumpAndSettle();
      checkDrawer(true);
      await swipe(tester, [forward]);
      checkDrawer(true);
      await alt(tester, LogicalKeyboardKey.arrowRight);
      checkDrawer(true);
      await press(tester, LogicalKeyboardKey.browserForward);
      checkDrawer(true);
      await mouseBack(tester);
      checkDrawer(false);
      await tap(tester, card);
      await swipe(tester, [back]);
      checkDrawer(false);
      await tap(tester, card);
      await tap(tester, find.byType(FpTrendChart));
      await alt(tester, LogicalKeyboardKey.arrowLeft);
      checkDrawer(false);
      await tap(tester, card);
      await press(tester, LogicalKeyboardKey.browserBack);
      checkDrawer(false);
    },
    variant: windows,
  );

  testWidgets(
    'lightbox steps photos and consumes Back before the inspector',
    (tester) async {
      final vm = await mountWithHistory(tester, AppSection.history);
      await tap(tester, keyed('history_card_hist_1'));
      for (final dismiss in dismissOverlay) {
        await tap(tester, keyed('history_frame_0'));
        expect(find.text('1 / 4'), findsOneWidget);
        await press(tester, LogicalKeyboardKey.arrowRight);
        expect(find.text('2 / 4'), findsOneWidget);
        await dismiss(tester);
        expect(find.byType(HistoryLightboxDialog), findsNothing);
        expect(vm.historyController.isDrawerOpen, isTrue);
        expect(vm.section, AppSection.history);
      }
    },
    variant: windows,
  );

  testWidgets('swipes respect horizontal content, direction and threshold', (
    tester,
  ) async {
    final vm = await mountWithHistory(tester, AppSection.studio);
    for (final area in ['filmstrip_photo_p1', 'channel_switcher_preview']) {
      final start = tester.getCenter(keyed(area));
      await swipe(tester, [back], start: start);
      expect(vm.section, AppSection.studio);
      await swipe(tester, [forward], start: start);
      expect(vm.section, AppSection.studio);
    }
    await swipe(tester, [const Offset(-119, 0)]);
    await swipe(tester, [const Offset(-150, 80)]);
    expect(vm.section, AppSection.studio);
    await swipe(tester, [back], indicator: 'nav_gesture_back_indicator');
    expect(vm.section, AppSection.settings);
    await swipe(tester, [forward], indicator: 'nav_gesture_forward_indicator');
    expect(vm.section, AppSection.studio);
  }, variant: linux);

  void scroll(WidgetTester tester, double dx, int ms) {
    tester.binding.handlePointerEvent(
      PointerScrollEvent(
        position: origin,
        scrollDelta: Offset(dx, 0),
        timeStamp: Duration(milliseconds: ms),
      ),
    );
  }

  testWidgets('pan cancels on vertical drift or reversal and ignores scroll', (
    tester,
  ) async {
    final vm = await mountWithHistory(tester, AppSection.settings);
    await swipe(tester, [const Offset(-20, 0), const Offset(-120, 400)]);
    expect(vm.section, AppSection.settings);
    await swipe(tester, [const Offset(-130, 0), const Offset(130, 0)]);
    expect(vm.section, AppSection.settings);

    final pad = await tester.createGesture(kind: PointerDeviceKind.trackpad);
    final other = await tester.createGesture(kind: PointerDeviceKind.trackpad);
    scroll(tester, -150, 0);
    await other.panZoomStart(origin);
    await pad.panZoomStart(origin);
    await pad.panZoomUpdate(origin, pan: back);
    await other.panZoomUpdate(origin, pan: forward);
    await other.panZoomEnd();
    scroll(tester, -150, 100);
    await tester.pump(const Duration(milliseconds: 200));
    expect(vm.section, AppSection.settings);
    await pad.panZoomEnd();
    await tester.pumpAndSettle();
    expect(vm.section, AppSection.studio);
  }, variant: linux);

  testWidgets(
    'pending scroll cannot dismiss a new overlay or leave a new section',
    (tester) async {
      final vm = await mountWithHistory(tester, AppSection.settings);
      scroll(tester, 150, 0);
      await tester.tap(keyed('nav_keys'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(keyed('shortcuts_dialog'), findsOneWidget);
      expect(vm.section, AppSection.settings);
      await press(tester, LogicalKeyboardKey.escape);

      scroll(tester, 150, 500);
      await tester.tap(keyed('btn_import_photos'));
      await tester.pumpAndSettle();
      expect(keyed('menu_import_files'), findsOneWidget);
      expect(vm.section, AppSection.settings);
      await press(tester, LogicalKeyboardKey.escape);

      scroll(tester, 150, 1000);
      await tester.tap(keyed('nav_history'));
      await tester.pumpAndSettle();
      expect(vm.section, AppSection.history);
      scroll(tester, 150, 2000);
      await tester.tap(keyed('history_card_hist_1'));
      await tester.pumpAndSettle();
      expect(vm.historyController.isDrawerOpen, isTrue);
      expect(vm.section, AppSection.history);
    },
    variant: linux,
  );

  testWidgets('scroll cooldown starts at the end of the inactivity timer', (
    tester,
  ) async {
    final vm = await mount(tester);
    await tap(tester, keyed('nav_settings'));
    scroll(tester, 60, 0);
    scroll(tester, 60, 100);
    await tester.pump(const Duration(milliseconds: 179));
    expect(vm.section, AppSection.settings);
    await tester.pump(const Duration(milliseconds: 1));
    expect(vm.section, AppSection.studio);
    scroll(tester, -150, 700);
    await tester.pump(const Duration(milliseconds: 180));
    expect(vm.section, AppSection.studio);
    scroll(tester, -150, 900);
    await tester.pump(const Duration(milliseconds: 180));
    await tester.pumpAndSettle();
    expect(vm.section, AppSection.settings);
  }, variant: linux);

  testWidgets('navigation indicators respect reduced motion', (tester) async {
    await mount(tester, scaled: true);
    for (final key in [
      'nav_gesture_back_indicator',
      'nav_gesture_forward_indicator',
    ]) {
      expect(tester.widget<AnimatedSlide>(keyed(key)).duration, Duration.zero);
    }
  }, variant: linux);

  for (final size in [
    const Size(1280, 800),
    const Size(960, 700),
    const Size(1600, 900),
  ]) {
    for (final ru in [false, true]) {
      for (final scaled in [false, true]) {
        testWidgets(
          'Platform Lab $size ${ru ? "ru" : "default"} scale ${scaled ? 1.5 : 1}',
          (tester) async {
            await mount(
              tester,
              size: size,
              locale: ru ? const Locale('ru') : null,
              scaled: scaled,
            );
            final preview = find.text(
              ru ? 'Живой предпросмотр' : 'Live preview',
            );
            final media = MediaQuery.of(tester.element(preview));
            expect(media.textScaler.scale(10), scaled ? 15 : 10);
            expect(media.disableAnimations, scaled);
            final reel = tester.getRect(keyed('group_tile_g1'));
            final editor = tester.getRect(keyed('sensitivity_slider'));
            final stage = tester.getRect(keyed('preview_device_frame'));
            expect(reel.right, lessThan(editor.left));
            expect(editor.right, lessThan(stage.left));
            expect(stage.right, lessThanOrEqualTo(size.width));
            expect(find.byType(FpKbdBadge), findsNothing);
            expect(
              tester
                  .widget<Scaffold>(find.byType(Scaffold))
                  .bottomNavigationBar,
              isNull,
            );
          },
        );
      }
    }
  }
  testWidgets('group and photo navigation, cover and quick canvas', (
    tester,
  ) async {
    final vm = await mount(tester);
    for (final (key, id) in [
      (LogicalKeyboardKey.keyJ, 'g2'),
      (LogicalKeyboardKey.keyK, 'g1'),
      (LogicalKeyboardKey.arrowDown, 'g2'),
      (LogicalKeyboardKey.arrowUp, 'g1'),
    ]) {
      await press(tester, key);
      expect(vm.activeGroup.id, id);
    }
    await tap(tester, keyed('group_tile_g2'));
    expect(vm.activeGroup.id, 'g2');
    await tap(tester, keyed('group_tile_g1'));
    for (final (key, id) in [
      (LogicalKeyboardKey.keyL, 'p2'),
      (LogicalKeyboardKey.keyH, 'p1'),
      (LogicalKeyboardKey.arrowRight, 'p2'),
      (LogicalKeyboardKey.arrowLeft, 'p1'),
    ]) {
      await press(tester, key);
      expect(vm.selectedPhotoId, id);
    }
    await tap(tester, keyed('filmstrip_photo_p2'));
    expect(vm.selectedPhotoId, 'p2');
    await press(tester, LogicalKeyboardKey.keyC);
    expect(vm.activeGroup.coverMediaId, 'p2');
    await tap(tester, keyed('filmstrip_photo_p1'));
    await tap(tester, keyed('btn_set_cover'));
    expect(vm.activeGroup.coverMediaId, 'p1');
    await press(tester, LogicalKeyboardKey.keyM);
    expect(vm.settings.canvasMode, CanvasModePreference.dynamicMaterialYou);
    await tap(tester, keyed('btn_quick_canvas'));
    expect(vm.settings.canvasMode, CanvasModePreference.neutral);
  });

  testWidgets('shortcut help opens on demand and closes with Escape or ?', (
    tester,
  ) async {
    await mount(tester);
    final dialog = keyed('shortcuts_dialog');
    await press(tester, LogicalKeyboardKey.question);
    expect(dialog, findsOneWidget);
    expect(find.byType(FpKbdBadge), findsWidgets);
    await press(tester, LogicalKeyboardKey.escape);
    expect(dialog, findsNothing);
    await tap(tester, keyed('btn_shortcuts'));
    expect(dialog, findsOneWidget);
    await press(tester, LogicalKeyboardKey.question);
    expect(dialog, findsNothing);
  });

  for (final search in [true, false]) {
    testWidgets(
      'typing shortcuts edits only the ${search ? "search" : "caption"} field',
      (tester) async {
        final vm = await mount(tester);
        await press(tester, LogicalKeyboardKey.keyL);
        final field = keyed(
          search ? 'search_input' : 'input_instagram_caption',
        );
        if (search) {
          await press(tester, LogicalKeyboardKey.slash);
        } else {
          await tap(tester, field);
        }
        final input = tester.widget<EditableText>(
          find.descendant(of: field, matching: find.byType(EditableText)),
        );
        expect(input.focusNode.hasFocus, isTrue);
        var text = '';
        for (final key in [
          LogicalKeyboardKey.keyJ,
          LogicalKeyboardKey.keyK,
          LogicalKeyboardKey.keyG,
          LogicalKeyboardKey.keyP,
          LogicalKeyboardKey.keyM,
          LogicalKeyboardKey.keyC,
          LogicalKeyboardKey.question,
        ]) {
          final char = key.keyLabel.toLowerCase();
          // Widget tests deliver hardware events and IME updates separately.
          expect(await send(tester, key), isFalse, reason: char);
          text += char;
          tester.testTextInput.enterText(text);
          await tester.pump();
          expect(input.focusNode.hasFocus, isTrue);
          expect(input.controller.text, text);
          expect(
            search
                ? vm.searchQuery
                : vm.activeGroup.drafts[PlatformKind.instagram]!.caption,
            text,
          );
          expect(vm.activeGroup.id, 'g1');
          expect(vm.selectedPhotoId, 'p2');
          expect(vm.activeGroup.coverMediaId, 'p1');
          expect(vm.settings.canvasMode, CanvasModePreference.neutral);
          expect(vm.aiLoading, isFalse);
          expect(vm.publishRunFor('g1'), isNull);
          expect(keyed('shortcuts_dialog'), findsNothing);
        }
        expect(text, 'jkgpmc?');
        await press(tester, LogicalKeyboardKey.escape);
        expect(input.focusNode.hasFocus, isFalse);
        if (search) {
          expect(input.controller.text, isEmpty);
          expect(vm.searchQuery, isEmpty);
          expect(keyed('group_tile_g1'), findsOneWidget);
        }
      },
    );
  }
  testWidgets('sensitivity slider splits and restores the edited group', (
    tester,
  ) async {
    final vm = await mount(tester);
    final caption = keyed('input_instagram_caption');
    await tester.enterText(caption, 'Keep this edit');
    await press(tester, LogicalKeyboardKey.escape);
    final slider = keyed('sensitivity_slider');
    await tester.drag(keyed('btn_generate_ai'), const Offset(0, 600));
    await tester.pumpAndSettle();
    final rect = tester.getRect(slider);
    await tester.tapAt(rect.centerRight - const Offset(8, 0));
    await tester.pumpAndSettle();
    expect(vm.settings.clusteringSensitivity, greaterThanOrEqualTo(0.85));
    expect(keyed('group_tile_g_split'), findsOneWidget);
    await tester.tapAt(rect.center);
    await tester.pumpAndSettle();
    expect(vm.settings.clusteringSensitivity, lessThan(0.85));
    expect(keyed('group_tile_g_split'), findsNothing);
    expect(vm.activeGroup.mediaIds, ['p1', 'p2', 'p3']);
    expect(
      tester.widget<TextField>(caption).controller!.text,
      'Keep this edit',
    );
  });

  testWidgets('Text Post enables only Telegram', (tester) async {
    final vm = await mount(tester);
    await tap(tester, keyed('btn_text_post'));
    expect(vm.activeGroup.mediaIds, isEmpty);
    expect(vm.activePreviewChannel, PlatformKind.telegram);
    for (final platform in PlatformKind.values) {
      final chip = tester.widget<FpFilterChip>(
        keyed('platform_chip_${platform.name}'),
      );
      final telegram = platform == PlatformKind.telegram;
      expect(chip.enabled, telegram);
      expect(chip.selected, telegram);
      expect(vm.activeGroup.drafts[platform]!.enabled, telegram);
    }
  });

  testWidgets('Move to transfers the selected cover to the chosen group', (
    tester,
  ) async {
    final vm = await mount(tester);
    final destination = vm.groups[1];
    await tap(tester, keyed('dropdown_move_photo'));
    await tester.tap(find.text(destination.title).last);
    await tester.pumpAndSettle();
    expect(vm.activeGroup.id, destination.id);
    expect(vm.activeGroup.mediaIds, contains('p1'));
    expect(vm.groups.first.coverMediaId, 'p2');
  });

  testWidgets('g and Generate refresh captions for all platforms', (
    tester,
  ) async {
    final vm = await mount(tester);
    for (final hint in ['First hike', 'Second hike']) {
      vm.setContextHint(hint);
      await tester.pump();
      if (hint == 'First hike') {
        await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
      } else {
        final button = keyed('btn_generate_ai');
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
      }
      expect(vm.aiLoading, isTrue);
      await tester.pump(StudioViewModel.defaultAiDelay);
      await tester.pumpAndSettle();
      expect(vm.aiLoading, isFalse);
      for (final platform in PlatformKind.values) {
        expect(vm.activeGroup.drafts[platform]!.caption, contains(hint));
      }
      expect(
        tester
            .widget<TextField>(keyed('input_instagram_caption'))
            .controller!
            .text,
        vm.activeGroup.drafts[PlatformKind.instagram]!.caption,
      );
    }
  });

  testWidgets('Publish and Retry Failed Only show one successful History row', (
    tester,
  ) async {
    final vm = await mount(tester);
    expect(vm.simulateIgError, isTrue);
    final button = keyed('btn_publish');
    await tester.tap(button);
    await tester.pump(StudioViewModel.defaultPublishDelay);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: button, matching: find.text('Retry Failed Only')),
      findsOneWidget,
    );
    await tester.pump(tester.widget<SnackBar>(find.byType(SnackBar)).duration);
    await tester.pumpAndSettle();
    await tester.tap(button);
    expect(vm.activeGroupStatus, GroupStatusKind.sending);
    await tester.pump(); // Complete snapshot validation before staging.
    final targets = vm.publishRunFor('g1')!.targets;
    expect(
      targets[PlatformKind.instagram]!.status,
      PublishTargetStatus.staging,
    );
    for (final platform in [PlatformKind.telegram, PlatformKind.pinterest]) {
      expect(targets[platform]!.status, PublishTargetStatus.published);
    }
    await tester.pump(StudioViewModel.defaultPublishDelay);
    await tester.pumpAndSettle();
    expect(vm.activeGroupStatus, GroupStatusKind.published);
    await tap(tester, keyed('nav_history'));
    final title = find.textContaining(vm.activeGroup.title);
    expect(title, findsOneWidget);
    final card = keyed('history_card_${vm.publishRunFor('g1')!.id}');
    for (final label in ['Published', 'TG', 'IG', 'PIN']) {
      expect(
        find.descendant(of: card, matching: find.text(label)),
        findsOneWidget,
      );
    }
    await tap(tester, card);
    expect(find.text('Originals in comments · Delivered'), findsOneWidget);
  });

  testWidgets('Settings changes canvas and brightness in both directions', (
    tester,
  ) async {
    final vm = await mount(tester);
    await tap(tester, keyed('nav_settings'));
    ThemeData theme() =>
        Theme.of(tester.element(keyed('settings_canvas_switcher')));
    final neutral = theme().colorScheme.surface;
    await tap(tester, find.text('Dynamic Material You'));
    expect(vm.settings.canvasMode, CanvasModePreference.dynamicMaterialYou);
    expect(theme().colorScheme.surface, isNot(neutral));
    await tap(tester, find.text('Neutral Canvas'));
    expect(vm.settings.canvasMode, CanvasModePreference.neutral);
    expect(theme().colorScheme.surface, neutral);
    await tap(tester, find.text('Light'));
    expect(theme().brightness, Brightness.light);
    await tap(tester, find.text('Dark'));
    expect(theme().brightness, Brightness.dark);
  });

  testWidgets(
    'Import Folder menu imports real files, skips .jxl, and shows EXIF',
    (tester) async {
      // Valid 1x1 PNG so Image.file decodes cleanly without error.
      const tinyPng = <int>[
        0x89,
        0x50,
        0x4E,
        0x47,
        0x0D,
        0x0A,
        0x1A,
        0x0A,
        0x00,
        0x00,
        0x00,
        0x0D,
        0x49,
        0x48,
        0x44,
        0x52,
        0x00,
        0x00,
        0x00,
        0x01,
        0x00,
        0x00,
        0x00,
        0x01,
        0x08,
        0x02,
        0x00,
        0x00,
        0x00,
        0x90,
        0x77,
        0x53,
        0xDE,
        0x00,
        0x00,
        0x00,
        0x0C,
        0x49,
        0x44,
        0x41,
        0x54,
        0x08,
        0xD7,
        0x63,
        0xF8,
        0xCF,
        0xC0,
        0x00,
        0x00,
        0x03,
        0x01,
        0x01,
        0x00,
        0x18,
        0xDD,
        0x8D,
        0xB0,
        0x00,
        0x00,
        0x00,
        0x00,
        0x49,
        0x45,
        0x4E,
        0x44,
        0xAE,
        0x42,
        0x60,
        0x82,
      ];
      late Directory tempDir;
      late String photoPath;
      await tester.runAsync(() async {
        tempDir = await Directory.systemTemp.createTemp('fp_shell_import_');
        photoPath = p.normalize(p.join(tempDir.path, 'DSC0001.png'));
        final jxlPath = p.normalize(p.join(tempDir.path, 'ignored.jxl'));
        await File(photoPath).writeAsBytes(tinyPng);
        await File(jxlPath).writeAsBytes(const <int>[4, 5, 6]);
      });
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final fakeCore = _ShellFakeMediaCore(
        probeByPath: <String, MediaProbeResult>{
          photoPath: MediaProbeResult(
            sourcePath: photoPath,
            fileName: 'DSC0001.png',
            fileSizeBytes: 1024 * 1024,
            width: 1600,
            height: 1200,
            capturedAt: DateTime(2026, 11, 5, 14, 20),
            exif: const ExifSummary(
              cameraModel: 'Nikon Zf',
              focalLengthMm: 40,
              aperture: 2.0,
              iso: 400,
              hasGps: true,
            ),
            dominantColorHex: '#338844',
            embedding: const <double>[1.0, 0.0, 0.0, 0.0],
          ),
        },
      );

      final vm = StudioViewModel(mediaCore: fakeCore);
      addTearDown(vm.dispose);

      await mount(
        tester,
        viewModel: vm,
        onPickFolder: () async => tempDir.path,
      );

      await tap(tester, keyed('btn_import_photos'));
      await tester.tap(keyed('menu_import_folder'));
      for (var i = 0; i < 20 && vm.isDemoWorkspace; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(vm.isDemoWorkspace, isFalse);
      expect(vm.groups, hasLength(1));
      expect(vm.activeGroup.paletteSeed, '#338844');
      expect(find.text('DSC0001.png'), findsOneWidget);
      expect(find.text('Nikon Zf · 40mm · f/2 · ISO 400'), findsOneWidget);
      expect(find.text('GPS stripped'), findsOneWidget);
    },
  );

  testWidgets(
    'Filmstrip reorder buttons, Split, Merge, and Unlock controls work',
    (tester) async {
      final vm = await mount(tester);

      // Reorder p1 right -> [p2, p1, p3], then back left -> [p1, p2, p3]
      await tap(tester, keyed('btn_reorder_right'));
      expect(vm.activeGroup.mediaIds, ['p2', 'p1', 'p3']);
      await tap(tester, keyed('btn_reorder_left'));
      expect(vm.activeGroup.mediaIds, ['p1', 'p2', 'p3']);

      // Split active group at p2 -> [p1] and [p2, p3]
      await tap(tester, keyed('filmstrip_photo_p2'));
      await tap(tester, keyed('btn_split_group'));
      expect(vm.groups, hasLength(4));
      expect(vm.activeGroup.mediaIds, ['p2', 'p3']);

      // Merge active group back with g1
      await tap(tester, keyed('btn_merge_group'));
      await tap(tester, keyed('merge_target_g1'));
      expect(vm.groups, hasLength(3));
      expect(vm.activeGroup.mediaIds, ['p2', 'p3', 'p1']);
      expect(keyed('btn_unlock_groups'), findsOneWidget);

      // Unlock manual groups and re-cluster
      await tap(tester, keyed('btn_unlock_groups'));
      expect(vm.hasManualLockedPhotoGroups, isFalse);
    },
  );

  testWidgets(
    'Settings SigLIP ONNX card downloads model and enables re-embed',
    (tester) async {
      final fakeCore = _ShellFakeMediaCore();
      final vm = StudioViewModel(mediaCore: fakeCore);
      addTearDown(vm.dispose);

      await mount(tester, viewModel: vm);
      await tap(tester, keyed('nav_settings'));

      expect(keyed('settings_siglip_card'), findsOneWidget);
      expect(
        find.text('Local Visual Grouping (SigLIP ONNX CPU)'),
        findsOneWidget,
      );
      expect(keyed('btn_download_siglip'), findsOneWidget);

      await tap(tester, keyed('btn_download_siglip'));
      expect(vm.siglipStatus?.state, SiglipModelState.ready);
      expect(find.text('Model ready'), findsOneWidget);
      expect(keyed('btn_reembed_siglip'), findsOneWidget);
    },
  );
}
