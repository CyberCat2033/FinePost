import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:finepost_desktop/l10n/app_localizations_en.dart';
import 'package:finepost_desktop/l10n/app_localizations_ru.dart';
import 'package:finepost_desktop/src/app.dart';
import 'package:finepost_desktop/src/state/schedule_controller.dart';
import 'package:finepost_desktop/src/state/studio_view_model.dart';
import 'package:finepost_desktop/src/ui/l10n_helpers.dart';
import 'package:finepost_desktop/src/ui/studio/curation_ribbon.dart';
import 'package:finepost_desktop/src/ui/studio/media_tools_drawer.dart';
import 'package:finepost_desktop/src/ui/studio/platform_preview_stage.dart';
import 'package:finepost_desktop/src/ui/studio/watermark_overlay.dart';
import 'package:finepost_storage/finepost_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'studio_shell_test.dart' show keyed, mount, press, tap;

const _tg = PlatformKind.telegram;
const _pin = PlatformKind.pinterest;
const _ig = PlatformKind.instagram;
const _mark = WatermarkConfig(mode: WatermarkMode.text, text: 'Studio');

class _Publisher extends Fake implements PlatformPublisher {
  final jobs = <PublishJob>[];
  @override
  PlatformKind get kind => _tg;
  @override
  Future<PlatformPublishResult> publish(
    PublishJob job,
    CancelToken cancelToken, {
    PublishProgressCallback? onProgress,
  }) async {
    jobs.add(job);
    if (jobs.length == 1) throw StateError('offline');
    return PlatformPublishResult(
      platform: kind,
      status: PublishTargetStatus.published,
      remotePostId: 'published-${jobs.length}',
    );
  }
}

class _Vlm extends Fake implements VlmClient {
  late VlmGenerationRequest request;
  @override
  Future<VlmGenerationResult> generateDrafts(
    VlmGenerationRequest request,
    CancelToken cancelToken,
  ) async {
    this.request = request;
    return VlmGenerationResult(
      drafts: {
        _pin: PlatformDraft(
          platform: _pin,
          caption: 'Sky\n\nНебо',
          title: 'Blue',
          hashtags: ['#sky'],
        ),
      },
    );
  }
}

class _Media extends Fake implements MediaCoreClient {
  @override
  bool get isNativeAvailable => true;
  @override
  String get engineVersion => 'test';
  @override
  Future<List<int>> prepareVlmImage(
    String sourcePath, {
    int maxEdge = 768,
    int jpegQuality = 82,
  }) async => [1];
}

Future<StudioViewModel> _workspace({
  SqliteWorkspaceRepository? repository,
  _Publisher? publisher,
  _Vlm? client,
  bool oversized = false,
}) async {
  final repo = repository ?? SqliteWorkspaceRepository.inMemory();
  await repo.saveAccount(
    PlatformAccount(id: 'bot', platform: _tg, isDefault: true),
  );
  await repo.saveTelegramChannel(
    TelegramChannel(
      id: 'channel',
      accountId: 'bot',
      channelId: '@test',
      isDefault: true,
      discussionGroupId: '123',
    ),
  );
  final media = [
    for (final (i, score) in [12.0, 60.0, 93.0].indexed)
      MediaItem(
        id: 'p$i',
        sourcePath: 'assets/demo/autumn${i + 1}.png',
        fileName: 'frame$i.png',
        fileSizeBytes: oversized && i == 1 ? 51 * 1024 * 1024 : 1024,
        width: 800,
        height: 600,
        sharpnessScore: score,
        pHash: ['ffffffffffffffff', '0000000000000001', '0000000000000000'][i],
        sha256: sha256
            .convert(File('assets/demo/autumn${i + 1}.png').readAsBytesSync())
            .toString(),
      ),
  ];
  await repo.replaceWorkspace(
    mediaItems: media,
    groups: [
      PostGroup(
        id: 'g',
        title: 'Sunrise',
        mediaIds: media.map((p) => p.id).toList(),
        coverMediaId: 'p0',
        tgAttachOriginals: true,
        drafts: {
          for (final p in PlatformKind.values)
            p: PlatformDraft(
              platform: p,
              enabled: p == _tg,
              caption: 'Morning',
              accountId: p == _tg ? 'bot' : null,
              telegramChannelId: p == _tg ? 'channel' : null,
            ),
        },
      ),
    ],
  );
  final vm = StudioViewModel(
    repository: repo,
    loadDemoData: false,
    vlmClient: client,
    mediaCore: client == null ? null : _Media(),
    publishEngine: publisher == null
        ? null
        : PublishEngine(publishers: {_tg: publisher}),
  );
  addTearDown(() async {
    vm.dispose();
    await vm.scheduleController.closed;
    await repo.close();
  });
  await vm.hydrate();
  vm.setPreviewChannel(_tg);
  return vm;
}

