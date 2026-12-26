import "dart:io";

import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_desktop/src/app.dart';
import 'package:finepost_desktop/src/state/studio_view_model.dart';
import 'package:finepost_domain/finepost_domain.dart';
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
    final row = find.ancestor(of: title, matching: find.byType(Wrap)).first;
    expect(
      find.descendant(
        of: row,
        matching: find.text('TG + Orig · IG · Pinterest'),
      ),
      findsOneWidget,
    );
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
