import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:finepost_ai_client/finepost_ai_client.dart';
import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_desktop/src/app.dart';
import 'package:finepost_desktop/src/state/history_controller.dart';
import 'package:finepost_desktop/src/state/schedule_controller.dart';
import 'package:finepost_desktop/src/state/studio_view_model.dart';
import 'package:finepost_desktop/src/ui/l10n_helpers.dart';
import 'package:finepost_desktop/src/ui/studio/platform_preview_stage.dart';
import 'package:finepost_desktop/src/ui/studio/video_card.dart';
import 'package:finepost_desktop/src/ui/studio/video_inspector_drawer.dart';
import 'package:finepost_storage/finepost_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'studio_shell_test.dart' show keyed, mount, press, tap;

const _poster = 'assets/demo/autumn1.png';
const _frame = 'assets/demo/autumn2.png';
final _clip = File('test/stage74-$pid.mp4');

class _Video extends Fake implements VideoMediaClient {
  final checks = <bool>[];
  final covers = <int>[];
  int refreshes = 0;
  Completer<void>? editGate;
  CancelToken? posterToken;
  bool missing = false;
  int duration = 42000;
  int rotation = 0;
  List<String> frames = const [_poster, _frame];

  @override
  Future<VideoToolStatus> detectTools({
    String? ffmpegPath,
    String? ffprobePath,
    bool probeHardware = false,
  }) async {
    checks.add(probeHardware);
    expect(ffmpegPath, '/bin/ffmpeg');
    expect(ffprobePath, '/bin/ffprobe');
    return VideoToolStatus(
      ffmpegAvailable: true,
      ffprobeAvailable: true,
      ffmpegVersion: '7.1',
      ffprobeVersion: '7.0',
      availableHardwareEncoders: [
        if (probeHardware) VideoHardwareEncoder.vaapi,
      ],
    );
  }

  @override
  Future<MediaProbeResult> probeVideo(
    String sourcePath, {
    required String thumbnailCacheDir,
    int coverTimestampMs = 0,
    int maxKeyframeEdge = 768,
    int keyframeCount = 4,
    CancelToken? cancelToken,
  }) async {
    if (missing) throw StateError('unavailable');
    expect(maxKeyframeEdge, lessThanOrEqualTo(768));
    return MediaProbeResult(
      sourcePath: sourcePath,
      fileName: 'sunset.mp4',
      width: 1080,
      height: 1920,
      kind: MediaKind.video,
      thumbnailPath: _poster,
      fileSizeBytes: 51 * 1024 * 1024,
      sha256: sha256.convert([1, 2, 3]).toString(),
      video: VideoMetadata(
        durationMs: duration,
        rotationDegrees: rotation,
        videoCodec: 'h264',
        audioCodec: 'aac',
        fps: 30,
        hasAudio: true,
        hasGpsMetadata: true,
        keyframePaths: frames,
      ),
    );
  }

  @override
  Future<String> extractPosterFrame(
    String sourcePath, {
    required String outputPath,
    required int timestampMs,
    int maxEdge = 1080,
    CancelToken? cancelToken,
  }) async {
    covers.add(timestampMs);
    posterToken = cancelToken;
    await editGate?.future;
    return _frame;
  }

  @override
  Future<List<String>> extractKeyframes(
    String sourcePath, {
    required String outputDir,
    int maxFrames = 4,
    int maxEdge = 768,
    CancelToken? cancelToken,
  }) async {
    expect(maxEdge, lessThanOrEqualTo(768));
    refreshes++;
    await editGate?.future;
    return [_frame];
  }
}

class _Media extends Fake implements MediaCoreClient {
  @override
  bool get isNativeAvailable => true;

  @override
  Future<SiglipModelStatus> getSiglipStatus() async => const SiglipModelStatus(
    state: SiglipModelState.notDownloaded,
    modelId: 'test',
  );

  @override
  Future<List<MediaProbeResult>> importBatch(
    MediaImportRequest request, {
    CancelToken? cancelToken,
    void Function(int done, int total)? onProgress,
  }) async => [
    for (final path in request.sourcePaths)
      MediaProbeResult(
        sourcePath: path,
        fileName: 'photo.png',
        width: 800,
        height: 600,
      ),
  ];

