import 'dart:convert';

import 'package:finepost_domain/finepost_domain.dart';
import 'package:test/test.dart';

MediaItem clip({
  String name = 'clip.mp4',
  int durationMs = 5000,
  int bytes = 1000,
  String? poster = 'poster.jpg',
}) => MediaItem(
  id: name,
  fileName: name,
  sourcePath: '/media/$name',
  kind: MediaKind.video,
  video: VideoMetadata(durationMs: durationMs),
  fileSizeBytes: bytes,
  thumbnailPath: poster,
);

void main() {
  const tg = PlatformKind.telegram;
  const ig = PlatformKind.instagram;
  const pin = PlatformKind.pinterest;
  final photo = MediaItem(id: 'a', sourcePath: '/a.jpg', fileName: 'a.jpg');

  test(
    'legacy items and probes default to photo, independently of metadata',
    () {
      expect(MediaKind.photo.wireName, 'photo');
      expect(MediaKind.video.wireName, 'video');
      expect(photo.isPhoto, isTrue);
      expect(photo.video, isNull);
      final probe = MediaProbeResult(
        sourcePath: photo.sourcePath,
        fileName: photo.fileName,
      );
      expect(probe.kind, MediaKind.photo);
      expect(probe.video, isNull);
      final video = photo.copyWith(kind: MediaKind.video, video: clip().video);
      expect(video.isPhoto, isFalse);
      expect(video.isVideo, isTrue);
      expect(video.copyWith(), video);
      final unknown = video.copyWith(video: null);
      expect(unknown, isNot(video));
      expect(unknown, isNot(photo));
      expect(unknown.copyWith(kind: MediaKind.photo), photo);
    },
  );

  test('quarter turns swap dimensions and normalize wrapped rotations', () {
    for (final (raw, degrees) in [
      (0, 0),
      (450, 90),
      (-180, 180),
      (-90, 270),
      (13, 0),
    ]) {
      final metadata = VideoMetadata(durationMs: 0, rotationDegrees: raw);
      final swapped = degrees == 90 || degrees == 270;
      expect(metadata.rotationDegrees, degrees);
      expect(metadata.effectiveWidth(1920, 1080), swapped ? 1080 : 1920);
      expect(metadata.effectiveHeight(1920, 1080), swapped ? 1920 : 1080);
      expect(
        metadata.effectiveAspectRatio(1920, 1080),
        swapped ? 9 / 16 : 16 / 9,
      );
      expect(metadata.isVertical9x16(1920, 1080), swapped);
      expect(metadata.isVertical9x16(720, 1280), !swapped);
      expect(metadata.isVertical9x16(1080, 1350), isFalse);
      expect(metadata.effectiveAspectRatio(0, 1080), isNull);
      expect(metadata.effectiveAspectRatio(1920, -1), isNull);
      expect(metadata.isVertical9x16(0, 0), isFalse);
    }
  });

  test('duration is nonnegative and cover follows changes to duration', () {
    expect(() => VideoMetadata(durationMs: -1), throwsRangeError);
    final metadata = VideoMetadata(durationMs: 1200, coverTimestampMs: 1600);
    expect(metadata.duration, const Duration(milliseconds: 1200));
    expect(metadata.coverTimestampMs, 1200);
    expect(metadata.copyWith(durationMs: 400).coverTimestampMs, 400);
    expect(metadata.copyWith(coverTimestampMs: -5).coverTimestampMs, 0);
    expect(metadata.copyWith(durationMs: 0).coverTimestampMs, 0);
    expect(
      VideoMetadata.fromJson({'durationMs': 1200}),
      VideoMetadata(durationMs: 1200),
    );
  });

  test(
    'metadata normalizes codecs, owns keyframes and round-trips by value',
    () {
      final paths = ['a.jpg', 'b.jpg'];
      final metadata = VideoMetadata(
        durationMs: 9000,
        fps: 29.97,
        videoCodec: ' HEVC ',
        audioCodec: 'AAC',
        bitrateBps: 5000000,
        rotationDegrees: -90,
        hasAudio: true,
        coverTimestampMs: 4000,
        keyframePaths: paths,
        hasGpsMetadata: true,
      );
      paths.clear();
      expect(metadata.keyframePaths, ['a.jpg', 'b.jpg']);
      expect(metadata.keyframePaths.clear, throwsUnsupportedError);
      expect(metadata.videoCodec, 'hevc');
      expect(metadata.audioCodec, 'aac');
      final decoded = VideoMetadata.fromJson(
        jsonDecode(jsonEncode(metadata)) as Map<String, Object?>,
      );
      expect(decoded, metadata);
      expect(decoded.hashCode, metadata.hashCode);
      expect(
        decoded.copyWith(keyframePaths: ['b.jpg', 'a.jpg']),
        isNot(metadata),
      );
      expect(
        decoded.copyWith(
          audioCodec: null,
          videoCodec: null,
          bitrateBps: null,
          fps: null,
          hasAudio: false,
          keyframePaths: [],
          hasGpsMetadata: false,
          rotationDegrees: 0,
          coverTimestampMs: 0,
        ),
        VideoMetadata(durationMs: 9000),
      );
    },
  );

  test('legacy video settings strip metadata and JSON preserves overrides', () {
    const defaults = VideoExportSettings();
    expect(const AppSettings().videoExport, defaults);
    expect(VideoExportSettings.fromJson({}), defaults);
    expect(defaults.stripMetadata, isTrue);
    expect(defaults.copyWith(stripMetadata: false), isNot(defaults));
    expect(defaults.enableHardwareEncoding, isFalse);
    expect(defaults.autoTranscodeTelegramOver50Mb, isFalse);
    expect(defaults.ffmpegPath, isNull);
    expect(defaults.ffprobePath, isNull);
    expect(defaults.maxExportWidth, 1080);
    expect(defaults.maxExportHeight, 1920);
    final custom = defaults.copyWith(
      ffmpegPath: '/bin/ffmpeg',
      ffprobePath: '/bin/ffprobe',
      stripMetadata: false,
      enableHardwareEncoding: true,
      autoTranscodeTelegramOver50Mb: true,
      maxExportWidth: 720,
      maxExportHeight: 1280,
    );
    final decoded = VideoExportSettings.fromJson(custom.toJson());
    expect(decoded.stripMetadata, isFalse);
    expect(decoded, custom);
    expect(decoded.hashCode, custom.hashCode);
    expect(
      const AppSettings().copyWith(videoExport: custom),
      isNot(const AppSettings()),
    );
    expect(decoded.copyWith(ffmpegPath: null).ffmpegPath, isNull);
    expect(decoded.copyWith(ffprobePath: null).ffprobePath, isNull);
    expect(decoded.copyWith(), decoded);
  });

  test(
    'no hardware probing results by default, exports are private and CPU-first',
    () {
      const tools = VideoToolStatus(
        ffmpegAvailable: true,
        ffprobeAvailable: true,
      );
      expect(tools.availableHardwareEncoders, isEmpty);
      const request = VideoTranscodeRequest(
        sourcePath: 'in',
        outputPath: 'out',
        targetPlatform: tg,
      );
      expect(request.stripMetadata, isTrue);
      expect(request.allowHardwareEncoding, isFalse);
      expect(request.targetMaxBytes, isNull);
      expect(request.keepAudio, isTrue);
      expect((request.maxWidth, request.maxHeight), (1080, 1920));
      const result = VideoTranscodeResult(
        outputPath: 'out',
        width: 720,
        height: 1280,
        durationMs: 1000,
        fileSizeBytes: 123,
        videoCodec: 'h264',
        metadataStripped: true,
      );
      expect(result.usedEncoder, VideoHardwareEncoder.cpu);
    },
  );

  for (final platform in PlatformKind.values) {
    test(
      '${platform.name} rejects missing or zero duration before size and range checks',
      () {
        final invalid = clip(
          durationMs: 0,
          bytes: PlatformRules.telegramMaxFileBytes + 1,
        );
        for (final item in [invalid, invalid.copyWith(video: null)]) {
          final result = PlatformRules.validateVideo(
            platform,
            [item],
            videoExport: const VideoExportSettings(
              autoTranscodeTelegramOver50Mb: true,
            ),
          );
          expect(result.issues, {VideoIssue.missingMetadata});
          expect(result.isEligible, isFalse);
          expect(result.requiresTranscode, isFalse);
        }
      },
    );
  }

  test('Telegram flags oversized videos even with opt-in transcoding', () {
    const limit = 50 * 1024 * 1024;
    expect(PlatformRules.telegramMaxFileBytes, limit);
    final exact = clip(bytes: limit);
    final large = clip(bytes: limit + 1);
    final items = [photo, exact, large];
    expect(PlatformRules.findOversizedTelegramOriginals(items), [large]);
    expect(PlatformRules.validateVideo(tg, [exact]).issues, isEmpty);
    final blocked = PlatformRules.validateVideo(tg, items);
    expect(blocked.issues, {VideoIssue.telegramOver50MiB});
    expect(blocked.requiresTranscode, isFalse);
    expect(blocked.isEligible, isFalse);
    const prefs = VideoExportSettings(autoTranscodeTelegramOver50Mb: true);
    final allowed = PlatformRules.validateVideo(tg, items, videoExport: prefs);
    expect(allowed.issues, blocked.issues);
    expect(allowed.requiresTranscode, isTrue);
    expect(allowed.isEligible, isTrue);
    expect(
      PlatformRules.validateVideo(tg, [
        exact,
      ], videoExport: prefs).requiresTranscode,
      isFalse,
    );
    expect(
      PlatformRules.isPlatformEligible(tg, hasMedia: true, mediaItems: items),
      isFalse,
    );
    expect(
      PlatformRules.isPlatformEligible(
        tg,
        hasMedia: true,
        mediaItems: items,
        videoExport: prefs,
      ),
      isTrue,
    );
  });

  for (final (platform, minMs) in [(ig, 3000), (pin, 4000)]) {
    test(
      '${platform.name} accepts one video within inclusive duration limits',
      () {
        VideoValidation validate(int ms) =>
            PlatformRules.validateVideo(platform, [clip(durationMs: ms)]);
        expect(validate(minMs - 1).issues, {VideoIssue.tooShort});
        expect(validate(minMs).isEligible, isTrue);
        expect(validate(900000).isEligible, isTrue);
        expect(validate(900001).issues, {VideoIssue.tooLong});
        expect(
          PlatformRules.validateVideo(platform, [
            clip().copyWith(video: null),
          ]).issues,
          {VideoIssue.missingMetadata},
        );
        for (final other in [photo, clip(name: 'other.mov')]) {
          final items = [other, clip()];
          expect(PlatformRules.validateVideo(platform, items).issues, {
            VideoIssue.singleVideoRequired,
          });
          expect(
            PlatformRules.isPlatformEligible(
              platform,
              hasMedia: true,
              mediaItems: items,
            ),
            isFalse,
          );
        }
      },
    );
  }

  test('Reels need MP4/MOV and Pins need an extracted poster', () {
    for (final name in ['a.MOV', 'b.Mp4']) {
      expect(
        PlatformRules.validateVideo(ig, [
          clip(name: name, poster: null),
        ]).isEligible,
        isTrue,
      );
    }
    expect(PlatformRules.validateVideo(ig, [clip(name: 'a.mp4.webm')]).issues, {
      VideoIssue.unsupportedReelFormat,
    });
    for (final poster in [null, ' ']) {
      expect(PlatformRules.validateVideo(pin, [clip(poster: poster)]).issues, {
        VideoIssue.missingPoster,
      });
    }
  });

  test('photo and text rules are unchanged with explicit media', () {
    for (final platform in PlatformKind.values) {
      expect(
        PlatformRules.isPlatformEligible(
          platform,
          hasMedia: false,
          mediaItems: [],
        ),
        platform == tg,
      );
      expect(
        PlatformRules.isPlatformEligible(
          platform,
          hasMedia: true,
          mediaItems: [photo],
        ),
        isTrue,
      );
    }
  });

  test('videos never compete as keepers or receive stale photo culls', () {
    const hash = '0011223344556677';
    final keeper = photo.copyWith(sharpnessScore: 60, pHash: hash);
    final video = clip().copyWith(sharpnessScore: 1, pHash: hash);
    final duplicate = keeper.copyWith(id: 'b', sharpnessScore: 20);
    final mixed = [
      keeper,
      video,
      duplicate,
      video.copyWith(id: 'sharp', sharpnessScore: 100),
    ];
    final analysis = BurstCuller.analyze(mixed);
    expect(analysis.blurryIds, {'b'});
    expect(analysis.recommendedCullIds, {'b'});
    expect(analysis.clusters.single.mediaIds, ['a', 'b']);
    expect(BurstCuller.applyRecommendations(mixed, analysis)[1], same(video));
    final stale = BurstCuller.analyze([
      keeper,
      video.copyWith(kind: MediaKind.photo),
    ]);
    expect(
      BurstCuller.applyRecommendations([keeper, video], stale).last,
      same(video),
    );
    expect(BurstCuller.analyze([video]).blurryIds, isEmpty);
  });

  test(
    'retry preserves intermediate upload and destination without confirming a post',
    () {
      final now = DateTime.utc(2026);
      final group = PostGroup(
        id: 'g',
        mediaIds: ['v'],
        drafts: {ig: PlatformDraft(platform: ig, enabled: true)},
      );
      final target = PublishTargetState(
        platform: ig,
        destinationId: 'account',
        status: PublishTargetStatus.failed,
        intermediateUploadId: 'container',
        updatedAt: now,
      );
      expect(target.copyWith(intermediateUploadId: null), isNot(target));
      expect(
        target.copyWith(intermediateUploadId: 'changed').intermediateUploadId,
        'changed',
      );
      final run = PublishRun(
        id: 'r',
        groupId: 'g',
        createdAt: now,
        targets: {ig: target},
      );
      final retry = PublishStateMachine.planRetryFailed(run, group, now: now);
      final queued = retry.targets[ig]!;
      expect(queued.status, PublishTargetStatus.queued);
      expect(queued.intermediateUploadId, 'container');
      expect(queued.destinationId, 'account');
      expect(queued.remotePostId, isNull);
      expect(queued.remotePostIds, isEmpty);
      expect(queued.effectiveRemotePostIds, isEmpty);
      final published = PublishStateMachine.applyTargetTransition(
        retry,
        queued.copyWith(
          status: PublishTargetStatus.published,
          remotePostId: 'post',
        ),
        now: now,
      ).targets[ig]!;
      expect(published.intermediateUploadId, isNull);
      expect(published.effectiveRemotePostIds, ['post']);
    },
  );

  test(
    'snapshot retains full video metadata and writes legacy timing fields',
    () {
      final metadata = VideoMetadata(
        durationMs: 5200,
        coverTimestampMs: 650,
        rotationDegrees: 90,
        videoCodec: 'h264',
        audioCodec: 'aac',
        fps: 23.976,
        hasAudio: true,
        hasGpsMetadata: true,
        bitrateBps: 2500000,
        keyframePaths: ['frame.jpg'],
      );
      final frame = PublishedMediaSnapshot(
        mediaId: 'v',
        fileName: 'v.mov',
        sourcePath: '/v.mov',
        kind: MediaKind.video,
        video: metadata,
      );
      final json = jsonDecode(jsonEncode(frame)) as Map<String, Object?>;
      expect(json['video'], metadata.toJson());
      expect(json['durationMs'], 5200);
      expect(json['coverTimestampMs'], 650);
      final restored = PublishedMediaSnapshot.fromJson(json);
      expect(restored.video, metadata);
      expect(restored, frame);
      expect(restored.hashCode, frame.hashCode);
      final legacy = PublishedMediaSnapshot.fromJson(json..remove('video'));
      expect(legacy, isNot(frame));
      expect(legacy.video, isNull);
      expect(legacy.durationMs, 5200);
      expect(legacy.coverTimestampMs, 650);
      expect(legacy.toJson(), json);
    },
  );

  test(
    'published frames round-trip and missing video fields describe legacy photos',
    () {
      const frame = PublishedMediaFrame(
        mediaId: 'v',
        fileName: 'v.mov',
        sourcePath: '/v.mov',
        kind: MediaKind.video,
        durationMs: 5200,
        coverTimestampMs: 50,
      );
      expect(frame.toJson()['kind'], 'video');
      expect(PublishedMediaFrame.fromJson(frame.toJson()), frame);
      final snapshot = PublishedPostSnapshot(
        runId: 'r',
        capturedAt: DateTime.utc(2026),
        media: [frame],
      );
      expect(PublishedPostSnapshot.fromJson(snapshot.toJson()), snapshot);
      for (final key in ['durationMs', 'coverTimestampMs', 'kind']) {
        expect(
          PublishedMediaFrame.fromJson(frame.toJson()..remove(key)),
          isNot(frame),
        );
      }
      final legacy = PublishedMediaFrame.fromJson(
        frame.toJson()
          ..remove('kind')
          ..remove('durationMs')
          ..remove('coverTimestampMs'),
      );
      expect(legacy.kind, MediaKind.photo);
      expect(legacy.durationMs, isNull);
      expect(legacy.coverTimestampMs, isNull);
    },
  );
}
