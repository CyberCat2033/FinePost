import 'dart:async';
import 'dart:io';

import 'package:finepost_desktop/src/app.dart';
import 'package:finepost_desktop/src/state/studio_view_model.dart';
import 'package:finepost_desktop/src/ui/l10n_helpers.dart';
import 'package:finepost_storage/finepost_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'studio_shell_test.dart' show keyed, mount, press, tap;

Finder _inside(String key, String label) =>
    find.descendant(of: keyed(key), matching: find.text(label));

class _PendingInstagram extends Fake implements PlatformPublisher {
  @override
  PlatformKind get kind => PlatformKind.instagram;
  final result = Completer<PlatformPublishResult>();

  @override
  Future<PlatformPublishResult> publish(
    PublishJob job,
    CancelToken cancelToken, {
    PublishProgressCallback? onProgress,
  }) => result.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final fonts = File(
      Platform.resolvedExecutable,
    ).uri.resolve('../../material_fonts/');
    final loader = FontLoader('Roboto');
    for (final weight in ['Regular', 'Medium', 'Bold']) {
      loader.addFont(
        File.fromUri(
          fonts.resolve('Roboto-$weight.ttf'),
        ).readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
      );
    }
    await loader.load();
  });

  testWidgets(
    'Preset menu guards shortcuts and separates the default from the current post',
    (tester) async {
      final vm = await mount(tester);
      final pill = keyed('btn_preset_switcher');
      final personal = keyed('menu_preset_default_demo_preset_personal');
      expect(_inside('btn_preset_switcher', 'Street Brand'), findsOneWidget);
      vm.setSearchQuery('Autumn');
      await tester.pumpAndSettle();
      await tap(tester, pill);
      for (final key in [
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.digit3,
      ]) {
        await press(tester, key);
        expect(vm.activePreviewChannel, PlatformKind.instagram);
        expect(personal, findsOneWidget);
      }
      await press(tester, LogicalKeyboardKey.escape);
      expect(personal, findsNothing);
      expect(vm.searchQuery, 'Autumn');
      await press(tester, LogicalKeyboardKey.digit1);
      expect(vm.activePreviewChannel, PlatformKind.telegram);

      await tap(tester, pill);
      await tap(tester, personal);
      expect(vm.activePreset?.id, 'demo_preset_personal');
      expect(_inside('btn_preset_switcher', 'Street Brand'), findsOneWidget);
      await tap(tester, pill);
      expect(
        find.descendant(
          of: personal,
          matching: find.byIcon(Icons.check_rounded),
        ),
        findsOneWidget,
      );
      await tap(tester, keyed('menu_preset_apply_demo_preset_personal'));
      expect(_inside('btn_preset_switcher', 'Personal Diary'), findsOneWidget);
      expect(
        _inside('routing_chip_instagram', '@alex.portraits'),
        findsOneWidget,
      );
      expect(
        _inside('routing_chip_pinterest', '@client_boards'),
        findsOneWidget,
      );
      expect(
        _inside('preview_switcher_telegram', 'B&W Film Log'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Pinterest spans the spare row and the preview caret centers on the name',
    (tester) async {
      await mount(tester, size: const Size(940, 800));
      final pin = keyed('routing_chip_pinterest');
      final label = tester.widget<Text>(
        _inside('routing_chip_pinterest', '@alex_pins'),
      );
      expect(label.maxLines, 1);
      expect(label.softWrap, isFalse);
      expect(label.overflow, TextOverflow.ellipsis);
      expect(
        tester.getSize(pin).width,
        tester.getSize(keyed('studio_routing_strip')).width,
      );
      final caret = find.descendant(
        of: keyed('preview_switcher_instagram'),
        matching: find.byIcon(Icons.keyboard_arrow_down_rounded),
      );
      expect(
        tester.getCenter(caret).dy,
        closeTo(
          tester
              .getCenter(_inside('preview_switcher_instagram', '@alex.street'))
              .dy,
          0.5,
        ),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Telegram channel and discussion state follow the current post', (
    tester,
  ) async {
    final vm = await mount(tester);
    vm.setPreviewChannel(PlatformKind.telegram);
    await tester.pumpAndSettle();
    final warning = keyed('tg_no_discussion_warning');
    final preview = keyed('preview_switcher_telegram');
    final l10n = tester.element(preview).l10n;
    expect(warning, findsNothing);
    expect(
      _inside(
        'preview_switcher_telegram',
        '@street_daily · ${l10n.routingDiscussionLinked}',
      ),
      findsOneWidget,
    );
    await tap(tester, keyed('routing_chip_telegram'));
    expect(find.text(l10n.routingBotGroupLabel('Studio Bot')), findsOneWidget);
    await press(tester, LogicalKeyboardKey.digit3);
    expect(vm.activePreviewChannel, PlatformKind.telegram);
    await tap(tester, keyed('menu_route_tg_demo_tg_ch_bw'));
    expect(
      _inside(
        'preview_switcher_telegram',
        '@bw_film · ${l10n.routingNoDiscussion}',
      ),
      findsOneWidget,
    );
    expect(warning, findsOneWidget);
    expect(
      find.text(l10n.routingNoDiscussionOriginalsWarning),
      findsNWidgets(2),
    );
    expect(
      _inside('btn_preset_switcher', l10n.presetCustomLabel),
      findsOneWidget,
    );
    await tap(tester, keyed('group_tile_g2'));
    expect(_inside('routing_chip_telegram', 'Street Daily'), findsOneWidget);
    await tap(tester, keyed('group_tile_g1'));
    expect(_inside('routing_chip_telegram', 'B&W Film Log'), findsOneWidget);
    expect(warning, findsOneWidget);
    await tap(tester, preview);
    await tap(tester, keyed('menu_route_tg_demo_tg_ch_street'));
    expect(warning, findsNothing);
    expect(
      _inside('preview_switcher_telegram', 'Street Daily'),
      findsOneWidget,
    );
  });

  testWidgets(
    'Pinterest proof switches account, available boards and both tiers together',
    (tester) async {
      final vm = await mount(tester);
      vm.setPreviewChannel(PlatformKind.pinterest);
      await tester.pumpAndSettle();
      final preview = keyed('preview_switcher_pinterest');
      final l10n = tester.element(preview).l10n;
      DropdownButton<String> boards() =>
          tester.widget(keyed('dropdown_pin_board'));
      expect(
        _inside('preview_switcher_pinterest', '@alex_pins'),
        findsOneWidget,
      );
      expect(
        _inside('badge_preview_pin_tier', l10n.settingsStatusStandard),
        findsOneWidget,
      );
      expect(boards().value, 'board_autumn');
      await tap(tester, preview);
      await press(tester, LogicalKeyboardKey.digit1);
      expect(vm.activePreviewChannel, PlatformKind.pinterest);
      await tap(tester, keyed('menu_route_pin_demo_pin_client'));
      expect(
        _inside('preview_switcher_pinterest', '@client_boards'),
        findsOneWidget,
      );
      expect(
        _inside('routing_chip_pinterest', '@client_boards'),
        findsOneWidget,
      );
      for (final key in ['badge_editor_pin_tier', 'badge_preview_pin_tier']) {
        expect(_inside(key, l10n.settingsStatusTrial), findsOneWidget);
      }
      expect(boards().items!.map((item) => item.value), [
        'board_client_drafts',
        'board_client_lookbook',
      ]);
      expect(boards().value, 'board_client_drafts');
      expect(_inside('preview_device_frame', 'Client Drafts'), findsOneWidget);
      await tap(tester, keyed('dropdown_pin_board'));
      await tap(tester, find.text('Editorial Lookbook').last);
      expect(
        _inside('preview_device_frame', 'Editorial Lookbook'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Only a matching Telegram destination warns for a published hash without EXIF',
    (tester) async {
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      const tg = PlatformKind.telegram;
      await repo.saveAccount(const PlatformAccount(id: 'bot', platform: tg));
      for (final id in ['street_daily', 'bw_film']) {
        await repo.saveTelegramChannel(
          TelegramChannel(id: id, accountId: 'bot', channelId: '@$id'),
        );
      }
      await repo.replaceWorkspace(
        mediaItems: [
          MediaItem(
            id: 'photo',
            sourcePath: 'frame.jpg',
            fileName: 'frame.jpg',
            sha256: 'frame',
          ),
        ],
        groups: [
          PostGroup(
            id: 'post',
            mediaIds: ['photo'],
            drafts: {
              tg: PlatformDraft(
                platform: tg,
                enabled: true,
                accountId: 'bot',
                telegramChannelId: 'street_daily',
              ),
            },
          ),
        ],
      );
      await repo.savePublishedHashes(const [
        PublishedHashRecord(
          sha256: 'frame',
          label: 'Film',
          platform: tg,
          accountId: 'bot',
          destinationId: 'street_daily',
          destinationLabel: '@street_daily',
        ),
      ]);
      final vm = StudioViewModel(repository: repo, loadDemoData: false);
      addTearDown(vm.dispose);
      await vm.hydrate();
      await mount(tester, viewModel: vm);
      final l10n = tester.element(keyed('active_photo_exif_strip')).l10n;
      final same = _inside(
        'active_photo_exif_strip',
        l10n.duplicateSameDestinationNote('@street_daily'),
      );
      expect(same, findsOneWidget);
      await tap(tester, keyed('routing_chip_telegram'));
      await tap(tester, keyed('menu_route_tg_bw_film'));
      expect(same, findsNothing);
      expect(
        tester.widget<Text>(keyed('duplicate_other_destination_note')).data,
        l10n.duplicateOtherDestinationNote('@street_daily'),
      );
      await vm.flushPersistence();
    },
  );

  testWidgets(
    'Instagram keyboard switcher and history preserve the actual demo destinations',
    (tester) async {
      final vm = await mount(tester);
      final preview = keyed('preview_switcher_instagram');
      final l10n = tester.element(preview).l10n;
      final ink = find.descendant(of: preview, matching: find.byType(InkWell));
      Focus.of(
        tester.element(
          find.descendant(of: ink, matching: find.text('@alex.street')),
        ),
      ).requestFocus();
      await tester.pumpAndSettle();
      await press(tester, LogicalKeyboardKey.enter);
      expect(keyed('menu_route_ig_demo_ig_portraits'), findsOneWidget);
      await press(tester, LogicalKeyboardKey.escape);
      expect(keyed('menu_route_ig_demo_ig_portraits'), findsNothing);
      await press(tester, LogicalKeyboardKey.space);
      await tap(tester, keyed('menu_route_ig_demo_ig_portraits'));
      expect(
        _inside('routing_chip_instagram', '@alex.portraits'),
        findsOneWidget,
      );
      vm.setSimulateIgError(false);
      await vm.publishActiveGroup(delay: Duration.zero);
      final entry = vm.historyEntries.first;
      final entryAddress = vm.historyController
          .runById(entry.id)!
          .targets[PlatformKind.telegram]!
          .destinationAddress;
      vm.setGroupPlatformAccount(PlatformKind.instagram, 'demo_ig_street');
      await tester.pumpAndSettle();
      await tap(tester, keyed('nav_history'));
      final row = 'history_destinations_${entry.id}';
      expect(
        _inside(
          row,
          l10n.historyTargetWithDestination(
            l10n.platformInstagram,
            '@alex.portraits',
          ),
        ),
        findsOneWidget,
      );
      expect(
        _inside(
          row,
          "${l10n.historyTargetWithDestination(l10n.platformTelegram, 'Street Daily')} · $entryAddress",
        ),
        findsOneWidget,
      );
      expect(
        _inside(
          row,
          l10n.historyTargetWithDestination(
            l10n.platformPinterest,
            '@alex_pins',
          ),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Unconfigured text posts offer Telegram setup and a plain preview',
    (tester) async {
      final vm = StudioViewModel(loadDemoData: false)..createTextPost();
      addTearDown(vm.dispose);
      await mount(tester, viewModel: vm);
      final l10n = tester.element(keyed('btn_preset_switcher')).l10n;
      expect(
        _inside('btn_preset_switcher', l10n.presetNoPresets),
        findsOneWidget,
      );
      expect(
        _inside('routing_chip_telegram', l10n.routingNoChannel),
        findsOneWidget,
      );
      expect(keyed('routing_chip_instagram'), findsNothing);
      expect(keyed('routing_chip_pinterest'), findsNothing);
      expect(keyed('preview_switcher_telegram'), findsNothing);
      await tap(tester, keyed('routing_chip_telegram'));
      await tap(tester, find.text(l10n.routingManageChannels));
      expect(vm.section, AppSection.settings);
    },
  );

  testWidgets('An in-flight post locks both destination controls', (
    tester,
  ) async {
    final instagram = _PendingInstagram();
    final repo = SqliteWorkspaceRepository.inMemory();
    addTearDown(repo.close);
    final vm = StudioViewModel(
      repository: repo,
      publishEngine: PublishEngine(publishers: {instagram.kind: instagram}),
    );
    addTearDown(vm.dispose);
    await mount(tester, viewModel: vm);
    final chip = keyed('routing_chip_instagram');
    await tester.ensureVisible(chip);
    await tester.pumpAndSettle();
    final pending = vm.publishActiveGroup();
    await tester.pump();
    for (final control in [chip, keyed('preview_switcher_instagram')]) {
      expect(
        find.descendant(
          of: control,
          matching: find.byIcon(Icons.keyboard_arrow_down_rounded),
        ),
        findsNothing,
      );
      expect(
        find.descendant(of: control, matching: find.byType(InkWell)),
        findsNothing,
      );
      expect(
        find.descendant(of: control, matching: find.text('@alex.street')),
        findsOneWidget,
      );
      await tester.tap(control, warnIfMissed: false);
      await tester.pump();
      expect(keyed('menu_route_ig_demo_ig_portraits'), findsNothing);
      expect(vm.isPublishingActiveGroup, isTrue);
    }
    instagram.result.complete(
      PlatformPublishResult(
        platform: instagram.kind,
        status: PublishTargetStatus.published,
        remotePostId: 'demo-post',
      ),
    );
    await pending;
    await tester.pumpAndSettle();
  });

  for (final size in const [Size(900, 700), Size(1280, 800)]) {
    for (final language in ['en', 'ru']) {
      testWidgets('Preset and routing menus at $size, $language, 2x', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        final vm = StudioViewModel()..setPreviewChannel(PlatformKind.telegram);
        addTearDown(vm.dispose);
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(2),
              disableAnimations: true,
            ),
            child: FinePostApp(viewModel: vm, locale: Locale(language)),
          ),
        );
        await tester.pumpAndSettle();
        await tap(tester, keyed('btn_preset_switcher'));
        await tap(tester, keyed('menu_preset_apply_demo_preset_personal'));
        expect(keyed('tg_no_discussion_warning'), findsOneWidget);
        for (final p in PlatformKind.values) {
          vm.setPreviewChannel(p);
          await tester.pumpAndSettle();
          for (final prefix in ['routing_chip', 'preview_switcher']) {
            await tap(tester, keyed('${prefix}_${p.name}'));
            expect(find.byType(MenuItemButton), findsWidgets);
            await press(tester, LogicalKeyboardKey.escape);
            expect(find.byType(MenuItemButton), findsNothing);
          }
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
