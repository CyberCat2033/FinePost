import 'dart:convert';
import 'dart:io';
import 'package:finepost_platforms/finepost_platforms.dart';
import 'package:test/test.dart';

import 'recording_exporter.dart';

void main() {
  const tg = PlatformKind.telegram;
  late HttpServer server;
  late Directory dir;
  late MediaItem clip;
  late RecordingVideoExporter video;
  late int status;
  final calls = <String>[], bodies = <String>[];

  setUp(() async {
    calls.clear();
    bodies.clear();
    status = 200;
    video = RecordingVideoExporter();
    dir = await Directory.systemTemp.createTemp('finepost_telegram_video_');
    final file = await File(
      '${dir.path}/clip.mp4',
    ).writeAsString('original-video');
    clip = MediaItem(
      id: 'v',
      sourcePath: file.path,
      fileName: 'clip.mp4',
      width: 720,
      height: 1280,
      kind: MediaKind.video,
      video: VideoMetadata(
        durationMs: 4000,
        videoCodec: 'h264',
        coverTimestampMs: 500,
      ),
    );
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      calls.add(request.uri.pathSegments.last);
      bodies.add(await latin1.decoder.bind(request).join());
      request.response.statusCode = status;
      request.response.write(
        jsonEncode({
          'ok': true,
          'result': calls.last == 'sendMediaGroup'
              ? [
                  {'message_id': 1},
                  {'message_id': 2},
                ]
              : {'message_id': 1},
        }),
      );
      await request.response.close();
    });
  });
  tearDown(() async {
    await server.close(force: true);
    await dir.delete(recursive: true);
    for (final path in [
      ...video.posters,
      ...video.requests.map((r) => r.outputPath),
    ]) {
      expect(File(path).existsSync(), false);
    }
  });

  Future<PlatformPublishResult> publish({
    bool auto = false,
    bool stripMetadata = true,
    bool? stripGps,
    bool withClient = true,
    MediaItem? photo,
  }) async {
    final items = [clip, ?photo];
    final client = TelegramPublisher(
      config: TelegramPublisherConfig(
        botToken: randomHexToken(16),
        channelId: '-1001',
      ),
      apiBase: Uri.parse('http://127.0.0.1:${server.port}'),
      mediaPreparer: PublishMediaPreparer(
        videoMediaClient: withClient ? video : null,
        videoExportSettingsProvider: () => VideoExportSettings(
          autoTranscodeTelegramOver50Mb: auto,
          stripMetadata: stripMetadata,
        ),
      ),
    );
    return client.publish(
      PublishJob(
        runId: 'run',
        group: PostGroup(
          id: 'g',
          mediaIds: items.map((i) => i.id).toList(),
          tgAttachOriginals: photo == null,
          stripGps: stripGps ?? photo == null,
          drafts: {tg: PlatformDraft(platform: tg, caption: 'Clip')},
        ),
        mediaItems: items,
        targets: {},
      ),
      CancelToken(),
    );
  }

  test(
    'sendVideo streams with dimensions, duration, thumbnail and no originals',
    () async {
      final result = await publish();
      expect(result.remotePostIds, ['1']);
      expect(result.commentStatus, CommentDeliveryStatus.notApplicable);
      expect(calls, ['sendVideo']);
      expect(clip.video!.hasGpsMetadata, isFalse);
      expect(video.requests.single.stripMetadata, isTrue);
      expect(video.requests.single.outputPath, isNot(clip.sourcePath));
      for (final field in [
        'video',
        'thumbnail',
        'caption',
        'supports_streaming',
        'duration',
        'width',
        'height',
      ]) {
        expect(bodies.single, contains('name="$field"'));
      }
      expect(bodies.single, contains('poster-500-320'));
      expect(bodies.single, contains('video/mp4'));
      expect(bodies.single, contains('converted'));
      expect(bodies.single, isNot(contains('original-video')));
    },
  );

  test(
    'mixed album preserves order and includes video streaming flags',
    () async {
      final file = await File('${dir.path}/photo.jpg').writeAsString('image');
      final result = await publish(
        photo: MediaItem(id: 'p', sourcePath: file.path, fileName: 'photo.jpg'),
      );
      expect(result.remotePostIds, ['1', '2']);
      expect(calls, ['sendMediaGroup']);
      expect(video.requests.single.stripMetadata, isTrue);
      expect(bodies.single, isNot(contains('original-video')));
      expect(bodies.single, contains('"type":"video"'));
      expect(bodies.single, contains('"supports_streaming":true'));
      expect(bodies.single, contains('"type":"photo"'));
    },
  );

  test(
    'sendVideo server failure cannot be retried as a definitive rejection',
    () async {
      status = 502;
      final result = await publish();
      expect(calls, ['sendVideo']);
      expect(result.errorCode, 'outcome_unknown');
      expect(result.remotePostIds, isEmpty);
    },
  );

  test('explicit GPS removal wins over disabled video default', () async {
    final result = await publish(stripMetadata: false);
    expect(result.remotePostIds, ['1']);
    expect(video.requests.single.stripMetadata, isTrue);
    expect(bodies.single, isNot(contains('original-video')));
  });

  test('raw MP4 is allowed only with both privacy flags off', () async {
    final result = await publish(
      stripGps: false,
      stripMetadata: false,
      withClient: false,
    );
    expect(result.remotePostIds, ['1']);
    expect(bodies.single, contains('original-video'));
  });

  test('missing encoder or unverified metadata removal blocks HTTP', () async {
    expect(
      (await publish(withClient: false)).errorCode,
      'video_encoder_unavailable',
    );
    video.failStrip = true;
    expect((await publish()).errorCode, 'gps_strip_failed');
    expect(calls, isEmpty);
  });

  test(
    'invalid duration takes precedence over the Telegram file limit',
    () async {
      for (final metadata in [null, VideoMetadata(durationMs: 0)]) {
        clip = clip.copyWith(
          video: metadata,
          fileSizeBytes: PlatformRules.telegramMaxFileBytes + 1,
        );
        expect((await publish()).errorCode, 'video_metadata_invalid');
      }
      expect(calls, isEmpty);
      expect(video.requests, isEmpty);
    },
  );

  test('live file size blocks uploads above 50 MiB before encoding', () async {
    final handle = await File(clip.sourcePath).open(mode: FileMode.write);
    await handle.truncate(PlatformRules.telegramMaxFileBytes + 1);
    await handle.close();
    expect((await publish()).errorCode, 'telegram_video_too_large');
    expect(calls, isEmpty);
    expect(video.requests, isEmpty);
  });

  for (final tooLarge in [false, true]) {
    test(
      'opt-in transcode checks actual bytes (still oversized $tooLarge)',
      () async {
        video.failSize = tooLarge;
        clip = clip.copyWith(
          fileSizeBytes: PlatformRules.telegramMaxFileBytes + 1,
        );
        final result = await publish(auto: true);
        expect(
          video.requests.single.targetMaxBytes,
          PlatformRules.telegramMaxFileBytes,
        );
        expect(video.requests.single.allowHardwareEncoding, false);
        if (tooLarge) {
          expect(result.errorCode, 'telegram_video_too_large');
          expect(calls, isEmpty);
        } else {
          expect(result.remotePostIds, ['1']);
          expect(bodies.single, contains('converted'));
        }
      },
    );
  }

  test('GPS requires stripped transcode before upload', () async {
    clip = clip.copyWith(video: clip.video!.copyWith(hasGpsMetadata: true));
    final result = await publish();
    expect(result.remotePostIds, ['1']);
    expect(video.requests.single.stripMetadata, true);
    expect(bodies.single, isNot(contains('original-video')));
  });
}