Finder _mode(String text) =>
    find.descendant(of: keyed('watermark_mode'), matching: find.text(text));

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
        ).readAsBytes().then((b) => ByteData.sublistView(b)),
      );
    }
    await loader.load();
  });

  testWidgets('Studio W and R respect modal routes and caption focus', (
    tester,
  ) async {
    final vm = await _workspace();
    await mount(tester, viewModel: vm);
    for (final (key, tab) in [
      (LogicalKeyboardKey.keyW, 'watermark'),
      (LogicalKeyboardKey.keyR, 'culls'),
    ]) {
      await press(tester, key);
      expect(find.byType(MediaToolsDrawer), findsOneWidget);
      expect(
        tester.widget<ChoiceChip>(keyed('media_tab_$tab')).selected,
        isTrue,
      );
      await press(tester, LogicalKeyboardKey.escape);
      expect(find.byType(MediaToolsDrawer), findsNothing);
    }
    final caption = keyed('input_telegram_caption');
    await tap(tester, caption);
    await press(tester, LogicalKeyboardKey.keyW);
    await press(tester, LogicalKeyboardKey.keyR);
    expect(find.byType(MediaToolsDrawer), findsNothing);
    await tester.enterText(caption, 'wr');
    expect(vm.activeGroup.drafts[_tg]!.caption, 'wr');
    await press(tester, LogicalKeyboardKey.escape);
    await press(tester, LogicalKeyboardKey.question);
    expect(keyed('shortcuts_dialog'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.keyW);
    await press(tester, LogicalKeyboardKey.keyR);
    expect(find.byType(MediaToolsDrawer), findsNothing);
    await press(tester, LogicalKeyboardKey.escape);
    vm.setNavigationPage(AppSection.settings);
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.keyW);
    await press(tester, LogicalKeyboardKey.keyR);
    expect(find.byType(MediaToolsDrawer), findsNothing);
  });

  test('watermark errors use distinct English and Russian messages', () {
    final en = AppLocalizationsEn();
    final ru = AppLocalizationsRu();
    for (final (code, english, russian) in [
      ('watermark_invalid', en.watermarkInvalid, ru.watermarkInvalid),
      (
        'watermark_unavailable',
        en.watermarkUnavailable,
        ru.watermarkUnavailable,
      ),
      (
        'watermark_logo_tampered',
        en.watermarkLogoTampered,
        ru.watermarkLogoTampered,
      ),
      ('watermark_corrupt', en.watermarkCorrupt, ru.watermarkCorrupt),
    ]) {
      expect(publishErrorMessage(en, code), english);
      expect(publishErrorMessage(ru, code), russian);
      expect(russian, isNot(english));
    }
  });

  testWidgets(
    'Telegram discussion uses the count after culling and skipping oversized files',
    (tester) async {
      final vm = await _workspace(oversized: true);
      vm.toggleMediaCulled('p0');
      await mount(tester, viewModel: vm);
      expect(find.text('Discussion · 2 originals'), findsOneWidget);
      vm.setSkipOversizedTelegramOriginals(true);
      await tester.pumpAndSettle();
      expect(find.text('Discussion · 1 original'), findsOneWidget);
    },
  );

  test(
    'Telegram delivery excludes culled and skipped originals even after Studio edits',
    () async {
      final vm = await _workspace(oversized: true);
      vm
        ..toggleMediaCulled('p0')
        ..setSkipOversizedTelegramOriginals(true);
      await vm.publishActiveGroup(delay: Duration.zero);
      final l = AppLocalizationsEn();
      final state = vm.publishRunFor('g')!.targets[_tg]!;
      String detail() => deliveryDetailText(l, vm, vm.activeGroup, _tg, state);
      expect(detail(), l.deliveryTgPostedWithOriginals(1));
      vm
        ..restoreAllCulled()
        ..setSkipOversizedTelegramOriginals(false);
      expect(detail(), l.deliveryTgPostedWithOriginals(1));
    },
  );

  testWidgets(
    'ribbon reports blur, burst, watermark and languages, review keeps the best frame',
    (tester) async {
      final repo = SqliteWorkspaceRepository.inMemory();
      final vm = await _workspace(repository: repo);
      vm.setDefaultWatermark(_mark);
      await mount(tester, viewModel: vm);
      expect(find.byType(CurationRibbon), findsOneWidget);
      expect(find.textContaining('2 flagged'), findsOneWidget);
      expect(find.textContaining('Text · 65%'), findsOneWidget);
      expect(find.text('TG EN · IG EN · PIN EN'), findsOneWidget);
      await tap(tester, keyed('ribbon_culling'));
      expect(find.text('Best'), findsOneWidget);
      expect(find.text('Burst duplicate'), findsOneWidget);
      await tap(tester, keyed('apply_culls'));
      expect(vm.keptPhotosOf(vm.activeGroup).single.id, 'p2');
      expect(vm.activeGroup.coverMediaId, 'p2');
      vm.togglePlatform(_ig);
      expect(vm.activeGroup.mediaIds, ['p0', 'p1', 'p2']);
      expect(vm.activeGroup.watermarkOverride, isNull);
      await vm.flushPersistence();
      final stored = await repo.loadMediaItems();
      expect(stored.first.cullReason, CullReason.blurry);
      expect(stored[1].cullReason, CullReason.burstDuplicate);
      expect(stored[1].burstGroupId, 'burst:p2');
      await tap(tester, keyed('cull_p1'));
      expect(vm.mediaById('p1')!.isCulled, isFalse);
      await tap(tester, keyed('cull_p1'));
      expect(vm.mediaById('p1')!.cullReason, CullReason.manual);
      await tap(tester, keyed('restore_culls'));
      expect(vm.keptPhotosOf(vm.activeGroup), hasLength(3));
      await press(tester, LogicalKeyboardKey.escape);
      expect(find.byType(MediaToolsDrawer), findsNothing);
      vm.toggleMediaCulled('p0');
      await tester.pumpAndSettle();
      await tap(tester, keyed('keep_p0'));
      expect(vm.mediaById('p0')!.isCulled, isFalse);
    },
  );

  testWidgets(
    'Watermark Studio controls update the proof and opt in originals separately',
    (tester) async {
      final vm = await _workspace();
      vm.applyRecommendedCulls();
      await mount(tester, viewModel: vm);
      final overlay = find.descendant(
        of: find.byType(PlatformPreviewStage),
        matching: find.byType(WatermarkOverlay),
      );
      expect(overlay, findsNothing);
      await tap(tester, keyed('ribbon_watermark'));
      await tap(tester, _mode('Text'));
      expect(find.text('Enter watermark text.'), findsOneWidget);
      await tester.enterText(keyed('watermark_text'), 'Artist');
      await tester.pumpAndSettle();
      await tap(tester, keyed('anchor_topLeft'));
      await tap(tester, keyed('media_slider_opacity'));
      final mark = tester.widget<WatermarkOverlay>(overlay).config;
      expect(mark.anchor, WatermarkAnchor.topLeft);
      expect(mark.opacity, closeTo(0.52, 0.02));
      expect(mark.text, 'Artist');
      expect(mark.applyToTelegramOriginals, isFalse);
      await tap(tester, keyed('watermark_originals'));
      expect(overlay, findsNWidgets(2));
      await tap(tester, _mode('PNG'));
      expect(find.text('Choose a PNG logo.'), findsOneWidget);
      vm.setWatermarkOverride(
        vm.activeGroup.watermarkOverride!.copyWith(logoPath: 'missing.png'),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Cannot open this PNG'), findsOneWidget);
      await tap(tester, _mode('Off'));
      expect(overlay, findsNothing);
      await tap(tester, keyed('use_default_watermark'));
      expect(vm.activeGroup.watermarkOverride, isNull);
      vm.setDefaultWatermark(_mark);
      await tester.pumpAndSettle();
      await tester.enterText(keyed('watermark_text'), 'First edit');
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);
      await tap(tester, keyed('use_default_watermark'));
      expect(
        tester.widget<TextField>(keyed('watermark_text')).controller!.text,
        _mark.text,
      );
      await press(tester, LogicalKeyboardKey.escape);
      for (final platform in [_ig, _pin]) {
        vm.setPreviewChannel(platform);
        await tester.pumpAndSettle();
        expect(tester.widget<WatermarkOverlay>(overlay).config, _mark);
      }
    },
  );

  testWidgets(
    'language pills preserve edits, Generate uses bilingual output independent of UI locale',
    (tester) async {
      final client = _Vlm();
      final repo = SqliteWorkspaceRepository.inMemory();
      final vm = await _workspace(repository: repo, client: client);
      vm
        ..setLocaleCode('ru')
        ..setPreviewChannel(_pin)
        ..updateDraftTitle(_pin, 'Original')
        ..updateDraftHashtags(_pin, '#old')
        ..applyRecommendedCulls();
      await mount(tester, viewModel: vm);
      PlatformDraft draft() => vm.activeGroup.drafts[_pin]!;
      await tap(tester, keyed('language_pinterest'));
      await tap(tester, keyed('lang_primary_de'));
      expect(draft().caption, isEmpty);
      vm.updateDraftCaption(_pin, 'Morgen');
      await tester.pumpAndSettle();
      await tap(tester, keyed('lang_primary_en'));
      expect(draft().caption, 'Morning');
      expect(draft().title, 'Original');
      expect(draft().hashtags, ['#old']);
      expect(draft().languageVariants['de']!.caption, 'Morgen');
      await tap(tester, keyed('lang_secondary_ru'));
      await press(tester, LogicalKeyboardKey.escape);
      await tap(tester, keyed('btn_generate_ai'));
      expect(client.request.platformLanguages[_pin]!.storageKey, 'en+ru');
      expect(client.request.platformLanguages[_tg]!.storageKey, 'en');
      expect(client.request.localeCode, 'en');
      expect(client.request.images, hasLength(1));
      expect(draft().caption, 'Sky\n\nНебо');
      expect(draft().languageVariants['en+ru']!.title, 'Blue');
      await vm.flushPersistence();
      final saved = (await repo.loadGroups()).single.drafts[_pin]!;
      expect(saved.languageConfig, draft().languageConfig);
      expect(saved.languageVariants, draft().languageVariants);
    },
  );

  test(
    'SQLite persists settings, inherited drafts, and post overrides independently',
    () async {
      final repo = SqliteWorkspaceRepository.inMemory();
      final vm = await _workspace(repository: repo);
      final languages = PlatformLanguageConfig(
        primaryLanguage: 'it',
        secondaryLanguage: 'ja',
      );
      vm
        ..setDefaultWatermark(_mark)
        ..setDefaultCaptionLanguage(_ig, languages)
        ..updateCullingThresholds(blurThreshold: 40, burstHammingThreshold: 5)
        ..setWatermarkOverride(_mark.copyWith(anchor: WatermarkAnchor.center));
      await vm.flushPersistence();
      final settings = await repo.loadSettings();
      expect(settings.defaultWatermark, _mark);
      expect(settings.defaultCaptionLanguages[_ig], languages);
      expect(settings.cullBlurThreshold, 40);
      expect(settings.cullBurstHammingThreshold, 5);
      expect(
        (await repo.loadGroups()).single.watermarkOverride!.anchor,
        WatermarkAnchor.center,
      );
      expect(
        vm.activeGroup.drafts[_ig]!.languageVariants['en']!.caption,
        'Morning',
      );
      vm.setDefaultCaptionLanguage(_ig, PlatformLanguageConfig());
      expect(vm.activeGroup.drafts[_ig]!.caption, 'Morning');
    },
  );

  test(
    'publish, history retry and scheduled dispatch keep frozen watermark and frames',
    () async {
      final publisher = _Publisher();
      final repo = SqliteWorkspaceRepository.inMemory();
      final vm = await _workspace(repository: repo, publisher: publisher);
      vm
        ..setDefaultWatermark(_mark)
        ..applyRecommendedCulls();
      final queue = vm.scheduleController;
      final post = await queue.scheduleGroup(
        group: vm.activeGroup,
        scheduledAtLocal: DateTime.now().add(const Duration(hours: 1)),
      );
      expect(post.snapshot.watermark, _mark);
      expect(
        (await repo.loadScheduledPosts()).single.snapshot.watermark,
        _mark,
      );
      expect(post.snapshot.media.single.mediaId, 'p2');
      await vm.publishActiveGroup();
      final run = publisher.jobs.single.runId;
      expect((await repo.loadPublishSnapshot(run))!.watermark, _mark);
      vm
        ..setDefaultWatermark(const WatermarkConfig.off())
        ..restoreAllCulled()
        ..toggleMediaCulled('p2');
      await vm.retryHistoryRun(run, confirmUnknownOutcomes: true);
      expect(publisher.jobs, hasLength(2));
      expect(
        (await queue.publishNow(post.id))!.status,
        ScheduledPostStatus.published,
      );
      expect(publisher.jobs, hasLength(3));
      for (final job in publisher.jobs) {
        expect(job.group.watermarkOverride, _mark);
        expect(job.group.mediaIds, ['p2']);
        expect(job.mediaItems.single.id, 'p2');
      }
    },
  );

  test('all frames excluded cannot silently become a text post', () async {
    final vm = await _workspace();
    for (final id in vm.activeGroup.mediaIds) {
      vm.toggleMediaCulled(id);
    }
    await vm.publishActiveGroup();
    expect(vm.latestNotice!.kind, StudioNoticeKind.allCulled);
    expect(
      () => vm.scheduleController.planGroup(
        vm.activeGroup,
        DateTime.now().add(const Duration(hours: 1)),
      ),
      throwsA(ScheduleError.allCulled),
    );
  });

  testWidgets(
    '1280×800 at 2x with reduced motion fits the drawer, language dialog and Settings',
    (tester) async {
      final vm = await _workspace();
      vm.setDefaultWatermark(_mark);
      const size = Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(2),
            disableAnimations: true,
          ),
          child: FinePostApp(viewModel: vm, locale: const Locale('ru')),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, keyed('ribbon_culling'));
      await tap(tester, keyed('media_tab_watermark'));
      await tap(tester, keyed('anchor_center'));
      await press(tester, LogicalKeyboardKey.escape);
      await tap(tester, keyed('ribbon_languages'));
      await tap(tester, keyed('language_telegram').last);
      await tap(tester, keyed('lang_primary_uk'));
      await press(tester, LogicalKeyboardKey.escape);
      await press(tester, LogicalKeyboardKey.escape);
      vm.setNavigationPage(AppSection.settings);
      await tester.pumpAndSettle();
      await tester.ensureVisible(keyed('settings_media_tools'));
      await tester.pumpAndSettle();
      await tap(tester, keyed('language_instagram'));
      await tap(tester, keyed('lang_secondary_fr'));
      await press(tester, LogicalKeyboardKey.escape);
      expect(vm.settings.defaultCaptionLanguages[_ig]!.storageKey, 'en+fr');
      await tap(tester, keyed('media_slider_blur'));
      expect(vm.settings.cullBlurThreshold, 50);
      await tap(tester, keyed('anchor_bottomCenter'));
      expect(vm.settings.defaultWatermark.anchor, WatermarkAnchor.bottomCenter);
      expect(tester.takeException(), isNull);
    },
  );
}
