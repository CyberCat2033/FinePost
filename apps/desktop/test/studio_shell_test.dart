import "dart:io";

import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_desktop/src/app.dart';
import 'package:finepost_desktop/src/state/studio_view_model.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Finder keyed(String name) => find.byKey(Key(name));

Future<StudioViewModel> mount(
  WidgetTester tester, {
  Size size = const Size(1280, 800),
  Locale? locale,
  bool scaled = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final vm = StudioViewModel();
  addTearDown(vm.dispose);
  final app = FinePostApp(viewModel: vm, locale: locale);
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
}
