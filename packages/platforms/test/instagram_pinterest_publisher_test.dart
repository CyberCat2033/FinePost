import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:finepost_domain/finepost_domain.dart';
import 'package:finepost_platforms/src/instagram_publisher.dart';
import 'package:finepost_platforms/src/media_preparer.dart';
import 'package:finepost_platforms/src/pinterest_publisher.dart';
import 'package:finepost_platforms/src/platform_http.dart';
import 'package:test/test.dart';

import 'recording_exporter.dart';

final _now = DateTime.utc(2026, 12, 26);
final _access = randomHexToken(16);
final _refresh = randomHexToken(16);
final _secret = randomHexToken(16);
final _newAccess = randomHexToken(16);
final _rotated = randomHexToken(16);
final _basic = base64Encode(utf8.encode('app:$_secret'));
final _echo = '$_access $_refresh $_secret $_basic $_newAccess $_rotated';

List<int> _fakeJpeg(String label) => <int>[0xFF, 0xD8, ...utf8.encode(label)];

void _expectSafe(Object? value) {
  for (final secret in _echo.split(' ')) {
    expect(
      '$value'.contains(secret),
      isFalse,
      reason: 'Credential in public result',
    );
  }
}

final class _Request {
  _Request(HttpRequest request, this.body)
    : uri = request.uri,
      method = request.method,
      auth = request.headers.value(HttpHeaders.authorizationHeader);
  final Uri uri;
  final String method;
  final String? auth;
  final String body;

  String get route => '$method ${uri.path}';
  Map<String, String> get form => Uri.splitQueryString(body);
  JsonMap get json => jsonDecode(body) as JsonMap;
  JsonMap get source => json['media_source']! as JsonMap;
  void expectBearer(String token) => expect(auth == 'Bearer $token', isTrue);
}

final class _Staging implements MediaStagingProvider {
  _Staging(this.events);

  final List<String> events;
  @override
  StagingProviderKind kind = StagingProviderKind.cloudflareR2;
  final staged = <StagedMediaHandle>[];
  final deleted = <StagedMediaHandle>[];
  final paths = <String>[];
  int? failAt;
  bool failCleanup = false;
  Completer<void>? deleting;
  Completer<void>? allowDelete;
  int disposals = 0;

  @override
  Future<StagedMediaHandle> stageFile(
    String path,
    CancelToken cancelToken,
  ) async {
    paths.add(path);
    events.add('stage${paths.length}');
    if (!await File(path).exists()) throw StateError('Missing prepared file');
    if (paths.length == failAt) {
      throw PlatformHttpException(PlatformHttpErrorCode.unreachable, _echo);
    }
    final handle = StagedMediaHandle(
      publicUrl: Uri.parse('https://staging.invalid/${paths.length}.jpg'),
      cleanupKey: 'key${paths.length}',
    );
    staged.add(handle);
    return handle;
  }

  @override
  Future<void> deleteStaged(StagedMediaHandle handle) async {
    events.add('delete');
    deleting?.complete();
    await allowDelete?.future;
    deleted.add(handle);
    if (failCleanup) throw StateError(_echo);
  }

  @override
  Future<void> dispose() async {
    events.add('dispose');
    disposals++;
    if (failCleanup) throw StateError(_echo);
  }

  void expectClean(int count) {
    expect(staged, hasLength(count));
    expect(deleted, staged);
    expect(disposals, 1);
    expect(paths.any((path) => File(path).existsSync()), isFalse);
  }
}

PublishJob _job({
  int count = 1,
  int culled = 0,
  WatermarkConfig? watermark,
  bool all = false,
  String? cover,
  String? accountId,
  String board = 'board',
  String title = '  Coast  ',
  String caption = ' Sea ',
  List<String> hashtags = const ['#blue', '#waves'],
}) {
  final photos = [
    for (var i = 1; i <= count; i++)
      MediaItem(
        id: '$i',
        isCulled: i <= culled,
        sourcePath: 'missing/$i.jpg',
        fileName: '$i.jpg',
        artAssetPath: '$i.jpg',
      ),
  ];
  final group = PostGroup(
    id: 'group',
    coverMediaId: cover,
    watermarkOverride: watermark,
    mediaIds: photos.map((photo) => photo.id).toList(),
    stripGps: false,
    drafts: {
      for (final kind in [PlatformKind.instagram, PlatformKind.pinterest])
        kind: PlatformDraft(
          platform: kind,
          accountId: accountId,
          enabled: true,
          caption: caption,
          title: title,
          hashtags: hashtags,
          boardId: board,
          pinterestAllPhotos: all,
        ),
    },
  );
  return PublishJob(
    runId: 'run',
    group: group,
    mediaItems: photos,
    targets: const {},
  );
}

PinterestPublisherConfig _credentials({DateTime? expiry, String? access}) =>
    PinterestPublisherConfig(
      accessToken: access ?? _access,
      appId: 'app',
      appSecret: _secret,
      refreshToken: _refresh,
      tokenExpiresAt: expiry,
    );

