import 'dart:convert';
import 'dart:io';

import 'package:finepost_platforms/finepost_platforms.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test(
    'PublishEngine orchestrates Telegram, Instagram + R2, and Pinterest with partial retry and R2 cleanup',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('fp_engine_e2e_');
      addTearDown(() => tempDir.delete(recursive: true));
      final photoFile = File(p.join(tempDir.path, 'sunset.jpg'));
      await photoFile.writeAsBytes(const <int>[0xFF, 0xD8, 0xFF, 0xD9]);

      var tgSendPhotoCalls = 0;
      var tgSendDocCalls = 0;
      var igPublishCalls = 0;
      var pinCreateCalls = 0;
      final r2PutKeys = <String>[];
      final r2DeleteKeys = <String>[];
      var failIgContainer = true;
      var sendForwardUpdate = false;

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final base = Uri.parse('http://127.0.0.1:${server.port}');

      server.listen((request) async {
        final path = request.uri.path;
        await request.drain<void>();

        // R2 mock endpoints: /r2/<account>/<bucket>/<key...>
        if (path.startsWith('/r2/')) {
          final key = path.split('/').skip(4).join('/');
          if (request.method == 'PUT') {
            r2PutKeys.add(key);
            request.response.statusCode = HttpStatus.ok;
          } else if (request.method == 'DELETE') {
            r2DeleteKeys.add(key);
            request.response.statusCode = HttpStatus.noContent;
          } else {
            request.response.statusCode = HttpStatus.ok;
          }
          await request.response.close();
          return;
        }

        // Telegram mock endpoints: /tg/bot<token>/<method>
        if (path.startsWith('/tg/')) {
          final method = path.split('/').last;
          if (method == 'getChat') {
            request.response.write(
              jsonEncode({
                'ok': true,
                'result': {
                  'id': -100555,
                  'title': 'FinePost Demo',
                  'username': 'finepost_demo',
                  'linked_chat_id': -100777,
                },
              }),
            );
          } else if (method == 'sendPhoto') {
            tgSendPhotoCalls++;
            request.response.write(
              jsonEncode({
                'ok': true,
                'result': {
                  'message_id': 77,
                  'chat': {'id': -100555, 'username': 'finepost_demo'},
                },
              }),
            );
          } else if (method == 'getUpdates') {
            final updates = sendForwardUpdate
                ? [
                    {
                      'update_id': 1,
                      'message': {
                        'message_id': 900,
                        'chat': {'id': -100777},
                        'is_automatic_forward': true,
                        'forward_origin': {
                          'type': 'channel',
                          'chat': {'id': -100555},
                          'message_id': 77,
                        },
                      },
                    },
                  ]
                : <Object?>[];
            sendForwardUpdate = false;
            request.response.write(jsonEncode({'ok': true, 'result': updates}));
          } else if (method == 'sendDocument') {
            tgSendDocCalls++;
            request.response.write(
              jsonEncode({
                'ok': true,
                'result': {'message_id': 901},
              }),
            );
          } else {
            request.response.statusCode = HttpStatus.notFound;
          }
          await request.response.close();
          return;
        }

        // Instagram mock endpoints: /ig/v22.0/...
        if (path.startsWith('/ig/v22.0/')) {
          if (path.endsWith('/me')) {
            request.response.write(jsonEncode({'id': 'ig_user_1'}));
          } else if (path.endsWith('/media')) {
            request.response.write(jsonEncode({'id': 'container_1'}));
          } else if (path.endsWith('/container_1')) {
            request.response.write(
              jsonEncode({
                'status_code': failIgContainer ? 'ERROR' : 'FINISHED',
              }),
            );
          } else if (path.endsWith('/media_publish')) {
            igPublishCalls++;
            request.response.write(jsonEncode({'id': 'ig_post_1'}));
          } else if (path.endsWith('/ig_post_1')) {
            request.response.write(
              jsonEncode({'permalink': 'https://www.instagram.com/p/demo/'}),
            );
          } else {
            request.response.statusCode = HttpStatus.notFound;
          }
          await request.response.close();
          return;
        }

        // Pinterest mock endpoints: /pin/sandbox/v5/pins
        if (path == '/pin/sandbox/v5/pins') {
          pinCreateCalls++;
          request.response
            ..statusCode = HttpStatus.created
            ..write(jsonEncode({'id': 'pin_555'}));
          await request.response.close();
          return;
        }

        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
      });

      final r2Staging = CloudflareR2Staging(
        config: const CloudflareR2Config(
          accountId: 'acc1',
          bucketName: 'finepost-staging',
          publicBaseUrl: 'https://pub-demo.r2.dev',
          accessKeyId: 'key-id',
          secretAccessKey: 'secret-key',
        ),
        endpointBuilder: (account, bucket, key) => base.resolve(
          key == null ? '/r2/$account/$bucket' : '/r2/$account/$bucket/$key',
        ),
      );

      final engine = PublishEngine(
        publishers: {
          PlatformKind.telegram: TelegramPublisher(
            config: const TelegramPublisherConfig(
              botToken: '123456789:AAtestTokenForMockServerOnly',
              channelId: '@finepost_demo',
              discussionGroupId: '-100777',
            ),
            apiBase: base.resolve('/tg'),
            forwardPollTimeout: const Duration(milliseconds: 80),
            forwardPollInterval: const Duration(milliseconds: 20),
          ),
          PlatformKind.instagram: InstagramPublisher(
            config: const InstagramPublisherConfig(
              accessToken: 'ig-mock-token',
              userId: 'ig_user_1',
            ),
            stagingProviderFactory: () => r2Staging,
            apiBase: base.resolve('/ig/v22.0'),
            pollInterval: const Duration(milliseconds: 10),
          ),
          PlatformKind.pinterest: PinterestPublisher(
            config: const PinterestPublisherConfig(
              accessToken: 'pin-mock-token',
              standardAccess: false,
            ),
            sandboxApiBase: base.resolve('/pin/sandbox/v5'),
          ),
        },
      );

      final item = MediaItem(
        id: 'm1',
        sourcePath: photoFile.path,
        fileName: 'sunset.jpg',
        fileSizeBytes: 4,
        width: 800,
        height: 600,
      );
      final group = PostGroup(
        id: 'g1',
        title: 'Sunset',
        mediaIds: const ['m1'],
        coverMediaId: 'm1',
        tgAttachOriginals: true,
        stripGps: false,
        drafts: {
          PlatformKind.telegram: PlatformDraft(
            platform: PlatformKind.telegram,
            enabled: true,
            caption: 'Golden light',
          ),
          PlatformKind.instagram: PlatformDraft(
            platform: PlatformKind.instagram,
            enabled: true,
            caption: 'Evening tones',
            hashtags: const ['#sunset'],
          ),
          PlatformKind.pinterest: PlatformDraft(
            platform: PlatformKind.pinterest,
            enabled: true,
            title: 'Sunset Ridge',
            caption: 'Warm golden light',
            boardId: 'board_1',
          ),
        },
      );

      final initialRun = PublishStateMachine.planInitialRun(
        group,
        runId: 'run_1',
        now: DateTime.utc(2026, 12, 26, 12),
      );
      final firstResult = await engine.execute(
        run: initialRun,
        group: group,
        mediaItems: [item],
        cancelToken: CancelToken(),
      );

      // Pinterest published; TG post succeeded but comment timed out (partialFailed);
      // Instagram failed on container error AND cleaned up R2 object in finally!
      expect(firstResult.overallStatus, PublishRunStatus.partiallyPublished);
      expect(
        firstResult.targets[PlatformKind.pinterest]!.status,
        PublishTargetStatus.published,
      );
      expect(
        firstResult.targets[PlatformKind.telegram]!.status,
        PublishTargetStatus.partialFailed,
      );
      expect(firstResult.targets[PlatformKind.telegram]!.remotePostId, '77');
      expect(
        firstResult.targets[PlatformKind.instagram]!.status,
        PublishTargetStatus.failed,
      );
      expect(r2PutKeys, hasLength(1));
      expect(r2DeleteKeys, equals(r2PutKeys));
      expect(pinCreateCalls, 1);
      expect(tgSendPhotoCalls, 1);
      expect(tgSendDocCalls, 0);
      expect(igPublishCalls, 0);

      // Now retry failed only: Pinterest is NOT re-posted, TG does NOT re-send
      // channel photo (only delivers comment original!), IG succeeds & deletes R2.
      failIgContainer = false;
      sendForwardUpdate = true;
      final retryPlan = PublishStateMachine.planRetryFailed(
        firstResult,
        group,
        now: DateTime.utc(2026, 12, 26, 12, 1),
      );
      final retryResult = await engine.execute(
        run: retryPlan,
        group: group,
        mediaItems: [item],
        cancelToken: CancelToken(),
      );

      expect(retryResult.overallStatus, PublishRunStatus.published);
      expect(pinCreateCalls, 1);
      expect(tgSendPhotoCalls, 1);
      expect(tgSendDocCalls, 1);
      expect(igPublishCalls, 1);
      expect(r2PutKeys, hasLength(2));
      expect(r2DeleteKeys, equals(r2PutKeys));
      expect(
        retryResult.targets[PlatformKind.telegram]!.commentStatus,
        CommentDeliveryStatus.delivered,
      );
      expect(
        retryResult.targets[PlatformKind.instagram]!.remoteUrl,
        'https://www.instagram.com/p/demo/',
      );
    },
  );
}