  // A 16×16 JPEG returned when the AI adapter normalizes a cached PNG.
  final jpeg = base64Decode(
    '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8U'
    'HRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgN'
    'DRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIy'
    'MjIyMjL/wAARCAAQABADASIAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAA'
    'AAAAb/xAAUEAEAAAAAAAAAAAAAAAAAAAAA/8QAFAEBAAAAAAAAAAAAAAAAAAAABv/EABQRAQ'
    'AAAAAAAAAAAAAAAAAAAAD/2gAMAwEAAhEDEQA/AIoAaD3/2Q==',
  );
  final prepared = <(String, int)>[];

  @override
  Future<List<int>> prepareVlmImage(
    String sourcePath, {
    int maxEdge = 768,
    int jpegQuality = 82,
  }) async {
    prepared.add((sourcePath, maxEdge));
    return jpeg;
  }
}

class _Ai extends Fake implements VlmClient {
  late VlmGenerationRequest received;
  @override
  Future<VlmGenerationResult> generateDrafts(
    VlmGenerationRequest request,
    CancelToken cancelToken,
  ) async {
    received = request;
    return VlmGenerationResult(
      drafts: {
        PlatformKind.telegram: PlatformDraft(
          platform: PlatformKind.telegram,
          caption: 'Sunset',
        ),
      },
    );
  }
}

Future<StudioViewModel> _workspace(
  _Video? client, {
  SqliteWorkspaceRepository? repository,
  VlmClient? ai,
  MediaCoreClient? media,
}) async {
  final repo = repository ?? SqliteWorkspaceRepository.inMemory();
  await repo.saveAccount(
    PlatformAccount(
      id: 'bot',
      platform: PlatformKind.telegram,
      isDefault: true,
    ),
  );
  await repo.saveTelegramChannel(
    TelegramChannel(
      id: 'channel',
      accountId: 'bot',
      channelId: '@test',
      isDefault: true,
    ),
  );
  final vm = StudioViewModel(
    repository: repo,
    loadDemoData: false,
    videoMediaClient: client,
    mediaCore: media,
    vlmClient: ai,
  );
  addTearDown(() async {
    vm.dispose();
    await vm.scheduleController.closed;
    await repo.close();
  });
  await vm.hydrate();
  return vm;
}

Future<void> _import(StudioViewModel vm, [List<String>? paths]) async {
  await IOOverrides.runZoned(
    () => vm.importPaths(paths ?? [_clip.path]),
    fseGetType: (path, follow) async =>
        FileSystemEntity.typeSync(path, followLinks: follow),
  );
  await vm.flushPersistence();
}