void main() {
  late HttpServer server;
  late Uri base;
  late _Staging staging;
  late PublishMediaPreparer preparer;
  late CancelToken cancel;
  final events = <String>[];
  final calls = <_Request>[];
  final replies = <(int, Object)>[];
  final progress = <(PublishTargetStatus, String?)>[];
  void Function(_Request)? onRequest;
  Completer<HttpResponse>? holdResponse;

  void reply(JsonMap data, {int status = 200}) => replies.add((status, data));
  void loginProfile() => reply({'id': 'user'});
  void ready() => reply({'status_code': 'FINISHED'});
  void published() {
    reply({'id': 'post'});
    reply({'permalink': 'https://www.instagram.com/p/post/'});
  }

  final confirmations = <(String?, List<String>)>[];
  final tiers = <bool?>[];
  void report(
    PublishTargetStatus status, {
    String? detail,
    String? destinationId,
    String? remotePostId,
    bool? isSandbox,
    List<String>? remotePostIds,
    String? remoteUrl,
    CommentDeliveryStatus? commentStatus,
  }) {
    progress.add((status, detail));
    if (remotePostIds != null) {
      confirmations.add((destinationId, remotePostIds));
      tiers.add(isSandbox);
    }
  }

  setUp(() async {
    events.clear();
    calls.clear();
    replies.clear();
    progress.clear();
    confirmations.clear();
    tiers.clear();
    onRequest = null;
    holdResponse = null;
    cancel = CancelToken();
    staging = _Staging(events);
    preparer = PublishMediaPreparer(
      demoAssetLoader: (path) async {
        events.add('prepare $path');
        return _fakeJpeg(path);
      },
    );
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    base = Uri.parse('http://127.0.0.1:${server.port}');
    server.listen((request) async {
      final call = _Request(request, await utf8.decoder.bind(request).join());
      calls.add(call);
      events.add(call.route);
      onRequest?.call(call);
      if (holdResponse case final pending?) {
        holdResponse = null;
        pending.complete(request.response);
        return;
      }
      final (status, data) = replies.isEmpty
          ? (500, <String, Object?>{})
          : replies.removeAt(0);
      request.response
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..write(data is String ? data : jsonEncode(data));
      await request.response.close();
    });
  });
  tearDown(() async {
    await server.close(force: true);
    expect(
      replies,
      isEmpty,
      reason: 'Some expected HTTP requests were missing',
    );
  });

  const unified = InstagramAuthMode.facebookBusinessSystemUser;
  InstagramPublisher instagram({
    InstagramAuthMode mode = InstagramAuthMode.instagramLogin,
    String user = 'user',
    DateTime? expiry,
    InstagramTokenRefreshCallback? refreshed,
    Duration? timeout,
    Duration requestTimeout = PlatformHttpClient.defaultTimeout,
    Duration poll = Duration.zero,
    String? access,
  }) => InstagramPublisher(
    config: InstagramPublisherConfig(
      accessToken: access ?? _access,
      userId: user,
      authMode: mode,
      tokenExpiresAt: expiry,
    ),
    apiBase: base.resolve('/graph'),
    facebookApiBase: base.resolve('/v22.0'),
    refreshApiBase: base,
    stagingProviderFactory: () {
      events.add('staging factory');
      return staging;
    },
    mediaPreparer: preparer,
    pollInterval: poll,
    containerTimeout: timeout ?? const Duration(seconds: 3),
    requestTimeout: requestTimeout,
    clock: () => _now,
    onTokenRefreshed: refreshed,
  );

  PinterestPublisher pinterest({
    bool standard = false,
    bool stage = false,
    int limit = 1024,
    Duration uploadTimeout = PlatformHttpClient.defaultUploadTimeout,
    PinterestPublisherConfig? config,
    PinterestTokenRefreshCallback? refreshed,
  }) => PinterestPublisher(
    config:
        config ??
        PinterestPublisherConfig(
          accessToken: _access,
          standardAccess: standard,
        ),
    liveApiBase: base.resolve('/live/v5'),
    sandboxApiBase: base.resolve('/sandbox/v5'),
    stagingProviderFactory: stage ? () => staging : null,
    maxBase64Bytes: limit,
    uploadTimeout: uploadTimeout,
    pollInterval: Duration.zero,
    mediaPreparer: preparer,
    onTokenRefreshed: refreshed,
    clock: () => _now,
  );

  Future<PlatformPublishResult> publishTo(
    PlatformPublisher publisher,
    PublishJob job,
    String expected,
  ) async {
    final destinations = <String?>[];
    final result = await publisher.publish(
      job,
      CancelToken(),
      onProgress:
          (
            status, {
            detail,
            destinationId,
            remotePostId,
            remoteUrl,
            remotePostIds,
            isSandbox,
            commentStatus,
          }) {
            destinations.add(destinationId);
          },
    );
    expect(result.status, PublishTargetStatus.published);
    expect(result.destinationId, expected);
    expect(destinations, isNotEmpty);
    expect(destinations, everyElement(expected));
    return result;
  }

  Future<PublishJob> videoJob(
    PlatformKind kind, {
    String? previous,
    int duration = 5000,
    bool mixed = false,
  }) async {
    final dir = await Directory.systemTemp.createTemp('finepost_publish_');
    addTearDown(() => dir.delete(recursive: true));
    final file = await File(
      '${dir.path}/clip.mp4',
    ).writeAsString('VIDEO_CONTENT');
    final items = [
      MediaItem(
        id: 'v',
        sourcePath: file.path,
        fileName: 'clip.mp4',
        width: 720,
        height: 1280,
        thumbnailPath: 'cached.jpg',
        kind: MediaKind.video,
        video: VideoMetadata(
          durationMs: duration,
          coverTimestampMs: 750,
          videoCodec: 'h264',
          hasAudio: true,
          audioCodec: 'aac',
        ),
      ),
      if (mixed)
        MediaItem(id: 'photo', sourcePath: 'photo.jpg', fileName: 'photo.jpg'),
    ];
    return PublishJob(
      runId: 'run',
      group: PostGroup(
        id: 'g',
        mediaIds: items.map((e) => e.id).toList(),
        drafts: {
          kind: PlatformDraft(
            platform: kind,
            caption: 'Clip',
            boardId: 'board',
            enabled: true,
          ),
        },
      ),
      mediaItems: items,
      targets: {
        kind: PublishTargetState(
          platform: kind,
          status: PublishTargetStatus.queued,
          intermediateUploadId: previous,
          updatedAt: _now,
        ),
      },
    );
  }

  final checkpoints = <String?>[];
  void checkpoint(
    PublishTargetStatus status, {
    String? detail,
    String? destinationId,
    String? remotePostId,
    List<String>? remotePostIds,
    bool? isSandbox,
    String? remoteUrl,
    CommentDeliveryStatus? commentStatus,
    String? intermediateUploadId,
    bool clearIntermediateUploadId = false,
  }) {
    if (clearIntermediateUploadId) checkpoints.add(null);
    if (intermediateUploadId != null) {
      expect(remotePostId, isNull);
      expect(remotePostIds, isNull);
      checkpoints.add(intermediateUploadId);
    }
  }

  for (final kind in [PlatformKind.instagram, PlatformKind.pinterest]) {
    final ig = kind == PlatformKind.instagram;
    final route = ig
        ? 'POST /graph/user/media_publish'
        : 'POST /sandbox/v5/pins';
    for (final response in [
      ig ? 500 : 502,
      403,
      'missing ID',
      'malformed',
      'timeout',
    ]) {
      test('$route handles $response without silently resubmitting', () async {
        const timeout = Duration(milliseconds: 300);
        final PlatformPublisher adapter = ig
            ? instagram(requestTimeout: timeout)
            : pinterest(uploadTimeout: timeout);
        if (ig) {
          loginProfile();
          reply({'id': 'container'});
          ready();
        }
        switch (response) {
          case final int status:
            // A 5xx carrying an auth code must not trigger a replay.
            reply({
              'error': {'code': status == 403 ? 10 : 190},
            }, status: status);
          case 'malformed':
            replies.add((200, '{'));
          case 'timeout':
            onRequest = (r) {
              if (r.route == route) holdResponse = Completer<HttpResponse>();
            };
          default:
            reply({});
        }
        final job = _job();
        final initial = PublishRun(
          id: job.runId,
          groupId: job.group.id,
          createdAt: _now,
          targets: {
            kind: PublishTargetState(
              platform: kind,
              status: PublishTargetStatus.queued,
              updatedAt: _now,
            ),
          },
        );
        final result = await PublishEngine(publishers: {kind: adapter}).execute(
          run: initial,
          group: job.group,
          mediaItems: job.mediaItems,
          cancelToken: cancel,
        );
        final target = result.targets[kind]!;
        expect(calls.last.route, route);
        expect(calls.where((r) => r.route == route), hasLength(1));
        expect(target.effectiveRemotePostIds, isEmpty);
        expect(target.status, PublishTargetStatus.failed);
        final retry = PublishStateMachine.planRetryFailed(
          result,
          job.group,
          now: _now,
        );
        if (response == 403) {
          expect(
            target.errorCode,
            ig ? 'ig_permission_denied' : 'pin_http_403',
          );
          expect(retry.targets[kind]!.status, PublishTargetStatus.queued);
        } else {
          expect(target.isOutcomeUnknown, isTrue);
          expect(retry, same(result));
        }
        if (ig) staging.expectClean(1);
      });
    }
  }

  group('Video adapters', () {
    const ig = PlatformKind.instagram;
    const pin = PlatformKind.pinterest;
    setUp(() {
      checkpoints.clear();
      preparer = PublishMediaPreparer(
        videoMediaClient: RecordingVideoExporter(),
      );
    });

    void register(String id) => reply({
      'media_id': id,
      'upload_url': base.resolve('/upload').toString(),
      'upload_parameters': {'key': 'video'},
    });
    for (final kind in [ig, pin]) {
      test(
        '$kind rejects mixed posts and invalid duration before upload',
        () async {
          final PlatformPublisher publisher = kind == ig
              ? instagram()
              : pinterest();
          expect(
            (await publisher.publish(
              await videoJob(kind, duration: 0),
              cancel,
            )).errorCode,
            'video_metadata_invalid',
          );
          for (final job in [
            await videoJob(kind, mixed: true),
            await videoJob(kind, duration: 2999),
            await videoJob(kind, duration: 900001),
          ]) {
            final result = await publisher.publish(job, cancel);
            expect(result.status, PublishTargetStatus.failed);
          }
          expect(staging.staged, isEmpty);
          expect(calls, isEmpty);
        },
      );
    }
    for (final kind in [ig, pin]) {
      test(
        '$kind cannot turn missing confirmation into a successful post or automatic retry',
        () async {
          final job = await videoJob(kind);
          final PlatformPublisher adapter = kind == ig
              ? instagram()
              : pinterest();
          if (kind == ig) {
            loginProfile();
            reply({'id': 'upload'});
            ready();
          } else {
            register('upload');
            reply({});
            reply({'status': 'succeeded'});
          }
          reply({});
          final run = await PublishEngine(publishers: {kind: adapter}).execute(
            run: PublishStateMachine.planInitialRun(
              job.group,
              runId: 'run',
              now: _now,
            ),
            group: job.group,
            mediaItems: job.mediaItems,
            cancelToken: cancel,
          );
          final target = run.targets[kind]!;
          expect(target.isOutcomeUnknown, true);
          expect(target.intermediateUploadId, 'upload');
          expect(target.effectiveRemotePostIds, isEmpty);
          expect(
            PublishStateMachine.planRetryFailed(run, job.group, now: _now),
            same(run),
          );
        },
      );
    }
    test(
      'Reels checkpoints a container, publishes, and deletes staging',
      () async {
        loginProfile();
        reply({'id': 'reel'});
        reply({'status_code': 'IN_PROGRESS'});
        ready();
        published();
        final job = await videoJob(ig);
        final result = await instagram().publish(
          job,
          cancel,
          onProgress: checkpoint,
        );
        expect(result.remotePostIds, ['post']);
        expect(result.intermediateUploadId, isNull);
        expect(checkpoints, ['reel']);
        expect(staging.paths.single, isNot(job.mediaItems.single.sourcePath));
        staging.expectClean(1);
        expect(calls.first.route, 'GET /graph/me');
        final form = calls[1].form;
        expect(form, containsPair('media_type', 'REELS'));
        expect(form['thumb_offset'], '750');
        expect(form['caption'], 'Clip');
        expect(form['video_url'], staging.staged.single.publicUrl.toString());
        expect(calls[4].form['creation_id'], 'reel');
        expect(staging.deleted, staging.staged);
        expect(staging.disposals, 1);
      },
    );
    test(
      'Reels engine persists failed container and resumes without another staging',
      () async {
        final job = await videoJob(ig);
        final engine = PublishEngine(publishers: {ig: instagram()});
        final states = <PublishTargetState>[];
        Future<PublishRun> execute(PublishRun run) => engine.execute(
          run: run,
          group: job.group,
          mediaItems: job.mediaItems,
          cancelToken: cancel,
          onUpdate: (run) => states.add(run.targets[ig]!),
        );
        loginProfile();
        reply({'id': 'reel'});
        reply({}, status: 503);
        final failed = await execute(
          PublishStateMachine.planInitialRun(
            job.group,
            runId: 'run',
            now: _now,
          ),
        );
        expect(staging.deleted, staging.staged);
        expect(staging.disposals, 1);
        expect(failed.targets[ig]!.intermediateUploadId, 'reel');
        expect(failed.targets[ig]!.effectiveRemotePostIds, isEmpty);
        expect(
          states.any(
            (t) =>
                t.status.isInFlight &&
                t.intermediateUploadId == 'reel' &&
                t.effectiveRemotePostIds.isEmpty,
          ),
          true,
        );
        calls.clear();
        loginProfile();
        ready();
        published();
        final done = await execute(
          PublishStateMachine.planRetryFailed(failed, job.group, now: _now),
        );
        expect(done.targets[ig]!.remotePostIds, ['post']);
        expect(done.targets[ig]!.intermediateUploadId, isNull);
        expect(calls.map((r) => r.route), [
          'GET /graph/me',
          'GET /graph/reel',
          'POST /graph/user/media_publish',
          'GET /graph/post',
        ]);
        expect(staging.staged, hasLength(1));
      },
    );
    test(
      'expired Reels can be replaced, published containers cannot',
      () async {
        loginProfile();
        reply({'status_code': 'PUBLISHED'});
        final job = await videoJob(ig, previous: 'old');
        final unknown = await instagram().publish(job, cancel);
        expect(unknown.errorCode, 'outcome_unknown');
        expect(unknown.remotePostIds, isEmpty);
        expect(staging.staged, isEmpty);
        loginProfile();
        reply({'status_code': 'EXPIRED'});
        reply({'id': 'replacement'});
        reply({'status_code': 'ERROR'});
        final failed = await instagram().publish(
          job,
          cancel,
          onProgress: checkpoint,
        );
        expect(failed.intermediateUploadId, 'replacement');
        expect(staging.staged, hasLength(1));
        expect(staging.deleted, staging.staged);
      },
    );
    test(
      'Pinterest registers, uploads without bearer, polls, and creates a video Pin',
      () async {
        register('vid');
        reply({});
        reply({'status': 'registered'});
        reply({'status': 'processing'});
        reply({'status': 'succeeded'});
        reply({'id': 'pin1'});
        final result = await pinterest().publish(
          await videoJob(pin),
          cancel,
          onProgress: checkpoint,
        );
        expect(result.remotePostIds, ['pin1']);
        expect(checkpoints, ['vid']);
        expect(calls.map((c) => c.route), [
          'POST /sandbox/v5/media',
          'POST /upload',
          'GET /sandbox/v5/media/vid',
          'GET /sandbox/v5/media/vid',
          'GET /sandbox/v5/media/vid',
          'POST /sandbox/v5/pins',
        ]);
        expect(calls.first.json, {'media_type': 'video'});
        expect(calls[1].auth, isNull);
        expect(calls[1].body, contains('name="key"'));
        expect(calls[1].body, contains('converted'));
        expect(calls[1].body, isNot(contains('VIDEO_CONTENT')));
        expect(calls.last.source, {
          'source_type': 'video_id',
          'media_id': 'vid',
          'cover_image_key_frame_time': 750,
        });
      },
    );
    for (final processing in [true, false]) {
      test(
        'Pinterest resumes received media without uploading again (processing $processing)',
        () async {
          if (processing) reply({'status': 'processing'});
          reply({'status': 'succeeded'});
          reply({'id': 'pin2'});
          final job = await videoJob(pin, previous: 'vid');
          await File(job.mediaItems.first.sourcePath).delete();
          final result = await pinterest().publish(job, cancel);
          expect(result.remotePostIds, ['pin2']);
          expect(calls.map((c) => c.route), [
            if (processing) 'GET /sandbox/v5/media/vid',
            'GET /sandbox/v5/media/vid',
            'POST /sandbox/v5/pins',
          ]);
          expect(calls.last.source['media_id'], 'vid');
        },
      );
    }

    for (final stale in ['registered', 'failed', 'expired', '404']) {
      test(
        'Pinterest replaces a stale $stale checkpoint before posting',
        () async {
          reply({'status': stale}, status: stale == '404' ? 404 : 200);
          register('fresh');
          reply({});
          reply({'status': 'succeeded'});
          reply({'id': 'new-pin'});
          final result = await pinterest().publish(
            await videoJob(pin, previous: 'stale'),
            cancel,
            onProgress: checkpoint,
          );
          expect(checkpoints, [null, 'fresh']);
          expect(result.remotePostIds, ['new-pin']);
          expect(calls.map((c) => c.route), [
            'GET /sandbox/v5/media/stale',
            'POST /sandbox/v5/media',
            'POST /upload',
            'GET /sandbox/v5/media/fresh',
            'POST /sandbox/v5/pins',
          ]);
          expect(calls.last.source['media_id'], 'fresh');
        },
      );
    }

    for (final cancelled in [false, true]) {
      test(
        'Pinterest clears an incomplete upload and retries with a new ID (cancelled $cancelled)',
        () async {
          final job = await videoJob(pin);
          final engine = PublishEngine(publishers: {pin: pinterest()});
          final states = <PublishTargetState>[];
          Future<PublishRun> execute(PublishRun run) => engine.execute(
            run: run,
            group: job.group,
            mediaItems: job.mediaItems,
            cancelToken: cancel,
            onUpdate: (next) => states.add(next.targets[pin]!),
          );
          register('incomplete');
          reply({}, status: cancelled ? 200 : 503);
          if (cancelled) {
            onRequest = (r) {
              if (r.uri.path == '/upload') cancel.cancel();
            };
          }
          final first = await execute(
            PublishStateMachine.planInitialRun(
              job.group,
              runId: 'run',
              now: _now,
            ),
          );
          final failed = first.targets[pin]!;
          expect(
            failed.errorCode,
            cancelled ? 'cancelled' : 'pin_upload_failed',
          );
          expect(failed.intermediateUploadId, isNull);
          expect(
            states
                .where((s) => s.status.isInFlight)
                .map((s) => s.intermediateUploadId),
            containsAllInOrder(['incomplete', null]),
          );
          expect(calls.map((c) => c.route), [
            'POST /sandbox/v5/media',
            'POST /upload',
          ]);

          calls.clear();
          onRequest = null;
          cancel = CancelToken();
          register('fresh');
          reply({});
          reply({'status': 'succeeded'});
          reply({'id': 'new-pin'});
          final done = await execute(
            PublishStateMachine.planRetryFailed(first, job.group, now: _now),
          );
          expect(done.targets[pin]!.remotePostIds, ['new-pin']);
          expect(done.targets[pin]!.intermediateUploadId, isNull);
          expect(calls.map((c) => c.route), [
            'POST /sandbox/v5/media',
            'POST /upload',
            'GET /sandbox/v5/media/fresh',
            'POST /sandbox/v5/pins',
          ]);
          expect(calls.last.source['media_id'], 'fresh');
        },
      );
    }
    test(
      'Pinterest failed poll preserves upload separately from remote IDs',
      () async {
        reply({}, status: 500);
        final result = await pinterest().publish(
          await videoJob(pin, previous: 'vid'),
          cancel,
        );
        expect(result.remotePostIds, isEmpty);
        expect(result.intermediateUploadId, 'vid');
        expect(result.errorCode, 'pin_http_500');
        expect(calls, hasLength(1));
      },
    );
  });

  const mark = WatermarkConfig(mode: WatermarkMode.text, text: 'FP');

  test('Instagram stages only the active watermarked export', () async {
    final core = RecordingExporter();
    preparer = PublishMediaPreparer(
      mediaCore: core,
      demoAssetLoader: preparer.demoAssetLoader,
    );
    loginProfile();
    reply({'id': 'container'});
    ready();
    published();
    final result = await instagram().publish(
      _job(count: 11, culled: 10, watermark: mark),
      cancel,
    );
    expect(result.status, PublishTargetStatus.published);
    expect(events.where((e) => e.startsWith('prepare ')), ['prepare 11.jpg']);
    expect(core.requests.single.watermark, mark);
    expect(staging.paths.single, core.requests.single.outputPath);
    staging.expectClean(1);
  });

  for (final all in [false, true]) {
    test(
      'Pinterest skips the culled cover and uploads marked bytes (all: $all)',
      () async {
        final core = RecordingExporter();
        preparer = PublishMediaPreparer(
          mediaCore: core,
          demoAssetLoader: preparer.demoAssetLoader,
        );
        reply({'id': 'pin2'});
        if (all) reply({'id': 'pin3'});
        final result = await pinterest().publish(
          _job(count: 3, culled: 1, cover: '1', all: all, watermark: mark),
          cancel,
        );
        expect(result.status, PublishTargetStatus.published);
        expect(events.where((e) => e.startsWith('prepare ')), [
          'prepare 2.jpg',
          if (all) 'prepare 3.jpg',
        ]);
        expect(core.requests.map((r) => r.watermark), [mark, if (all) mark]);
        expect(
          calls.map((c) => c.source['data']),
          everyElement(base64Encode(utf8.encode('export-2048'))),
        );
      },
    );
  }

  test(
    'all culled or invalid watermark stops before refresh, preparation and staging',
    () async {
      final core = RecordingExporter();
      preparer = PublishMediaPreparer(
        mediaCore: core,
        demoAssetLoader: preparer.demoAssetLoader,
      );
      for (final publisher in <PlatformPublisher>[
        instagram(expiry: _now),
        instagram(mode: unified, user: '42'),
        pinterest(config: _credentials(expiry: _now), stage: true, limit: 1),
      ]) {
        for (final job in [
          _job(culled: 1),
          _job(watermark: const WatermarkConfig(mode: WatermarkMode.text)),
          _job(
            watermark: const WatermarkConfig(
              mode: WatermarkMode.png,
              logoPath: '/private/missing.png',
            ),
          ),
        ]) {
          final result = await publisher.publish(job, cancel);
          expect(result.status, PublishTargetStatus.failed);
          expect(
            result.errorCode,
            job.mediaItems.isEmpty
                ? endsWith('_photo_required')
                : 'watermark_invalid',
          );
          expect(result.errorMessageSafe, isNot(contains('private')));
        }
      }
      expect(core.requests, isEmpty);
      expect(events, isEmpty);
      expect(calls, isEmpty);
      expect(staging.paths, isEmpty);
    },
  );

  test(
    'failed watermark export prevents Instagram account requests and staging',
    () async {
      final core = RecordingExporter(
        failure: const FormatException('private logo path'),
      );
      preparer = PublishMediaPreparer(
        mediaCore: core,
        demoAssetLoader: preparer.demoAssetLoader,
      );
      final result = await instagram(
        mode: unified,
        user: '42',
      ).publish(_job(watermark: mark), cancel);
      expect(result.status, PublishTargetStatus.failed);
      expect(result.errorMessageSafe, isNot(contains('private')));
      expect(core.requests.single.watermark, mark);
      expect(calls, isEmpty);
      expect(staging.paths, isEmpty);
      expect(
        File(core.requests.single.outputPath).parent.existsSync(),
        isFalse,
      );
    },
  );

  test('validation failures redact credentials in destination IDs', () async {
    final publishers = [
      instagram(user: 'user_$_access'),
      pinterest(
        config: PinterestPublisherConfig(
          accountId: 'user_$_secret',
          appSecret: _secret,
          accessToken: _access,
        ),
      ),
    ];
    for (final publisher in publishers) {
      final result = await publisher.publish(_job(count: 0), cancel);
      expect(result.status, PublishTargetStatus.failed);
      expect(result.destinationId, 'user_[REDACTED]');
    }
    expect(calls, isEmpty);
  });

  test(
    'identical credentials and generations stay isolated across accounts',
    () async {
      onRequest = (_) => reply({'access_token': randomHexToken(16)});
      final ig = instagram();
      final pin = pinterest();
      final results = await Future.wait([
        for (final id in ['one', 'two', 'one'])
          ig
              .refreshAccessToken(
                InstagramPublisherConfig(accountId: id, accessToken: _access),
              )
              .then((value) => value.accessToken),
        for (final id in ['one', 'two', 'one'])
          pin
              .refreshAccessToken(
                PinterestPublisherConfig(
                  accountId: id,
                  appId: 'app',
                  appSecret: _secret,
                  refreshToken: _refresh,
                ),
              )
              .then((value) => value.accessToken),
      ]);
      expect(calls, hasLength(4));
      expect(results.toSet(), hasLength(4));
      expect(results[0] == results[2], isTrue);
      expect(results[3] == results[5], isTrue);
    },
  );

  for (final kind in [PlatformKind.instagram, PlatformKind.pinterest]) {
    for (final cancelBoth in [false, true]) {
      test('$kind shared refresh cancellation (all: $cancelBoth)', () async {
        const timeout = Duration(seconds: 3);
        final ig = instagram();
        final pin = pinterest();
        Future<String> refresh(CancelToken token) async {
          if (kind == PlatformKind.instagram) {
            return (await ig.refreshAccessToken(
              InstagramPublisherConfig(accessToken: _access),
              cancelToken: token,
            )).accessToken;
          }
          return (await pin.refreshAccessToken(
            _credentials(),
            cancelToken: token,
          )).accessToken;
        }

        final cancelled = throwsA(
          predicate<Object>((error) => error.toString() == 'Publish cancelled'),
        );
        await expectLater(refresh(CancelToken()..cancel()), cancelled);
        final pending = holdResponse = Completer<HttpResponse>();
        final other = CancelToken();
        final first = refresh(cancel);
        final second = refresh(other);
        final response = await pending.future.timeout(timeout);
        final firstCancelled = expectLater(first, cancelled);
        cancel.cancel();
        await firstCancelled.timeout(timeout);

        if (cancelBoth) {
          // Observe the TCP disconnect while the server is still withholding a reply.
          final socket = await response.detachSocket(writeHeaders: false);
          addTearDown(socket.destroy);
          final disconnected = socket.drain<void>();
          final secondCancelled = expectLater(second, cancelled);
          other.cancel();
          await secondCancelled.timeout(timeout);
          await disconnected.timeout(timeout);
        } else {
          response.write(jsonEncode({'access_token': _newAccess}));
          await response.close();
          expect(await second.timeout(timeout) == _newAccess, isTrue);
        }
        expect(calls, hasLength(1));
        reply({'access_token': _access});
        expect(await refresh(CancelToken()) == _access, isTrue);
      });
    }
  }

  group('Instagram', () {
    test(
      'rejects a changed Instagram user or login mode before preparation',
      () async {
        const ig = PlatformKind.instagram;
        final job = _job();
        for (final (address, mode) in [
          ('other', null),
          (null, unified),
          ('user', unified),
        ]) {
          final result = await instagram().publish(
            PublishJob(
              runId: job.runId,
              group: job.group,
              mediaItems: job.mediaItems,
              targets: {
                ig: PublishTargetState(
                  platform: ig,
                  updatedAt: _now,
                  status: PublishTargetStatus.queued,
                  destinationAddress: address,
                  instagramAuthMode: mode,
                ),
              },
            ),
            cancel,
            onProgress: report,
          );
          expect(result.status, PublishTargetStatus.failed);
          expect(result.errorCode, 'ig_target_account_mismatch');
          _expectSafe(result.errorMessageSafe);
        }
        expect(progress, isEmpty);
        expect(events, isEmpty);
      },
    );
    test('both constructors reject untrusted Graph and refresh endpoints', () {
      final config = InstagramPublisherConfig(accessToken: _access);
      void reject({Uri? apiBase, Uri? facebookApiBase, Uri? refreshApiBase}) {
        expect(
          () => InstagramPublisher(
            config: config,
            stagingProviderFactory: () => staging,
            apiBase: apiBase,
            facebookApiBase: facebookApiBase,
            refreshApiBase: refreshApiBase,
          ),
          throwsArgumentError,
        );
        expect(
          () => InstagramPublisher.dynamic(
            configProvider: () => config,
            stagingProviderFactory: () => staging,
            apiBase: apiBase,
            facebookApiBase: facebookApiBase,
            refreshApiBase: refreshApiBase,
          ),
          throwsArgumentError,
        );
      }

      List<Uri> untrusted(String host) => [
        Uri.parse('https://example.invalid'),
        Uri.parse('http://$host'),
        Uri.parse('https://$host:8443'),
        Uri.parse('https://user@$host'),
      ];
      for (final uri in untrusted('graph.instagram.com')) {
        reject(apiBase: uri);
        reject(refreshApiBase: uri);
      }
      for (final uri in untrusted('graph.facebook.com')) {
        reject(facebookApiBase: uri);
      }
    });

    test('connection probes require credentials and never refresh', () async {
      final missing = await instagram(access: ' ').testConnection();
      expect(missing.ok, isFalse);
      expect(missing.messageSafe, 'Instagram · Enter an access token');
      expect(missing.metadata, {'code': 'ig_token_required'});
      reply({
        'error': {'code': 190, 'message': _echo},
      }, status: 401);
      final result = await instagram().testConnection();
      expect(result.ok, isFalse);
      expect(
        result.messageSafe,
        'Instagram · Instagram access token expired or revoked',
      );
      expect(result.metadata, {'code': 'ig_token_revoked'});
      expect(calls.single.route, 'GET /graph/me');
    });

    test(
      'Instagram Login blocks a different profile before staging or resuming Reels',
      () async {
        final publisher = instagram(user: '42');
        for (final job in [
          _job(),
          await videoJob(PlatformKind.instagram, previous: 'old'),
        ]) {
          reply({'id': '43', 'username': _echo});
          final result = await publisher.publish(
            job,
            cancel,
            onProgress: report,
          );
          expect(result.status, PublishTargetStatus.failed);
          expect(result.errorCode, 'ig_account_mismatch');
          _expectSafe(result.errorMessageSafe);
        }
        expect(events, List.filled(2, 'GET /graph/me'));
        expect(progress, isEmpty);
        expect(staging.paths, isEmpty);
      },
    );

    test(
      'Unified Login checks the explicit account and rejects a mismatch',
      () async {
        final publisher = instagram(mode: unified, user: ' 42 ');
        reply({'id': 42, 'username': 'name$_access'});
        final result = await publisher.testConnection();
        expect(result.ok, isTrue);
        expect(result.messageSafe, '@name[REDACTED] connected (Unified Login)');
        expect(result.metadata, {
          'instagramUserId': '42',
          'username': 'name[REDACTED]',
          'authMode': 'facebookBusinessSystemUser',
        });
        expect(calls.single.uri.queryParameters, {'fields': 'id,username'});
        calls.single.expectBearer(_access);

        reply({'id': '43', 'username': _echo});
        final mismatch = await publisher.testConnection();
        expect(mismatch.ok, isFalse);
        expect(
          mismatch.messageSafe,
          'Instagram · Instagram Account ID mismatch',
        );
        expect(mismatch.metadata, {'code': 'ig_account_mismatch'});

        reply({'id': '43', 'username': _echo});
        final publish = await publisher.publish(_job(), cancel);
        expect(publish.errorCode, 'ig_account_mismatch');
        expect(events, List.filled(3, 'GET /v22.0/42'));
        expect(staging.paths, isEmpty);
        expect(staging.disposals, 0);
      },
    );

    test(
      'Unified Login requires a valid ID before preparation or staging',
      () async {
        for (final user in [' ', '../bad', 'me', 'opaqueMarker123']) {
          final publisher = instagram(mode: unified, user: user);
          final probe = await publisher.testConnection();
          expect(probe.ok, isFalse);
          expect(probe.metadata, {'code': 'ig_account_id_required'});
          expect(
            probe.messageSafe,
            'Instagram · Enter an Instagram Account ID for Unified Login',
          );
          final result = await publisher.publish(_job(), cancel);
          expect(result.errorCode, 'ig_account_id_required');
        }
        expect(events, isEmpty);
        expect(staging.disposals, 0);
      },
    );

    test('Unified Login rejects explicit refresh locally', () async {
      final config = InstagramPublisherConfig(
        accessToken: _access,
        authMode: unified,
      );
      await expectLater(
        instagram(mode: unified).refreshAccessToken(config),
        throwsA(
          predicate<Object>(
            (e) =>
                e.toString() ==
                'Instagram token refresh is not supported for Unified Login',
          ),
        ),
      );
      expect(calls, isEmpty);
    });

    const revoked = (
      'ig_token_revoked',
      'Instagram access token expired or revoked',
    );
    const inaccessible = (
      'ig_account_not_accessible',
      'Instagram Account ID not found or not assigned to this token',
    );
    const denied = (
      'ig_permission_denied',
      'Missing required Instagram permissions',
    );
    const limited = ('ig_rate_limited', 'Instagram rate limit reached');
    for (final (status, code, subcode, (diagnostic, reason)) in [
      (401, null, null, revoked),
      (400, 190, null, revoked),
      (400, '190', null, revoked),
      (400, 100, 33, inaccessible),
      (400, '100', '33', inaccessible),
      (404, null, null, inaccessible),
      (403, null, null, ('ig_http_403', 'HTTP 403 · Access denied')),
      (400, 10, null, denied),
      (400, '200', null, denied),
      (400, 4, null, limited),
      (400, 17, null, limited),
      (400, 32, null, limited),
      (429, null, null, limited),
    ]) {
      test(
        'Unified Login stops before staging on HTTP $status / Graph ${jsonEncode(code)}',
        () async {
          final error = {
            'error': {'code': code, 'error_subcode': subcode, 'message': _echo},
          };
          final publisher = instagram(mode: unified, user: '42');
          reply(error, status: status);
          final probe = await publisher.testConnection();
          expect(probe.ok, isFalse);
          expect(probe.messageSafe, 'Instagram · $reason');
          expect(probe.metadata, {'code': diagnostic});

          reply(error, status: status);
          final result = await publisher.publish(_job(), cancel);
          expect(result.errorCode, diagnostic);
          _expectSafe(result.errorMessageSafe);
          expect(events, ['GET /v22.0/42', 'GET /v22.0/42']);
          expect(staging.paths, isEmpty);
          expect(staging.disposals, 0);
        },
      );
    }

    for (final count in [1, 2]) {
      test(
        'Unified Login publishes $count photos despite stale expiry',
        () async {
          reply({'id': '42', 'username': 'name'});
          if (count == 2) {
            reply({'id': 'a'});
            reply({'id': 'b'});
            ready();
            ready();
          }
          reply({'id': 'container'});
          ready();
          published();
          final result = await instagram(
            mode: unified,
            user: '42',
            expiry: _now.subtract(const Duration(days: 1)),
          ).publish(_job(count: count), cancel);
          expect(result.status, PublishTargetStatus.published);
          expect(result.destinationId, '42');
          expect(result.remoteUrl, 'https://www.instagram.com/p/post/');
          expect(events.first, 'GET /v22.0/42');
          expect(calls.first.uri.queryParameters, {'fields': 'id,username'});
          expect(calls.map((r) => r.route), [
            'GET /v22.0/42',
            if (count == 2) ...[
              'POST /v22.0/42/media',
              'POST /v22.0/42/media',
              'GET /v22.0/a',
              'GET /v22.0/b',
            ],
            'POST /v22.0/42/media',
            'GET /v22.0/container',
            'POST /v22.0/42/media_publish',
            'GET /v22.0/post',
          ]);
          if (count == 2) expect(calls[5].form['children'], 'a,b');
          for (final call in calls) {
            call.expectBearer(_access);
          }
          staging.expectClean(count);
        },
      );
    }

    for (final status in [401, 400]) {
      test(
        'Unified Login publish never refreshes on HTTP $status / revoked token',
        () async {
          reply({'id': '42', 'username': 'name'});
          reply({
            'error': {if (status == 400) 'code': 190, 'message': _echo},
          }, status: status);
          final result = await instagram(
            mode: unified,
            user: '42',
          ).publish(_job(), cancel);
          expect(result.errorCode, 'ig_token_revoked');
          _expectSafe(result.errorMessageSafe);
          expect(calls.map((r) => r.route), [
            'GET /v22.0/42',
            'POST /v22.0/42/media',
          ]);
          staging.expectClean(1);
        },
      );
    }

    test('replacing a token starts a separate in-flight refresh', () async {
      final publisher = instagram();
      onRequest = (call) {
        final old = call.uri.queryParameters['access_token'];
        reply({'access_token': old == _access ? _newAccess : _rotated});
      };
      final results = await Future.wait([
        for (final token in [_access, _refresh, ' $_access '])
          publisher.refreshAccessToken(
            InstagramPublisherConfig(accessToken: token, accountId: 'ig'),
          ),
      ]);
      expect(calls, hasLength(2));
      expect(results.first.accessToken == _newAccess, isTrue);
      expect(results[1].accessToken == _rotated, isTrue);
      expect(results.last.accessToken == _newAccess, isTrue);
    });

    test(
      'job configs isolate concurrent refreshes and coalesce the same account',
      () async {
        final tokens = {'a': _access, 'b': _refresh};
        final renewed = {'a': _newAccess, 'b': _rotated};
        final saved = <String>[];
        final publisher = InstagramPublisher.dynamic(
          configProvider: () => throw StateError('Expected job config'),
          configForJob: (job) async {
            final id = job.group.drafts[PlatformKind.instagram]!.accountId!;
            return InstagramPublisherConfig(
              accountId: id,
              accessToken: tokens[id]!,
              tokenExpiresAt: _now,
              userId: 'user_$id',
            );
          },
          apiBase: base,
          refreshApiBase: base,
          stagingProviderFactory: () => _Staging(events),
          mediaPreparer: preparer,
          clock: () => _now,
          onAccountTokenRefreshed: (id, token, expiry) async {
            if (token == renewed[id] &&
                expiry == _now.add(const Duration(hours: 1))) {
              saved.add(id);
            }
          },
          onTokenRefreshed: (_, _) async => saved.add('legacy'),
        );
        onRequest = (call) {
          if (call.uri.path == '/refresh_access_token') {
            final old = call.uri.queryParameters['access_token'];
            final id = tokens.keys.singleWhere((id) => tokens[id] == old);
            reply({'access_token': renewed[id], 'expires_in': 3600});
            return;
          }
          if (call.uri.path == '/me') {
            final id = renewed.keys.singleWhere(
              (id) => call.auth == 'Bearer ${renewed[id]}',
            );
            reply({'id': 'user_$id'});
            return;
          }
          final id = call.uri.pathSegments.first.split('_').last;
          call.expectBearer(renewed[id]!);
          switch (call.uri.pathSegments.last) {
            case 'media':
              reply({'id': 'container_$id'});
            case 'media_publish':
              expect(call.form['creation_id'], 'container_$id');
              reply({'id': 'post_$id'});
            default:
              ready();
          }
        };
        final results = await Future.wait([
          for (final id in ['a', 'b', 'a'])
            publishTo(publisher, _job(accountId: id), id),
        ]);
        expect(results.map((r) => r.remotePostId), [
          'post_a',
          'post_b',
          'post_a',
        ]);
        expect(
          calls.where((r) => r.uri.path == '/refresh_access_token'),
          hasLength(2),
        );
        expect(saved, unorderedEquals(['a', 'b']));
      },
    );

    test('a confirmed ID cannot be published twice', () async {
      final job = _job();
      final retry = PublishJob(
        runId: job.runId,
        group: job.group,
        mediaItems: job.mediaItems,
        targets: {
          PlatformKind.instagram: PublishTargetState(
            platform: PlatformKind.instagram,
            status: PublishTargetStatus.queued,
            remotePostId: 'published',
            destinationId: 'original_user',
            destinationAddress: 'user',
            instagramAuthMode: InstagramAuthMode.instagramLogin,
            updatedAt: _now,
          ),
        },
      );
      final result = await instagram().publish(
        retry,
        cancel,
        onProgress: report,
      );
      expect(confirmations.single.$1, 'original_user');
      expect(confirmations.single.$2, ['published']);
      expect(result.destinationId, 'original_user');
      expect(result.remotePostIds, ['published']);
      expect(result.status, PublishTargetStatus.published);
      expect(result.remotePostId, 'published');
      expect(events, isEmpty);
    });

    test('discard a permalink containing a refreshed credential', () async {
      reply({'access_token': _newAccess, 'expires_in': '5184000'});
      loginProfile();
      reply({'id': 'container'});
      ready();
      reply({'id': 'published'});
      reply({'permalink': 'https://www.instagram.com/p/$_newAccess/'});
      final result = await instagram(expiry: _now).publish(_job(), cancel);
      expect(result.status, PublishTargetStatus.published);
      expect(result.remoteUrl, isNull);
      staging.expectClean(1);
    });

    test(
      'single photo resolves user, polls and publishes before cleanup',
      () async {
        reply({'id': 42});
        reply({'id': 'child'});
        reply({'status_code': 'IN_PROGRESS'});
        ready();
        published();
        final result = await instagram(
          user: '',
        ).publish(_job(), cancel, onProgress: report);
        expect(result.status, PublishTargetStatus.published);
        expect(result.detail, 'ig_published');
        expect(result.remotePostId, 'post');
        expect(result.destinationId, '42');
        expect(result.remotePostIds, ['post']);
        expect(confirmations.single.$1, '42');
        expect(confirmations.single.$2, ['post']);
        expect(result.remoteUrl, 'https://www.instagram.com/p/post/');
        expect(progress, [
          (PublishTargetStatus.preparingMedia, null),
          (PublishTargetStatus.staging, 'staging_r2'),
          (PublishTargetStatus.publishing, null),
          (PublishTargetStatus.postActions, null),
        ]);
        expect(events, [
          'GET /graph/me',
          'prepare 1.jpg',
          'staging factory',
          'stage1',
          'POST /graph/42/media',
          'GET /graph/child',
          'GET /graph/child',
          'POST /graph/42/media_publish',
          'GET /graph/post',
          'delete',
          'dispose',
        ]);
        for (final call in calls) {
          call.expectBearer(_access);
          _expectSafe(call.uri);
        }
        expect(calls.first.uri.queryParameters, {'fields': 'id'});
        expect(calls[1].form, {
          'image_url': staging.staged.single.publicUrl.toString(),
          'caption': 'Sea\n\n#blue #waves',
        });
        for (final call in calls.skip(2).take(2)) {
          expect(call.uri.queryParameters, {'fields': 'status_code,status'});
        }
        expect(calls[4].form, {'creation_id': 'child'});
        expect(calls.last.uri.queryParameters, {'fields': 'permalink'});
        staging.expectClean(1);
      },
    );

    test(
      'three child containers and one carousel, optional permalink fails',
      () async {
        staging.kind = StagingProviderKind.cloudflaredTunnel;
        loginProfile();
        for (var i = 1; i <= 3; i++) {
          reply({'id': 'c$i'});
        }
        ready();
        ready();
        reply({'status_code': 'PUBLISHED'});
        reply({'id': 'parent'});
        ready();
        reply({'id': 'post'});
        reply({'error': _echo}, status: 500);
        final result = await instagram().publish(
          _job(count: 3),
          cancel,
          onProgress: report,
        );
        expect(result.status, PublishTargetStatus.published);
        expect(result.detail, 'ig_published_tunnel');
        expect(result.remoteUrl, isNull);
        expect(progress[1], (PublishTargetStatus.staging, 'staging_tunnel'));
        expect(calls.map((r) => r.route), [
          'GET /graph/me',
          ...List.filled(3, 'POST /graph/user/media'),
          'GET /graph/c1',
          'GET /graph/c2',
          'GET /graph/c3',
          'POST /graph/user/media',
          'GET /graph/parent',
          'POST /graph/user/media_publish',
          'GET /graph/post',
        ]);
        for (var i = 0; i < 3; i++) {
          expect(calls[i + 1].form, {
            'image_url': staging.staged[i].publicUrl.toString(),
            'is_carousel_item': 'true',
          });
        }
        expect(calls[7].form, {
          'media_type': 'CAROUSEL',
          'children': 'c1,c2,c3',
          'caption': 'Sea\n\n#blue #waves',
        });
        expect(calls[9].form, {'creation_id': 'parent'});
        staging.expectClean(3);
      },
    );

    for (final status in ['ERROR', 'EXPIRED', 'timeout', 'cancel']) {
      test(
        '$status cleans every staged file even if a delete throws',
        () async {
          staging.failCleanup = true;
          loginProfile();
          for (var i = 1; i <= 3; i++) {
            reply({'id': 'c$i'});
          }
          reply({
            'status_code': ['timeout', 'cancel'].contains(status)
                ? 'IN_PROGRESS'
                : status,
            'status': _echo,
          });
          if (status == 'cancel') {
            onRequest = (r) {
              if (r.uri.path.endsWith('/c1')) cancel.cancel();
            };
          }
          final result = await instagram(
            timeout: const Duration(milliseconds: 200),
            poll: const Duration(seconds: 10),
          ).publish(_job(count: 3), cancel);
          expect(result.status, PublishTargetStatus.failed);
          if (status == 'timeout') {
            expect(result.errorCode, 'ig_container_timeout');
            expect(result.detail, 'ig_timeout_cleanup_failed');
            expect(
              result.errorMessageSafe,
              contains('could not confirm R2 file deletion'),
            );
          } else {
            expect(
              result.errorCode,
              status == 'cancel' ? 'cancelled' : 'ig_container_error',
            );
          }
          _expectSafe(result.errorMessageSafe);
          expect(calls, hasLength(5));
          staging.expectClean(3);
        },
      );
    }

    test(
      'failure staging second photo cleans first and all local files',
      () async {
        staging.failAt = 2;
        loginProfile();
        final result = await instagram().publish(_job(count: 3), cancel);
        expect(result.status, PublishTargetStatus.failed);
        _expectSafe(result.errorMessageSafe);
        expect(calls.single.route, 'GET /graph/me');
        staging.expectClean(1);
        expect(File(staging.paths.first).parent.existsSync(), isFalse);
      },
    );

    for (final trigger in ['expiry', '401', 190, '190']) {
      test(
        'refresh once on ${jsonEncode(trigger)} and use new token for all remaining calls',
        () async {
          final proactive = trigger == 'expiry';
          if (!proactive) {
            reply({
              'error': {
                'code': trigger == '401' ? 1 : trigger,
                'message': _echo,
              },
            }, status: trigger == '401' ? 401 : 400);
          }
          reply({'access_token': _newAccess, 'expires_in': 5184000});
          loginProfile();
          reply({'id': 'c'});
          ready();
          published();
          final saved = <DateTime?>[];
          final publisher = instagram(
            expiry: proactive ? _now.add(const Duration(days: 7)) : null,
            refreshed: (token, expiry) async {
              if (token == _newAccess) saved.add(expiry);
            },
          );
          final result = await publisher.publish(
            _job(hashtags: [], caption: ''),
            cancel,
          );
          expect(result.status, PublishTargetStatus.published);
          expect(saved, [_now.add(const Duration(days: 60))]);
          final index = proactive ? 0 : 1;
          final refresh = calls[index];
          expect(refresh.route, 'GET /refresh_access_token');
          expect(refresh.uri.queryParameters['grant_type'], 'ig_refresh_token');
          expect(
            refresh.uri.queryParameters['access_token'] == _access,
            isTrue,
          );
          if (!proactive) {
            calls.first.expectBearer(_access);
            expect(calls.first.uri, calls[2].uri);
          }
          expect(calls[index + 1].route, 'GET /graph/me');
          expect(calls[index + 2].form.containsKey('caption'), isFalse);
          for (final request in calls.skip(index + 1)) {
            request.expectBearer(_newAccess);
          }
          staging.expectClean(1);
        },
      );
    }

    for (final (code, subcode) in [(190, 33), ('190', '33')]) {
      test(
        'legacy retry reports inaccessible account on Graph 100 / ${jsonEncode(subcode)}',
        () async {
          reply({
            'error': {'code': code},
          }, status: 400);
          reply({'access_token': _newAccess, 'expires_in': 5184000});
          reply({
            'error': {'code': 100, 'error_subcode': subcode},
          }, status: 400);
          final result = await instagram().publish(_job(), cancel);
          expect(result.errorCode, 'ig_account_not_accessible');
          expect(calls.map((r) => r.route), [
            'GET /graph/me',
            'GET /refresh_access_token',
            'GET /graph/me',
          ]);
          calls.last.expectBearer(_newAccess);
          expect(staging.paths, isEmpty);
        },
      );
    }

    test(
      'refresh failure with valid token continues without another refresh',
      () async {
        reply({'message': _echo}, status: 403);
        reply({
          'error': {'message': _echo, 'code': 190},
        }, status: 401);
        final result = await instagram(
          expiry: _now.add(const Duration(days: 1)),
        ).publish(_job(), cancel);
        expect(result.status, PublishTargetStatus.failed);
        expect(calls, hasLength(2));
        calls.last.expectBearer(_access);
        _expectSafe(result.errorMessageSafe);
        _expectSafe(result.detail);
        expect(staging.paths, isEmpty);
      },
    );

    test(
      'expired token and callback exceptions are safe and stop before staging',
      () async {
        reply({'access_token': _newAccess, 'expires_in': 60});
        final result = await instagram(
          expiry: _now,
          refreshed: (_, _) async => throw StateError(_echo),
        ).publish(_job(), cancel);
        expect(result.status, PublishTargetStatus.failed);
        expect(result.errorCode, 'ig_refresh_failed');
        _expectSafe(result.errorMessageSafe);
        expect(staging.paths, isEmpty);
      },
    );

    test(
      'dynamic account lookup filters secrets in metadata and failures',
      () async {
        final publisher = InstagramPublisher.dynamic(
          configProvider: () async =>
              InstagramPublisherConfig(accessToken: _access),
          stagingProviderFactory: () => staging,
          apiBase: base,
          refreshApiBase: base,
        );
        reply({'id': '42', 'username': 'name$_access'});
        final result = await publisher.testConnection();
        expect(result.ok, isTrue);
        expect(result.messageSafe, '@name[REDACTED] connected');
        expect(result.metadata, {
          'instagramUserId': '42',
          'username': 'name[REDACTED]',
        });
        expect(calls.single.route, 'GET /me');
        expect(calls.single.uri.queryParameters, {'fields': 'id,username'});
        calls.single.expectBearer(_access);
        reply({
          'error': {'message': _echo},
        }, status: 400);
        final failure = await publisher.testConnection();
        expect(failure.ok, isFalse);
        _expectSafe(failure.messageSafe);
      },
    );

    test(
      'validation rejects invalid photo counts and missing token locally',
      () async {
        expect(
          (await instagram().publish(_job(count: 0), cancel)).errorCode,
          'ig_photo_required',
        );
        expect(
          (await instagram().publish(_job(count: 11), cancel)).errorCode,
          'ig_too_many_photos',
        );
        expect(
          (await instagram(access: ' ').publish(_job(), cancel)).status,
          PublishTargetStatus.failed,
        );
        expect(events, isEmpty);
      },
    );
  });

  group('Pinterest', () {
    test(
      'a failed rotated pair save stops publishing before pin creation',
      () async {
        reply({'access_token': _newAccess, 'refresh_token': _rotated});
        var attempted = false;
        final result = await pinterest(
          config: PinterestPublisherConfig(
            appId: 'app',
            appSecret: _secret,
            refreshToken: _refresh,
            onTokenRefreshed:
                ({required accessToken, refreshToken, expiresAt}) async {
                  attempted =
                      accessToken == _newAccess && refreshToken == _rotated;
                  throw StateError(_echo);
                },
          ),
        ).publish(_job(), cancel);
        expect(attempted, isTrue);
        expect(result.status, PublishTargetStatus.failed);
        expect(result.errorCode, 'pin_token_persistence_failed');
        _expectSafe(result.errorMessageSafe);
        expect(calls.single.uri.path, endsWith('/oauth/token'));
      },
    );
    test('refreshes only coalesce for the same credentials and tier', () async {
      final publisher = pinterest();
      PinterestPublisherConfig config({
        String? access,
        String? refresh,
        String appId = 'app',
        bool standard = false,
      }) => PinterestPublisherConfig(
        accountId: 'pin',
        appId: appId,
        appSecret: _secret,
        refreshToken: refresh ?? _refresh,
        accessToken: access ?? _access,
        standardAccess: standard,
      );
      onRequest = (_) => reply({'access_token': randomHexToken(16)});
      final results = await Future.wait([
        for (final credentials in [
          config(),
          config(access: _newAccess),
          config(refresh: _rotated),
          config(appId: 'other'),
          config(standard: true),
          config(refresh: ' $_refresh '),
        ])
          publisher.refreshAccessToken(credentials),
      ]);
      expect(calls, hasLength(5));
      expect(
        calls.where((r) => r.route == 'POST /live/v5/oauth/token'),
        hasLength(1),
      );
      expect(results.map((r) => r.accessToken).toSet().length, 5);
      expect(results.first.accessToken == results.last.accessToken, isTrue);
    });

    test('listBoards routes and tags trial and standard accounts', () async {
      final publisher = PinterestPublisher.dynamic(
        configProvider: () => throw StateError('Expected account config'),
        configForAccount: (id) async => PinterestPublisherConfig(
          accountId: id == 'pin_std' ? ' pin_std ' : '',
          standardAccess: id == 'pin_std',
          accessToken: id == 'pin_std' ? _access : _newAccess,
        ),
        liveApiBase: base.resolve('/live'),
        sandboxApiBase: base.resolve('/sandbox'),
      );
      for (final (id, tier, token) in [
        ('pin_trial', 'sandbox', _newAccess),
        ('pin_std', 'live', _access),
      ]) {
        reply({
          'items': [
            {'id': 'board', 'name': 'Sea'},
          ],
        });
        final boards = await publisher.listBoards(accountId: id);
        expect(boards.single.accountId, id);
        expect(calls.last.route, 'GET /$tier/boards');
        calls.last.expectBearer(token);
      }
    });

    test(
      'retry target overrides draft during concurrent account refreshes',
      () async {
        const kind = PlatformKind.pinterest;
        final job = _job(accountId: 'pin_trial', board: 'trial');
        final edited = _job(
          accountId: 'pin_trial',
          board: 'edited',
          count: 2,
          all: true,
        );
        final retry = PublishJob(
          runId: edited.runId,
          group: edited.group,
          mediaItems: edited.mediaItems,
          targets: {
            kind: PublishTargetState(
              platform: kind,
              accountId: 'pin_std',
              boardId: ' standard ',
              standardAccess: true,
              status: PublishTargetStatus.queued,
              remotePostIds: const ['first'],
              updatedAt: _now,
            ),
          },
        );
        final refresh = {'pin_trial': _refresh, 'pin_std': randomHexToken(16)};
        final renewed = {
          'pin_trial': _newAccess,
          'pin_std': randomHexToken(16),
        };
        final rotated = {'pin_trial': _rotated, 'pin_std': randomHexToken(16)};
        final saved = <String>[];
        final bothRefreshing = Completer<void>();
        final publisher = PinterestPublisher.dynamic(
          configProvider: () => throw StateError('Expected account config'),
          configForAccount: (id) => PinterestPublisherConfig(
            accountId: id!,
            appId: 'app',
            appSecret: _secret,
            refreshToken: refresh[id]!,
          ),
          liveApiBase: base.resolve('/live'),
          sandboxApiBase: base.resolve('/sandbox'),
          clock: () => _now,
          mediaPreparer: preparer,
          onAccountTokenRefreshed:
              ({
                required accountId,
                required accessToken,
                refreshToken,
                expiresAt,
              }) async {
                if (accessToken == renewed[accountId] &&
                    refreshToken == rotated[accountId] &&
                    expiresAt == _now.add(const Duration(hours: 1))) {
                  saved.add(accountId);
                }
                if (saved.length == 2) bothRefreshing.complete();
                await bothRefreshing.future.timeout(const Duration(seconds: 3));
              },
          onTokenRefreshed:
              ({required accessToken, refreshToken, expiresAt}) async =>
                  saved.add('legacy'),
        );
        onRequest = (call) {
          final live = call.uri.pathSegments.first == 'live';
          final id = live ? 'pin_std' : 'pin_trial';
          if (call.uri.path.endsWith('/oauth/token')) {
            expect(call.form['refresh_token'] == refresh[id], isTrue);
            reply({
              'access_token': renewed[id],
              'refresh_token': rotated[id],
              'expires_in': 3600,
            });
          } else {
            call.expectBearer(renewed[id]!);
            expect(call.json['board_id'], live ? 'standard' : 'trial');
            reply({'id': id});
          }
        };
        final results = await Future.wait([
          publishTo(publisher, job, 'pin_trial'),
          publishTo(publisher, retry, 'pin_std'),
        ]);
        expect(results.map((r) => r.remotePostId), [
          'pin_trial',
          'first,pin_std',
        ]);
        expect(
          calls.map((r) => r.route),
          unorderedEquals([
            'POST /sandbox/oauth/token',
            'POST /live/oauth/token',
            'POST /sandbox/pins',
            'POST /live/pins',
          ]),
        );
        expect(saved, unorderedEquals(['pin_trial', 'pin_std']));
      },
    );

    test('staging failure disposes the provider and prepared file', () async {
      staging.failAt = 1;
      final result = await pinterest(
        config: _credentials(),
        stage: true,
        limit: 1,
      ).publish(_job(), cancel);
      expect(result.status, PublishTargetStatus.failed);
      _expectSafe(result.errorMessageSafe);
      staging.expectClean(0);
      expect(calls, isEmpty);
    });

    for (final standard in [false, true]) {
      final tier = standard ? 'standard' : 'trial';
      final prefix = standard ? '/live/v5' : '/sandbox/v5';
      test('$tier routes account and JPEG cover to the same API', () async {
        reply({'username': 'photographer', 'account_type': 'BUSINESS'});
        reply({'id': 'pin_1'});
        final publisher = pinterest(standard: standard, limit: 7);
        final connection = await publisher.testConnection();
        expect(connection.ok, isTrue);
        expect(connection.accessTier, tier);
        expect(connection.metadata, {
          'username': 'photographer',
          'account_type': 'BUSINESS',
        });
        final result = await publisher.publish(
          _job(count: 3, cover: '2'),
          cancel,
          onProgress: report,
        );
        expect(progress, [
          (PublishTargetStatus.preparingMedia, null),
          (PublishTargetStatus.publishing, 'uploading'),
          (
            PublishTargetStatus.publishing,
            standard ? 'pin_published' : 'pin_published_trial',
          ),
        ]);
        expect(result.status, PublishTargetStatus.published);
        expect(result.isSandbox, !standard);
        expect(result.detail, 'pin_published_$tier');
        expect(result.remotePostId, 'pin_1');
        expect(result.destinationId, 'board');
        expect(result.remotePostIds, ['pin_1']);
        expect(confirmations.single.$1, 'board');
        expect(confirmations.single.$2, ['pin_1']);
        expect(
          result.remoteUrl,
          standard ? 'https://www.pinterest.com/pin/pin_1/' : null,
        );
        expect(events, [
          'GET $prefix/user_account',
          'prepare 2.jpg',
          'POST $prefix/pins',
        ]);
        for (final call in calls) {
          call.expectBearer(_access);
        }
        expect(calls.last.json, {
          'title': 'Coast',
          'description': 'Sea\n\n#blue #waves',
          'board_id': 'board',
          'media_source': {
            'source_type': 'image_base64',
            'content_type': 'image/jpeg',
            'data': base64Encode(_fakeJpeg('2.jpg')),
          },
        });
      });
    }

    test(
      'app-only connection is local and dynamic config is reloaded',
      () async {
        var config = PinterestPublisherConfig(appId: 'app', appSecret: _secret);
        final publisher = PinterestPublisher.dynamic(
          configProvider: () async => config,
          sandboxApiBase: base,
          liveApiBase: base.resolve('/live'),
        );
        final app = await publisher.testConnection();
        expect(app.ok, isTrue);
        expect(app.metadata, {'mode': 'app_only'});
        expect(app.accessTier, 'trial');
        expect(calls, isEmpty);
        config = PinterestPublisherConfig(
          accessToken: _access,
          standardAccess: true,
        );
        reply({'username': _access});
        final live = await publisher.testConnection();
        expect(live.accessTier, 'standard');
        expect(live.metadata, {'username': '[REDACTED]'});
        expect(calls.single.route, 'GET /live/user_account');
      },
    );

    test('boards deduplicate overlapping pages after an OAuth retry', () async {
      reply({
        'items': [
          {
            'id': '1',
            'name': 'Sea',
            'description': 'Blue',
            'privacy': 'PUBLIC',
          },
        ],
        'bookmark': 'next+/=',
      });
      reply({'message': _echo}, status: 401);
      reply({
        'access_token': _newAccess,
        'refresh_token': _rotated,
        'expires_in': 3600,
      });
      reply({
        'items': [
          {'id': '1', 'name': 'Duplicate'},
          {'id': '2', 'name': 'Snow'},
        ],
        'bookmark': null,
      });
      final saved = <DateTime?>[];
      final boards = await pinterest(
        config: _credentials(),
        refreshed: ({required accessToken, refreshToken, expiresAt}) async {
          if (accessToken == _newAccess && refreshToken == _rotated) {
            saved.add(expiresAt);
          }
        },
      ).listBoards(cancelToken: cancel);
      expect(saved, [_now.add(const Duration(hours: 1))]);
      expect(boards, const [
        PinterestBoard(
          id: '1',
          name: 'Sea',
          description: 'Blue',
          privacy: 'PUBLIC',
        ),
        PinterestBoard(id: '2', name: 'Snow'),
      ]);
      expect(calls.map((r) => r.route), [
        'GET /sandbox/v5/boards',
        'GET /sandbox/v5/boards',
        'POST /sandbox/v5/oauth/token',
        'GET /sandbox/v5/boards',
      ]);
      expect(calls.first.uri.queryParameters, {'page_size': '100'});
      expect(calls[1].uri.queryParameters, {
        'page_size': '100',
        'bookmark': 'next+/=',
      });
      expect(calls[1].uri, calls.last.uri);
      calls.first.expectBearer(_access);
      calls[1].expectBearer(_access);
      expect(calls[2].auth == 'Basic $_basic', isTrue);
      expect(calls[2].form['grant_type'], 'refresh_token');
      expect(calls[2].form['refresh_token'] == _refresh, isTrue);
      calls.last.expectBearer(_newAccess);
    });

    test(
      'boards stop on repeated bookmarks or page cap and redact secrets',
      () async {
        for (var i = 0; i < 3; i++) {
          reply({
            'items': [
              {
                'id': 'b$i',
                'name': 'Photos',
                'description': '$_access $_refresh $_secret $_basic',
              },
            ],
            'bookmark': i < 2 ? 'p$i' : 'p0',
          });
        }
        final boards = await pinterest(config: _credentials()).listBoards();
        expect(boards, hasLength(3));
        expect(calls, hasLength(3));
        for (final board in boards) {
          _expectSafe(board.description);
        }
      },
    );

    for (final missing in [false, true]) {
      test(
        'refresh before first pin with ${missing ? "no" : "expiring"} access token',
        () async {
          reply({'access_token': _newAccess, 'expires_in': 1800});
          reply({'id': 'pin_1'}, status: 201);
          final config = _credentials(
            access: missing ? '' : _access,
            expiry: missing ? null : _now.add(const Duration(minutes: 10)),
          );
          final result = await pinterest(config: config).publish(
            _job(
              count: 2,
              cover: 'unknown',
              title: ' ${'t' * 110}',
              caption: 'x' * 801,
            ),
            cancel,
          );
          expect(result.status, PublishTargetStatus.published);
          expect(calls.first.route, 'POST /sandbox/v5/oauth/token');
          calls.last.expectBearer(_newAccess);
          expect(calls.last.json['title'], 't' * 100);
          expect(calls.last.json['description'], 'x' * 800);
          expect(calls.last.source['data'], base64Encode(_fakeJpeg('1.jpg')));
        },
      );
    }

    for (final success in [true, false]) {
      test(
        'oversized URL pin cleans up after HTTP ${success ? "success" : "failure"}',
        () async {
          reply({'message': _echo}, status: 401);
          reply({
            'access_token': _newAccess,
            'refresh_token': _rotated,
            'expires_in': 3600,
          });
          reply(
            success ? {'id': 'pin'} : {'message': _echo},
            status: success ? 201 : 401,
          );
          final result = await pinterest(
            config: _credentials(),
            stage: true,
            limit: 4,
          ).publish(_job(), cancel);
          expect(
            result.status,
            success
                ? PublishTargetStatus.published
                : PublishTargetStatus.failed,
          );
          expect(calls, hasLength(3));
          expect(calls.first.source, {
            'source_type': 'image_url',
            'url': staging.staged.single.publicUrl.toString(),
          });
          expect(calls.first.json, calls.last.json);
          calls.last.expectBearer(_newAccess);
          _expectSafe(result.errorMessageSafe);
          _expectSafe(result.detail);
          staging.expectClean(1);
        },
      );
    }

    test(
      'confirmed pin is reported before staging cleanup completes',
      () async {
        reply({'id': 'pin_1'});
        final deleting = staging.deleting = Completer<void>();
        final allowDelete = staging.allowDelete = Completer<void>();
        final pending = pinterest(
          stage: true,
          limit: 1,
        ).publish(_job(), cancel, onProgress: report);
        try {
          await deleting.future.timeout(const Duration(seconds: 2));
          expect(staging.deleted, isEmpty);
          expect(progress.last, (
            PublishTargetStatus.publishing,
            'pin_published_trial',
          ));
          expect(tiers.single, isTrue);
          expect(confirmations.single.$1, 'board');
          expect(confirmations.single.$2, ['pin_1']);
        } finally {
          allowDelete.complete();
          await pending;
        }
        staging.expectClean(1);
      },
    );

    test(
      'a second pin failure returns the first ID directly to the caller',
      () async {
        reply({'id': 'pin_1'});
        reply({'message': _echo}, status: 503);
        final result = await pinterest(
          config: _credentials(),
        ).publish(_job(count: 3, all: true), cancel, onProgress: report);
        expect(result.status, PublishTargetStatus.partialFailed);
        expect(result.isSandbox, isTrue);
        expect(result.remotePostId, 'pin_1');
        expect(result.destinationId, 'board');
        expect(result.remotePostIds, ['pin_1']);
        expect(confirmations.single.$1, 'board');
        expect(confirmations.single.$2, ['pin_1']);
        expect(result.errorCode, 'outcome_unknown');
        _expectSafe(result.errorMessageSafe);
        expect(calls, hasLength(2));
      },
    );

    test('each confirmed pin reports a stable ordered snapshot', () async {
      reply({'id': 'p1'});
      reply({'id': 'p2'});
      final result = await pinterest(
        standard: true,
      ).publish(_job(count: 2, all: true), cancel, onProgress: report);
      expect(confirmations.map((entry) => entry.$1), ['board', 'board']);
      expect(confirmations.map((entry) => entry.$2), [
        ['p1'],
        ['p1', 'p2'],
      ]);
      expect(result.remotePostId, 'p1,p2');
      expect(tiers, [false, false]);
      expect(result.remotePostIds, ['p1', 'p2']);
      expect(result.destinationId, 'board');
    });

    test(
      'multi-pin retry preserves pin 1 and sends only photos 2 and 3',
      () async {
        final job = _job(count: 3, all: true, cover: '3');
        final group = job.group;
        const kind = PlatformKind.pinterest;
        final publisher = pinterest(standard: true);
        final engine = PublishEngine(
          publishers: {kind: publisher},
          clock: () => _now,
        );
        final initial = PublishRun(
          id: job.runId,
          groupId: group.id,
          createdAt: _now,
          targets: {
            kind: PublishTargetState(
              platform: kind,
              status: PublishTargetStatus.queued,
              updatedAt: _now,
            ),
          },
        );
        final states = <PublishTargetState>[];
        Future<PublishRun> run(PublishRun current) => engine.execute(
          run: current,
          group: group,
          mediaItems: job.mediaItems,
          cancelToken: cancel,
          onUpdate: (next) => states.add(next.targets[kind]!),
        );
        reply({'id': 'pin_1'});
        reply({'message': _echo}, status: 500);
        final first = await run(initial);
        final failed = first.targets[kind]!;
        expect(failed.status, PublishTargetStatus.partialFailed);
        expect(failed.isSandbox, isFalse);
        expect(failed.remotePostId, 'pin_1');
        expect(failed.isOutcomeUnknown, isTrue);
        expect(
          PublishStateMachine.planRetryFailed(first, group, now: _now),
          same(first),
        );
        _expectSafe(failed.errorMessageSafe);
        expect(calls, hasLength(2));
        states.clear();
        reply({'id': 'pin_2'});
        reply({'id': 'pin_3'});
        final retried = await run(
          PublishStateMachine.planRetryFailed(
            first,
            group,
            now: _now,
            confirmUnknownOutcomes: true,
          ),
        );
        final result = retried.targets[kind]!;
        expect(states[0].status, PublishTargetStatus.preparingMedia);
        expect(states[1].status, PublishTargetStatus.publishing);
        expect(states[1].detail, 'pin_published');
        expect(result.status, PublishTargetStatus.published);
        expect(result.remotePostId, 'pin_1,pin_2,pin_3');
        expect(result.destinationId, 'board');
        expect(result.remotePostIds, ['pin_1', 'pin_2', 'pin_3']);
        expect(
          states
              .where((s) => s.status.isInFlight && s.remotePostIds.isNotEmpty)
              .map((s) => s.remotePostIds),
          [
            ['pin_1'],
            ['pin_1', 'pin_2'],
            ['pin_1', 'pin_2', 'pin_3'],
          ],
        );
        expect(result.remoteUrl, 'https://www.pinterest.com/pin/pin_1/');
        expect(
          calls.map(
            (r) => utf8.decode(
              base64Decode(r.source['data']! as String).skip(2).toList(),
            ),
          ),
          ['1.jpg', '2.jpg', '2.jpg', '3.jpg'],
        );
      },
    );

    test(
      'malicious OAuth and board errors stay out of public exceptions',
      () async {
        final publisher = pinterest(config: _credentials());
        reply({'message': _echo}, status: 401);
        reply({'error_description': _echo}, status: 400);
        await expectLater(
          publisher.listBoards(),
          throwsA(
            isA<PinterestBoardException>().having(
              (e) => e.messageSafe,
              'safe message',
              'Pinterest token refresh failed',
            ),
          ),
        );
        reply({
          'access_token': _newAccess,
          'refresh_token': _rotated,
          'expires_in': 60,
        });
        final failing = pinterest(
          refreshed: ({required accessToken, refreshToken, expiresAt}) async {
            throw StateError(_echo);
          },
        );
        await expectLater(
          failing.refreshAccessToken(_credentials()),
          throwsA(
            predicate<Object>(
              (e) =>
                  e.toString() ==
                  'Could not save refreshed Pinterest credentials',
            ),
          ),
        );
        reply({'message': _echo}, status: 403);
        final result = await publisher.testConnection();
        expect(result.ok, isFalse);
        _expectSafe(result.messageSafe);
      },
    );

    test(
      'local validation, oversize without staging and cancellation',
      () async {
        final publisher = pinterest(limit: 4);
        expect(
          (await publisher.publish(_job(count: 0), cancel)).errorCode,
          'pin_photo_required',
        );
        expect(
          (await publisher.publish(_job(board: ' '), cancel)).errorCode,
          'pin_board_required',
        );
        expect(
          (await pinterest(
            config: const PinterestPublisherConfig(),
          ).publish(_job(), cancel)).status,
          PublishTargetStatus.failed,
        );
        expect(
          (await publisher.publish(_job(), cancel)).errorCode,
          'pin_image_too_large',
        );
        cancel.cancel();
        expect(
          (await publisher.publish(_job(), cancel)).errorCode,
          'cancelled',
        );
        expect(calls, isEmpty);
      },
    );
  });
}