void _telegramOnly(StudioViewModel vm) {
  vm.togglePlatform(PlatformKind.instagram);
  vm.togglePlatform(PlatformKind.pinterest);
  vm.updateVideoExportSettings(
    vm.settings.videoExport.copyWith(autoTranscodeTelegramOver50Mb: true),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    _clip.createSync(exclusive: true);
    _clip.writeAsBytesSync([1, 2, 3]);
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
    final icons = FontLoader('MaterialIcons');
    icons.addFont(
      File.fromUri(
        fonts.resolve('MaterialIcons-Regular.otf'),
      ).readAsBytes().then((b) => ByteData.sublistView(b)),
    );
    await icons.load();
  });
  tearDownAll(() => _clip.deleteSync());

  test('missing adapter or failed probe gives a safe notice', () async {
    for (final client in [null, _Video()..missing = true]) {
      final vm = await _workspace(client);
      await vm.importPaths([_clip.path]);
      expect(vm.hasGroups, isFalse);
      expect(vm.latestNotice!.kind, StudioNoticeKind.videoUnavailable);
    }
  });

  test(
    'regrouping keeps clips separate and VLM receives a single original video context',
    () async {
      final client = _Video()..duration = 2900;
      final ai = _Ai();
      final vm = await _workspace(client, ai: ai);
      await vm.importPaths([_clip.path]);
      await vm.importPaths([_clip.path]);
      vm.unlockManualGroupsAndRecluster();
      expect(vm.groups, hasLength(2));
      expect(vm.groups.every((g) => g.mediaIds.length == 1), isTrue);
      for (final p in [PlatformKind.instagram, PlatformKind.pinterest]) {
        expect(
          vm.videoValidation(vm.activeGroup, p).issues,
          contains(VideoIssue.tooShort),
        );
      }
      await vm.publishActiveGroup();
      expect(vm.latestNotice!.kind, StudioNoticeKind.videoBlocked);
      await vm.generateAiCaptions();
      expect(ai.received.images, isEmpty);
      expect(ai.received.mediaItems.single, vm.activeVideo);
      expect(ai.received.mediaItems.single.video!.keyframePaths, [
        _poster,
        _frame,
      ]);
    },
  );

  test(
    'AI validates each video frame once and includes video context on the wire',
    () async {
      final previous = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = previous);
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final requests = <List<Object?>>[];
      server.listen((request) async {
        final body =
            jsonDecode(await utf8.decoder.bind(request).join())
                as Map<String, Object?>;
        final messages = body['messages'] as List<Object?>;
        final user = messages.last as Map<String, Object?>;
        requests.add(user['content'] as List<Object?>);
        request.response.write(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content': jsonEncode({'telegram_caption': 'Sunset'}),
                },
              },
            ],
          }),
        );
        await request.response.close();
      });
      final core = _Media();
      final ai = OpenAiCompatibleVlmClient(
        baseUrl: 'http://127.0.0.1:${server.port}',
        model: 'test',
        mediaCore: core,
        generationTimeout: const Duration(seconds: 5),
      );
      addTearDown(ai.dispose);
      final video = _Video();
      final vm = await _workspace(video, ai: ai, media: core);
      await _import(vm);
      await vm.regeneratePlatformDraft(PlatformKind.telegram);
      expect(vm.aiErrorMessage, isNull);
      expect(core.prepared, [(_poster, 768), (_frame, 768)]);
      final parts = requests.single.cast<Map<String, Object?>>();
      expect(parts, hasLength(3));
      for (final image in parts.take(2)) {
        expect(image['image_url'], {
          'url': 'data:image/jpeg;base64,${base64Encode(core.jpeg)}',
        });
      }
      expect(
        parts.last['text'],
        contains('42.0 seconds, vertical 9:16, audio present'),
      );
      expect(parts.last['text'], contains('Instagram Reels'));

      video
        ..rotation = 90
        ..frames = const [];
      await _import(vm);
      await vm.regeneratePlatformDraft(PlatformKind.telegram);
      expect(core.prepared.last, (_poster, 768));
      expect(requests, hasLength(2));
      expect(requests.last, hasLength(2));
      expect(
        (requests.last.last as Map<String, Object?>)['text'],
        contains('landscape'),
      );

      // Even an invalid resize result must be rejected before another HTTP call.
      final sof = core.jpeg.indexOf(0xc0);
      core.jpeg[sof + 4] = 3;
      core.jpeg[sof + 5] = 1; // 769 px
      await vm.regeneratePlatformDraft(PlatformKind.telegram);
      expect(vm.latestNotice!.kind, StudioNoticeKind.aiFailed);
      expect(requests, hasLength(2));
    },
  );

  test(
    'schedule and history freeze the clamped timestamp independently of Studio',
    () async {
      final repo = SqliteWorkspaceRepository.inMemory();
      final vm = await _workspace(_Video(), repository: repo);
      await vm.importPaths([_clip.path]);
      final id = vm.activeVideo!.id;
      await vm.setVideoCoverTimestamp(id, 99000);
      _telegramOnly(vm);
      await vm.scheduleController.scheduleGroup(
        group: vm.activeGroup,
        scheduledAtLocal: DateTime.now().add(const Duration(hours: 1)),
      );
      vm.setSimulateIgError(false);
      await vm.publishActiveGroup(delay: Duration.zero);
      await vm.setVideoCoverTimestamp(id, -500);
      expect(vm.activeVideo!.video!.coverTimestampMs, 0);
      final run = vm.historyController.runs.first;
      for (final snapshot in [
        (await repo.loadScheduledPosts()).single.snapshot,
        (await repo.loadPublishSnapshot(run.id))!,
      ]) {
        final frame = snapshot.media.single;
        expect(frame.kind, MediaKind.video);
        expect(frame.durationMs, 42000);
        expect(frame.coverTimestampMs, 42000);
      }
    },
  );

  test(
    'legacy video snapshots still restore the saved duration and cover',
    () async {
      final restored = await verifiedHistoryMedia(
        PublishedMediaSnapshot(
          mediaId: 'legacy',
          kind: MediaKind.video,
          fileName: 'legacy.mp4',
          sourcePath: _clip.path,
          durationMs: 9500,
          coverTimestampMs: 1200,
        ),
      );
      expect(
        restored!.video,
        VideoMetadata(durationMs: 9500, coverTimestampMs: 1200),
      );
    },
  );

  test('publish and schedule wait for the applied cover to be saved', () async {
    final repo = SqliteWorkspaceRepository.inMemory();
    final client = _Video();
    final vm = await _workspace(client, repository: repo);
    await _import(vm);
    _telegramOnly(vm);
    final gate = client.editGate = Completer<void>();
    final edit = vm.setVideoCoverTimestamp(vm.activeVideo!.id, 12345);
    final at = DateTime.now().add(const Duration(hours: 1));
    expect(
      () => vm.scheduleController.planGroup(vm.activeGroup, at),
      throwsA(ScheduleError.busy),
    );
    final schedule = vm.scheduleController.scheduleGroup(
      group: vm.activeGroup,
      scheduledAtLocal: at,
    );
    final publish = vm.publishActiveGroup(delay: Duration.zero);
    await vm.flushPersistence();
    expect(await repo.loadPublishHistory(), isEmpty);
    expect(await repo.loadScheduledPosts(), isEmpty);
    gate.complete();
    await edit;
    await publish;
    final post = await schedule;
    await vm.flushPersistence();
    final run = (await repo.loadPublishHistory()).single;
    expect((await repo.loadMediaItems()).single.video!.coverTimestampMs, 12345);
    expect(
      (await repo.loadPublishSnapshot(run.id))!.media.single.coverTimestampMs,
      12345,
    );
    expect(post.snapshot.media.single.coverTimestampMs, 12345);
  });

  test('failed keyframe extraction blocks both waiting snapshots', () async {
    final client = _Video();
    final vm = await _workspace(client);
    await _import(vm);
    _telegramOnly(vm);
    final gate = client.editGate = Completer<void>();
    final edit = vm.refreshVideoKeyframes(vm.activeVideo!.id);
    final schedule = expectLater(
      vm.scheduleController.scheduleGroup(
        group: vm.activeGroup,
        scheduledAtLocal: DateTime.now().add(const Duration(hours: 1)),
      ),
      throwsA(ScheduleError.videoEditFailed),
    );
    final publish = vm.publishActiveGroup(delay: Duration.zero);
    gate.completeError(StateError('extraction failed'));
    await edit;
    await schedule;
    await publish;
    expect(vm.latestNotice!.kind, StudioNoticeKind.videoEditFailed);
    expect(vm.scheduleController.posts, isEmpty);
    expect(vm.historyController.runs, isEmpty);
    expect(vm.activeWorkBusy, isFalse);
  });

  test(
    'pending edits exclude installation and installation excludes new edits',
    () async {
      final client = _Video();
      final vm = await _workspace(client);
      await _import(vm);
      final id = vm.activeVideo!.id;
      final gate = client.editGate = Completer<void>();
      final edit = vm.setVideoCoverTimestamp(id, 500);
      expect(vm.activeWorkBusy, isTrue);
      await expectLater(
        vm.prepareForUpdate(),
        throwsA(
          isA<AppUpdateFailure>().having(
            (e) => e.code,
            'code',
            AppUpdateCode.activeWorkBusy,
          ),
        ),
      );
      gate.complete();
      await edit;
      expect(vm.activeWorkBusy, isFalse);
      await vm.prepareForUpdate();
      expect(vm.applyingUpdate, isTrue);
      await vm.setVideoCoverTimestamp(id, 700);
      await vm.refreshVideoKeyframes(id);
      expect(client.covers, [500]);
      expect(client.refreshes, 0);
      expect(vm.activeVideo!.video!.coverTimestampMs, 500);
      await vm.resumeAfterUpdateFailure();
      await vm.refreshVideoKeyframes(id);
      expect(client.refreshes, 1);
    },
  );

  testWidgets('video metadata switch preserves the photo import default', (
    tester,
  ) async {
    final repo = SqliteWorkspaceRepository.inMemory();
    final vm = await _workspace(_Video(), repository: repo, media: _Media());
    vm.setNavigationPage(AppSection.settings);
    await mount(tester, viewModel: vm);
    await tap(tester, keyed('video_default_strip'));
    expect(vm.settings.videoExport.stripMetadata, isFalse);
    expect(vm.settings.defaultStripGps, isTrue);
    await _import(vm, [_clip.path, _poster]);
    await tester.pumpAndSettle();
    expect(
      vm.groups.singleWhere((g) => vm.videoOf(g) != null).stripGps,
      isFalse,
    );
    expect(
      vm.groups.singleWhere((g) => vm.videoOf(g) == null).stripGps,
      isTrue,
    );
    final saved = await repo.loadSettings();
    expect(saved.defaultStripGps, isTrue);
    expect(saved.videoExport.stripMetadata, isFalse);
  });

  testWidgets('inspector cancels old previews and rebinds to a shorter clip', (
    tester,
  ) async {
    final client = _Video();
    final vm = await _workspace(client);
    await _import(vm);
    final long = vm.activeGroup;
    client.duration = 4500;
    await _import(vm);
    final short = vm.activeGroup;
    await vm.setVideoCoverTimestamp(vm.activeVideo!.id, 1200);
    vm.selectGroup(long.id);
    await mount(tester, viewModel: vm);
    await tap(tester, keyed('video_inspector_open'));
    Slider slider() => tester.widget<Slider>(keyed('video_scrubber'));
    final gate = client.editGate = Completer<void>();
    slider().onChanged!(30000);
    await tester.pump(const Duration(milliseconds: 200));
    final oldToken = client.posterToken!;
    expect(client.covers.last, 30000);
    final oldApply = tester
        .widget<FilledButton>(keyed('video_apply_cover'))
        .onPressed!;
    vm.selectGroup(short.id);
    expect(oldToken.isCancelled, isTrue);
    oldApply();
    gate.complete();
    await tester.pumpAndSettle();
    expect(slider().max, 4500);
    expect(slider().value, 1200);
    expect(client.covers, [1200, 30000]);
    expect(vm.videoOf(long)!.video!.coverTimestampMs, 0);
    slider().onChanged!(3500);
    vm.selectGroup(long.id);
    await tester.pump(const Duration(milliseconds: 200));
    expect(slider().value, 0);
    expect(client.covers, [1200, 30000]);
    expect(tester.takeException(), isNull);
    await press(tester, LogicalKeyboardKey.escape);
  });

  for (final missing in [true, false]) {
    testWidgets(
      'invalid video metadata is distinct from file size (missing: $missing)',
      (tester) async {
        final repo = SqliteWorkspaceRepository.inMemory();
        await repo.replaceWorkspace(
          mediaItems: [
            MediaItem(
              id: 'clip',
              fileName: 'clip.mp4',
              sourcePath: _clip.path,
              kind: MediaKind.video,
              video: missing ? null : VideoMetadata(durationMs: 0),
              fileSizeBytes: 60 * 1024 * 1024,
            ),
          ],
          groups: [
            PostGroup(
              id: 'g',
              mediaIds: ['clip'],
              coverMediaId: 'clip',
              drafts: {
                for (final p in PlatformKind.values)
                  p: PlatformDraft(platform: p, enabled: true),
              },
            ),
          ],
        );
        final vm = await _workspace(_Video(), repository: repo, ai: _Ai());
        await mount(
          tester,
          viewModel: vm,
          locale: Locale(missing ? 'en' : 'ru'),
        );
        final l = tester.element(find.byType(UnifiedVideoCard)).l10n;
        expect(find.text(l.videoNoMetadata), findsOneWidget);
        expect(
          publishErrorMessage(l, 'video_metadata_invalid'),
          l.videoNoMetadata,
        );
        expect(find.text(l.videoTooLarge), findsNothing);
        expect(find.text(l.videoSizeHelp), findsNothing);
        expect(find.text(l.videoSkipTg), findsNothing);
        for (final p in PlatformKind.values) {
          expect(
            tester.widget<FpStatusBadge>(keyed('video_check_${p.name}')).tone,
            FpStatusTone.warning,
          );
        }
        expect(vm.hasBlockedVideoTarget(vm.activeGroup), isTrue);
        await vm.generateAiCaptions();
        expect(vm.aiErrorMessage, 'video_keyframes_missing');
      },
    );
  }

  testWidgets('Schedule fits on one line in the desktop rail', (tester) async {
    await mount(tester, size: const Size(900, 700));
    final label = find.descendant(
      of: find.byType(NavigationRail),
      matching: find.text('Schedule'),
    );
    final paragraph = tester.renderObject<RenderParagraph>(label);
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(
      paragraph.getBoxesForSelection(
        const TextSelection(baseOffset: 0, extentOffset: 8),
      ),
      hasLength(1),
    );
  });

  testWidgets(
    'desktop file drop imports all video extensions through the same scanner',
    (tester) async {
      final vm = await _workspace(_Video());
      await mount(tester, viewModel: vm);
      final files = [
        'a.mp4',
        'b.MOV',
        'c.webm',
        'd.mkv',
        'e.m4v',
        'b.MOV',
        '.hidden.mp4',
      ];
      await IOOverrides.runZoned(() async {
        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          'finepost/file_drop',
          const StandardMethodCodec().encodeMethodCall(
            MethodCall('importPaths', files),
          ),
          null,
        );
      }, fseGetType: (_, _) async => FileSystemEntityType.file);
      await tester.pumpAndSettle();
      expect(vm.groups, hasLength(5));
      expect(vm.groups.every((group) => vm.videoOf(group) != null), isTrue);
      await tap(tester, keyed('btn_import_photos'));
      expect(keyed('menu_import_video'), findsOneWidget);
      await press(tester, LogicalKeyboardKey.escape);
    },
  );

  testWidgets('video card, keyboard and modal guards, poster previews', (
    tester,
  ) async {
    final client = _Video();
    final vm = await _workspace(client);
    await _import(vm);
    await mount(tester, viewModel: vm);
    expect(client.checks, isEmpty);
    expect(find.byType(UnifiedVideoCard), findsOneWidget);
    expect(find.textContaining('1080×1920 · H.264 · AAC'), findsOneWidget);
    expect(find.textContaining('30 FPS'), findsOneWidget);
    expect(find.text('GPS stripped'), findsOneWidget);
    expect(find.text('0:42'), findsWidgets);
    expect(find.text('TG > 50 MB'), findsOneWidget);
    expect(keyed('ribbon_languages'), findsOneWidget);
    expect(keyed('ribbon_culling'), findsNothing);
    expect(keyed('crop_grid_toggle'), findsNothing);
    for (final p in PlatformKind.values) {
      expect(keyed('video_check_${p.name}'), findsOneWidget);
      vm.setPreviewChannel(p);
      await tester.pumpAndSettle();
      expect(keyed('video_preview_${p.name}'), findsOneWidget);
    }
    vm.setPreviewChannel(PlatformKind.instagram);
    await tester.pumpAndSettle();
    await tap(tester, keyed('video_inspector_open'));
    expect(find.byType(VideoInspectorDrawer), findsOneWidget);
    await press(tester, LogicalKeyboardKey.escape);
    expect(find.byType(VideoInspectorDrawer), findsNothing);
    await press(tester, LogicalKeyboardKey.keyV);
    expect(find.byType(VideoInspectorDrawer), findsOneWidget);
    await press(tester, LogicalKeyboardKey.keyV);
    expect(find.byType(VideoInspectorDrawer), findsNothing);
    vm.setPreviewChannel(PlatformKind.telegram);
    await tester.pumpAndSettle();
    await tap(tester, keyed('input_telegram_caption'));
    await press(tester, LogicalKeyboardKey.keyV);
    expect(find.byType(VideoInspectorDrawer), findsNothing);
    await press(tester, LogicalKeyboardKey.escape);
    await press(tester, LogicalKeyboardKey.question);
    await press(tester, LogicalKeyboardKey.keyV);
    expect(find.byType(VideoInspectorDrawer), findsNothing);
    await press(tester, LogicalKeyboardKey.escape);
  });

  testWidgets(
    'scrub, apply, refresh, Reels overlay and Telegram guard persist',
    (tester) async {
      final repo = SqliteWorkspaceRepository.inMemory();
      final client = _Video();
      final vm = await _workspace(client, repository: repo);
      await _import(vm);
      await mount(tester, viewModel: vm);
      await press(tester, LogicalKeyboardKey.keyV);
      expect(keyed('video_frame_1'), findsOneWidget);
      await tap(tester, keyed('video_scrubber'));
      await tap(tester, keyed('video_forward'));
      await tap(tester, keyed('video_apply_cover'));
      expect(client.covers.last, 22000);
      expect(find.text('00:22 / 00:42'), findsOneWidget);
      await tap(tester, keyed('video_refresh_frames'));
      expect(client.refreshes, 1);
      expect(keyed('video_frame_1'), findsNothing);
      await tap(tester, keyed('video_safe_zone'));
      expect(
        find.descendant(
          of: find.byType(PlatformPreviewStage),
          matching: keyed('reels_safe_zone'),
        ),
        findsOneWidget,
      );
      expect(vm.hasBlockedVideoTarget(vm.activeGroup), isTrue);
      await tap(tester, keyed('video_transcode'));
      expect(vm.hasBlockedVideoTarget(vm.activeGroup), isFalse);
      await vm.flushPersistence();
      final item = (await repo.loadMediaItems()).single;
      expect(item.video!.coverTimestampMs, 22000);
      expect(item.thumbnailPath, _frame);
      expect(item.video!.keyframePaths, [_frame]);
      expect(
        (await repo.loadSettings()).videoExport.autoTranscodeTelegramOver50Mb,
        isTrue,
      );
      await press(tester, LogicalKeyboardKey.escape);
    },
  );

  testWidgets(
    'Check tools and explicit hardware check use saved executable paths',
    (tester) async {
      final repo = SqliteWorkspaceRepository.inMemory();
      final client = _Video();
      final vm = await _workspace(client, repository: repo);
      vm.setNavigationPage(AppSection.settings);
      await mount(tester, viewModel: vm);
      expect(find.text('Video & FFmpeg'), findsOneWidget);
      expect(client.checks, isEmpty);
      expect(vm.settings.videoExport.enableHardwareEncoding, isFalse);
      expect(vm.settings.videoExport.autoTranscodeTelegramOver50Mb, isFalse);
      for (final tool in ['ffmpeg', 'ffprobe']) {
        final input = keyed('video_${tool}_path');
        await tap(tester, input);
        await tester.enterText(input, '/bin/$tool');
        await tester.pumpAndSettle();
      }
      await tap(tester, keyed('video_check_tools'));
      expect(client.checks, [false]);
      expect(find.textContaining('7.1'), findsWidgets);
      await tap(tester, keyed('video_hardware'));
      expect(client.checks, [false]);
      await tap(tester, keyed('video_detect_hardware'));
      expect(client.checks, [false, true]);
      expect(find.textContaining('VAAPI'), findsWidgets);
      await vm.flushPersistence();
      final saved = (await repo.loadSettings()).videoExport;
      expect(saved.enableHardwareEncoding, isTrue);
      expect(saved.ffmpegPath, '/bin/ffmpeg');
      expect(saved.ffprobePath, '/bin/ffprobe');
    },
  );

  testWidgets('1280×800 at 2x, reduced motion and Russian labels', (
    tester,
  ) async {
    final vm = await _workspace(_Video());
    await _import(vm);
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
    await tap(tester, keyed('video_inspector_open'));
    await tap(tester, keyed('video_safe_zone'));
    await tap(tester, keyed('video_transcode'));
    await press(tester, LogicalKeyboardKey.escape);
    vm.setNavigationPage(AppSection.settings);
    await tester.pumpAndSettle();
    await tester.ensureVisible(keyed('video_settings'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
