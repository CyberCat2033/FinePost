import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:finepost_domain/finepost_domain.dart';
import 'package:finepost_platforms/src/media_preparer.dart';
import 'package:finepost_platforms/src/platform_http.dart';
import 'package:finepost_platforms/src/telegram_publisher.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'recording_exporter.dart';

const _telegram = PlatformKind.telegram;
const _token = 'loopback:mock-only';
const _channel = -100123;
const _discussion = -100456;
const _url = 'https://t.me/photos/42';
const _message = {
  'message_id': 42,
  'chat': {'id': _channel, 'username': 'photos'},
};

JsonMap _forward({
  int update = 7,
  int group = _discussion,
  int channel = _channel,
  int post = 42,
  bool automatic = true,
  String? legacy,
}) => {
  'update_id': update,
  'message': {
    'message_id': 100 + update,
    'chat': {'id': group},
    'is_automatic_forward': automatic,
    if (legacy == null)
      'forward_origin': {
        'type': 'channel',
        'chat': {'id': channel},
        'message_id': post,
      }
    else ...{
      legacy: {'id': channel},
      'forward_from_message_id': post,
    },
  },
};

PublishJob _job({
  List<MediaItem> photos = const [],
  String caption = 'Sunset',
  bool originals = false,
  bool skip = false,
  bool stripGps = false,
  WatermarkConfig? watermark,
  String? destinationId,
  String? address,
  String? draftChannel,
  String? postId,
  String? url,
}) => PublishJob(
  runId: 'run',
  group: PostGroup(
    id: 'group',
    mediaIds: photos.map((photo) => photo.id).toList(),
    tgAttachOriginals: originals,
    stripGps: stripGps,
    watermarkOverride: watermark,
    drafts: {
      _telegram: PlatformDraft(
        platform: _telegram,
        enabled: true,
        telegramChannelId: draftChannel,
        caption: caption,
      ),
    },
  ),
  mediaItems: photos,
  skipOversizedTelegramOriginals: skip,
  targets: {
    _telegram: PublishTargetState(
      platform: _telegram,
      status: PublishTargetStatus.queued,
      destinationId: destinationId,
      destinationAddress: address,
      remotePostId: postId,
      remoteUrl: url,
      updatedAt: DateTime.utc(2026),
    ),
  },
);

// The loopback fixtures use small ASCII file bodies, even for sparse sources.
Map<String, String> _multipart(ContentType content, String body) {
  final boundary = content.parameters['boundary']!;
  final parts = body.split('--$boundary');
  expect(parts.last, '--\r\n');
  final fields = <String, String>{};
  for (final part in parts.skip(1).take(parts.length - 2)) {
    final name = RegExp(r'name="([^"]+)"').firstMatch(part)!.group(1)!;
    final start = part.indexOf('\r\n\r\n') + 4;
    fields[name] = part.substring(start, part.length - 2);
  }
  return fields;
}

void _expectPartial(PlatformPublishResult result, String code) {
  expect(result.status, PublishTargetStatus.partialFailed);
  expect(result.remotePostId, '42');
  expect(result.remoteUrl, _url);
  expect(result.commentStatus, CommentDeliveryStatus.failed);
  expect(result.errorCode, code);
}

void main() {
  late HttpServer server;
  late Directory dir;
  late List<String> calls;
  late List<Map<String, String>> forms;
  late List<Map<String, String>> polls;
  late List<JsonMap> texts;
  late List<List<JsonMap>> updates;
  late JsonMap chat;
  late JsonMap message;
  late String channel;
  late String? fail;
  (int, String)? sendResponse;
  late void Function()? holdPoll;
  late void Function()? holdSend;
  Future<List<JsonMap>> Function(String bot, String? offset)? botPoll;
  late TelegramPublisher publisher;

  Uri base() => Uri.http('127.0.0.1:${server.port}', '');
  TelegramPublisher adapter({
    String group = '$_discussion',
    Duration timeout = const Duration(seconds: 2),
    Duration interval = const Duration(milliseconds: 5),
    Duration requestTimeout = PlatformHttpClient.defaultTimeout,
    MediaCoreClient? core,
  }) => TelegramPublisher(
    config: TelegramPublisherConfig(
      botToken: _token,
      channelId: channel,
      discussionGroupId: group,
    ),
    apiBase: base(),
    mediaPreparer: PublishMediaPreparer(mediaCore: core),
    forwardPollTimeout: timeout,
    forwardPollInterval: interval,
    requestTimeout: requestTimeout,
  );

  List<MediaItem> files(int count) => List.generate(count, (i) {
    final name = 'photo$i.jpg';
    final file = File(p.join(dir.path, name))..writeAsStringSync('source-$i');
    return MediaItem(id: '$i', sourcePath: file.path, fileName: name);
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('tg_test_');
    calls = [];
    forms = [];
    polls = [];
    texts = [];
    updates = [];
    channel = '$_channel';
    chat = {'id': _channel, 'title': 'Photos', 'linked_chat_id': _discussion};
    message = _message;
    fail = null;
    sendResponse = null;
    holdPoll = null;
    holdSend = null;
    botPoll = null;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    publisher = adapter();
    server.listen((request) async {
      final method = request.uri.pathSegments.last;
      final bot = request.uri.pathSegments.first;
      if (botPoll == null) {
        expect(request.uri.pathSegments, ['bot$_token', method]);
      }
      calls.add(method);
      final body = await utf8.decoder.bind(request).join();
      final query = request.uri.queryParameters;
      final content = request.headers.contentType;
      if (method.startsWith('get')) {
        expect(request.method, 'GET');
        if (method == 'getChat') expect(query, {'chat_id': channel});
        if (method == 'getUpdates') {
          polls.add(query);
          expect(query['timeout'], '0');
          expect(jsonDecode(query['allowed_updates']!), ['message']);
        }
      } else {
        expect(request.method, 'POST');
        if (method == 'sendMessage') {
          expect(content?.mimeType, 'application/json');
          texts.add(jsonDecode(body) as JsonMap);
        } else {
          expect(content?.mimeType, 'multipart/form-data');
          forms.add(_multipart(content!, body));
        }
      }
      if (method == 'sendMessage' && holdSend != null) {
        holdSend!();
        return;
      }
      if (method == 'getUpdates' && holdPoll != null) {
        holdPoll!();
        return;
      }
      final response = request.response;
      response.headers.contentType = ContentType.json;
      if (sendResponse != null && method.startsWith('send')) {
        response.statusCode = sendResponse!.$1;
        response.write(sendResponse!.$2);
      } else if (fail == method) {
        response.statusCode = method == 'getMe' || method == 'sendMessage'
            ? 401
            : 200;
        response.write(
          jsonEncode({
            'ok': false,
            'description': 'Rejected $_token ${Uri.encodeComponent(_token)}',
          }),
        );
      } else {
        final Object result = switch (method) {
          'getMe' => {'username': 'fine_bot'},
          'getChat' => chat,
          'getUpdates' when botPoll != null => await botPoll!(
            bot,
            query['offset'],
          ),
          'getUpdates' => updates.isEmpty ? <JsonMap>[] : updates.removeAt(0),
          'sendMessage' || 'sendPhoto' || 'sendDocument' => message,
          'sendMediaGroup' => List.generate(
            (jsonDecode(forms.last['media']!) as List<Object?>).length,
            (i) => {...message, 'message_id': 42 + i},
          ),
          _ => throw StateError('Unexpected method'),
        };
        response.write(jsonEncode({'ok': true, 'result': result}));
      }
      await response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await dir.delete(recursive: true);
  });

  test('getMe and getChat report the linked discussion', () async {
    channel = '@photos';
    final result = await adapter().testConnection();
    expect(result.ok, isTrue);
    expect(result.metadata, {
      'botUsername': 'fine_bot',
      'channelTitle': 'Photos',
      'discussionGroupId': '$_discussion',
    });
    expect(calls, ['getMe', 'getChat']);
  });

  test(
    'dynamic config is read per call, with optional channel and safe metadata',
    () async {
      channel = '';
      final dynamicPublisher = TelegramPublisher.dynamic(
        configProvider: () async =>
            TelegramPublisherConfig(botToken: _token, channelId: channel),
        apiBase: base(),
      );
      expect((await dynamicPublisher.testConnection()).metadata, {
        'botUsername': 'fine_bot',
      });
      channel = '@photos';
      chat['title'] = 'Echo $_token';
      final check = await dynamicPublisher.testConnection();
      expect(check.metadata['channelTitle'], 'Echo [REDACTED]');
      expect(calls, ['getMe', 'getMe', 'getChat']);
    },
  );

  test('one bot routes each job to its channel and discussion', () async {
    final client = TelegramPublisher.dynamic(
      configProvider: () => throw StateError('Expected job config'),
      configForJob: (job) async {
        final id = job.targets[_telegram]!.destinationId!;
        return TelegramPublisherConfig(
          botToken: _token,
          accountId: 'bot',
          destinationId: ' $id ',
          channelId: id == 'a' ? '-101' : '-102',
          discussionGroupId: id == 'a' ? '-201' : '-202',
        );
      },
      apiBase: base(),
      forwardPollTimeout: const Duration(seconds: 2),
    );
    for (final (id, chatId, group, update) in [
      ('a', -101, -201, 5),
      ('b', -102, -202, 9),
    ]) {
      message = {'message_id': 42};
      updates.add([_forward(update: update, channel: chatId, group: group)]);
      final destinations = <String?>[];
      final result = await client.publish(
        _job(photos: files(1), originals: true, destinationId: id),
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
      expect(result.commentStatus, CommentDeliveryStatus.delivered);
      expect(result.destinationId, id);
      expect(destinations, List.filled(4, id));
      expect(forms[forms.length - 2]['chat_id'], '$chatId');
      expect(forms.last['chat_id'], '$group');
      expect(
        forms.last['reply_parameters'],
        jsonEncode({'message_id': 100 + update}),
      );
    }
    expect(polls.map((q) => q['offset']), [null, '6', '6', '10']);
  });

  test(
    'retry sends to the saved channel even after its address changes',
    () async {
      final client = TelegramPublisher.dynamic(
        configProvider: () => throw StateError('unexpected default bot'),
        configForJob: (_) => TelegramPublisherConfig(
          botToken: _token,
          destinationId: 'local',
          channelId: '@changed',
        ),
        apiBase: base(),
      );
      final result = await client.publish(
        _job(destinationId: 'local', address: '@original'),
        CancelToken(),
      );
      expect(texts.single['chat_id'], '@original');
      expect(result.destinationId, 'local');
      expect(result.remotePostIds, ['42']);
    },
  );

  test(
    'legacy addresses bypass local channel lookups and never redirect',
    () async {
      final client = TelegramPublisher.dynamic(
        configProvider: () => throw StateError('unexpected default bot'),
        configForJob: (job) {
          final target = job.targets[_telegram]!;
          expect(target.destinationId, isNull);
          expect(target.destinationAddress, channel);
          expect(job.group.drafts[_telegram]!.telegramChannelId, isNull);
          return const TelegramPublisherConfig(
            botToken: _token,
            destinationId: 'new-local',
            channelId: '@changed',
          );
        },
        apiBase: base(),
      );
      for (final address in ['@original', '-10042', '12345']) {
        channel = address;
        for (final job in [
          _job(destinationId: address),
          _job(address: address, draftChannel: 'other'),
        ]) {
          final result = await client.publish(job, CancelToken());
          expect(result.status, PublishTargetStatus.published);
          expect(result.destinationId, address);
          expect(texts.last['chat_id'], address);
        }
      }
    },
  );

  test('replacing a bot token drops the cached forward and offset', () async {
    var token = _token;
    final client = TelegramPublisher.dynamic(
      configProvider: () => TelegramPublisherConfig(
        accountId: 'bot',
        botToken: token,
        channelId: channel,
        discussionGroupId: '$_discussion',
      ),
      apiBase: base(),
      forwardPollTimeout: const Duration(seconds: 2),
    );
    botPoll = (bot, offset) async =>
        offset == null ? [_forward(update: bot == 'bot$_token' ? 100 : 2)] : [];
    final photos = files(1);
    fail = 'sendDocument';
    final first = await client.publish(
      _job(photos: photos, originals: true),
      CancelToken(),
    );
    _expectPartial(first, 'tg_api_error');
    fail = null;
    token = '$_token-replaced';
    final retry = await client.publish(
      _job(photos: photos, originals: true, postId: first.remotePostId),
      CancelToken(),
    );
    expect(retry.commentStatus, CommentDeliveryStatus.delivered);
    expect(polls.map((q) => q['offset']), [null, '101', null, '3']);
    expect(forms.last['reply_parameters'], '{"message_id":102}');
  });

  for (final legacy in [false, true]) {
    test(
      'bots poll independently with identical post IDs (legacy: $legacy)',
      () async {
        final photos = files(1);
        final client = TelegramPublisher.dynamic(
          configProvider: () => throw StateError('Expected job config'),
          configForJob: (job) {
            final id = job.targets[_telegram]!.destinationId!;
            return TelegramPublisherConfig(
              botToken: '$_token-$id',
              accountId: legacy ? '' : id,
              channelId: channel,
              discussionGroupId: '$_discussion',
            );
          },
          apiBase: base(),
          forwardPollTimeout: const Duration(seconds: 3),
        );
        final bothPolling = Completer<void>();
        final offsets = <String, List<String?>>{};
        botPoll = (bot, offset) async {
          final id = bot == 'bot$_token-a' ? 'a' : 'b';
          (offsets[id] ??= []).add(offset);
          if (offset != null) return [];
          if (offsets.length == 2 && !bothPolling.isCompleted) {
            bothPolling.complete();
          }
          await bothPolling.future.timeout(const Duration(seconds: 2));
          return [_forward(update: id == 'a' ? 100 : 2)];
        };
        final results = await Future.wait([
          for (final id in ['a', 'b'])
            client.publish(
              _job(photos: photos, originals: true, destinationId: id),
              CancelToken(),
            ),
        ]);
        expect(offsets, {
          'a': [null, '101'],
          'b': [null, '3'],
        });
        expect(
          results.map((r) => r.commentStatus),
          everyElement(CommentDeliveryStatus.delivered),
        );
        expect(results.map((r) => r.destinationId), everyElement(channel));
        expect(
          forms
              .where((f) => f.containsKey('document'))
              .map((f) => f['reply_parameters']),
          unorderedEquals(['{"message_id":200}', '{"message_id":102}']),
        );
      },
    );
  }

  test('HTTP and Bot API failures never expose echoed secrets', () async {
    for (final method in ['getMe', 'getChat']) {
      fail = method;
      final check = await publisher.testConnection();
      expect(check.ok, isFalse);
      expect(check.messageSafe, isNot(contains(_token)));
      expect(check.messageSafe, isNot(contains(Uri.encodeComponent(_token))));
    }
    fail = 'sendMessage';
    channel = '@photos_${Uri.encodeComponent(_token)}';
    final result = await adapter().publish(_job(), CancelToken());
    expect(result.status, PublishTargetStatus.failed);
    expect(result.errorCode, 'tg_http_401');
    expect(result.remotePostId, isNull);
    expect(result.destinationId, isNull);
    expect(result.errorMessageSafe, isNotEmpty);
    for (final value in [
      result.errorMessageSafe,
      result.errorCode,
      result.detail,
    ]) {
      expect('$value', isNot(contains(_token)));
      expect('$value', isNot(contains(Uri.encodeComponent(_token))));
    }
  });

  for (final apply in [false, true]) {
    for (final strip in [false, true]) {
      test(
        'Telegram watermarks photos with originals opt-in $apply and GPS stripping $strip',
        () async {
          final core = RecordingExporter();
          final watermark = WatermarkConfig(
            mode: WatermarkMode.text,
            text: 'FP',
            applyToTelegramOriginals: apply,
          );
          final photos = files(11);
          _sparseFile(photos.first);
          for (var i = 0; i < 10; i++) {
            photos[i] = photos[i].copyWith(isCulled: true);
          }
          updates.add([_forward()]);
          final result = await adapter(core: core).publish(
            _job(
              photos: photos,
              originals: true,
              stripGps: strip,
              watermark: watermark,
            ),
            CancelToken(),
          );
          expect(result.status, PublishTargetStatus.published);
          expect(forms.first['photo'], 'export-2560');
          expect(
            forms.last['document'],
            apply || strip ? 'export-4096' : 'source-10',
          );
          expect(
            core.requests.map((r) => r.sourcePath),
            everyElement(photos.last.sourcePath),
          );
          expect(core.requests.map((r) => r.stripGps), everyElement(strip));
          expect(core.requests.map((r) => r.watermark), [
            if (apply || strip) apply ? watermark : null,
            watermark,
          ]);
        },
      );
    }
  }

  test('invalid marks fail before originals, export or HTTP', () async {
    final core = RecordingExporter();
    for (final mark in [
      const WatermarkConfig(mode: WatermarkMode.text, text: ' '),
      const WatermarkConfig(
        mode: WatermarkMode.png,
        logoPath: '/private/missing.png',
      ),
      const WatermarkConfig(
        mode: WatermarkMode.text,
        text: 'private',
        opacity: .01,
      ),
    ]) {
      final result = await adapter(core: core).publish(
        _job(
          photos: files(1),
          originals: true,
          stripGps: true,
          watermark: mark,
        ),
        CancelToken(),
      );
      expect(result.errorCode, 'watermark_invalid');
      expect(result.errorMessageSafe, isNot(contains('private')));
    }
    expect(core.requests, isEmpty);
    expect(calls, isEmpty);
  });

  test(
    'all culled with a caption and originals off never calls sendMessage',
    () async {
      final job = _job(
        photos: files(2).map((item) => item.copyWith(isCulled: true)).toList(),
        caption: 'Sunset',
        originals: false,
      );
      expect(job.hadMediaBeforeCulling, isTrue);
      expect(job.mediaItems, isEmpty);
      expect(job.group.mediaIds, isEmpty);
      final result = await publisher.publish(job, CancelToken());
      expect(result.status, PublishTargetStatus.failed);
      expect(result.errorCode, 'tg_photo_required');
      expect(calls, isEmpty);
    },
  );

  test('all culled without valid text fails before HTTP', () async {
    final result = await publisher.publish(
      _job(photos: [files(1).single.copyWith(isCulled: true)], caption: ' '),
      CancelToken(),
    );
    expect(result.status, PublishTargetStatus.failed);
    expect(calls, isEmpty);
  });

  test(
    'a photo target with no active files never sends its caption alone',
    () async {
      final job = _job(photos: files(1), originals: true);
      final run = PublishStateMachine.planInitialRun(
        job.group,
        runId: job.runId,
        now: DateTime.utc(2026),
      );
      final result = await publisher.publish(
        PublishJob(
          runId: job.runId,
          group: job.group,
          mediaItems: [job.mediaItems.single.copyWith(isCulled: true)],
          targets: run.targets,
        ),
        CancelToken(),
      );
      expect(result.errorCode, 'tg_photo_required');
      expect(calls, isEmpty);
    },
  );

  test('validates credentials, text and album size before HTTP', () async {
    for (final config in [
      const TelegramPublisherConfig(botToken: ' ', channelId: '@photos'),
      const TelegramPublisherConfig(botToken: _token, channelId: ' '),
    ]) {
      final invalid = TelegramPublisher(config: config, apiBase: base());
      expect(
        (await invalid.publish(_job(), CancelToken())).status,
        PublishTargetStatus.failed,
      );
    }
    final empty = await publisher.publish(_job(caption: '  '), CancelToken());
    expect(empty.errorCode, 'tg_empty_text');
    final album = await publisher.publish(
      _job(photos: files(11)),
      CancelToken(),
    );
    expect(album.errorCode, 'tg_too_many_photos');
    expect(calls, isEmpty);
  });

  test(
    'text posts use JSON and fall back to the configured public username',
    () async {
      channel = '@photos';
      message = {'message_id': 42};
      final progress = <(PublishTargetStatus, String?)>[];
      final result = await adapter().publish(
        _job(originals: true),
        CancelToken(),
        onProgress:
            (
              status, {
              detail,
              remotePostId,
              destinationId,
              remotePostIds,
              remoteUrl,
              isSandbox,
              commentStatus,
            }) {
              progress.add((status, detail));
            },
      );
      expect(progress, [
        (PublishTargetStatus.publishing, 'uploading'),
        (PublishTargetStatus.postActions, 'tg_posted'),
      ]);
      expect(result.destinationId, channel);
      expect(result.remotePostIds, ['42']);
      expect(calls, ['sendMessage']);
      expect(texts.single, {'chat_id': channel, 'text': 'Sunset'});
      expect(result.status, PublishTargetStatus.published);
      expect(result.remotePostId, '42');
      expect(result.remoteUrl, _url);
      expect(result.commentStatus, CommentDeliveryStatus.notApplicable);
      expect(result.detail, 'tg_posted');
    },
  );

  test(
    'single photo uses multipart with optional caption and returned username',
    () async {
      for (final caption in ['Sunset', '']) {
        final result = await publisher.publish(
          _job(photos: files(1), caption: caption),
          CancelToken(),
        );
        expect(result.status, PublishTargetStatus.published);
        expect(result.remoteUrl, _url);
        expect(result.commentStatus, CommentDeliveryStatus.notApplicable);
        expect(result.destinationId, channel);
        expect(result.remotePostIds, ['42']);
        expect(forms.last, {
          'chat_id': channel,
          if (caption.isNotEmpty) 'caption': caption,
          'photo': 'source-0',
        });
      }
      expect(calls, ['sendPhoto', 'sendPhoto']);
    },
  );

  test(
    'photo album retains all message IDs and captions only the first photo',
    () async {
      List<String>? confirmed;
      final result = await publisher.publish(
        _job(photos: files(3)),
        CancelToken(),
        onProgress:
            (
              status, {
              detail,
              remotePostId,
              destinationId,
              remotePostIds,
              remoteUrl,
              isSandbox,
              commentStatus,
            }) {
              if (status == PublishTargetStatus.postActions) {
                expect(destinationId, channel);
                confirmed = remotePostIds;
              }
            },
      );
      expect(result.remotePostIds, ['42', '43', '44']);
      expect(confirmed, result.remotePostIds);
      expect(result.destinationId, channel);
      expect(result.remotePostId, '42');
      expect(result.status, PublishTargetStatus.published);
      expect(calls, ['sendMediaGroup']);
      expect(forms.single, {
        'chat_id': channel,
        'media': jsonEncode([
          for (var i = 0; i < 3; i++)
            {
              'type': 'photo',
              'media': 'attach://photo$i',
              if (i == 0) 'caption': 'Sunset',
            },
        ]),
        for (var i = 0; i < 3; i++) 'photo$i': 'source-$i',
      });
    },
  );

  test(
    'saves the post before discovery, filters unrelated updates and acknowledges only the match',
    () async {
      channel = '@photos';
      updates.addAll([
        [
          _forward(update: 1, group: -1),
          _forward(update: 2, automatic: false),
          _forward(update: 3, channel: -2),
          _forward(update: 4, post: 41),
        ],
        [_forward(), _forward(update: 8)],
      ]);
      final progress = <(PublishTargetStatus, String?)>[];
      final result = await adapter(group: '').publish(
        _job(photos: files(1), originals: true),
        CancelToken(),
        onProgress:
            (
              status, {
              detail,
              remotePostId,
              destinationId,
              remotePostIds,
              remoteUrl,
              isSandbox,
              commentStatus,
            }) {
              progress.add((status, detail));
              if (detail == 'tg_waiting_forward') {
                expect(calls, ['sendPhoto']);
                expect(remotePostId, '42');
                expect(destinationId, channel);
                expect(remotePostIds, ['42']);
                expect(remoteUrl, _url);
              }
            },
      );
      expect(progress, [
        (PublishTargetStatus.preparingMedia, 'preparing_media'),
        (PublishTargetStatus.publishing, 'uploading'),
        (PublishTargetStatus.postActions, 'tg_waiting_forward'),
        (PublishTargetStatus.postActions, 'tg_uploading_originals'),
      ]);
      expect(result.status, PublishTargetStatus.published);
      expect(result.commentStatus, CommentDeliveryStatus.delivered);
      expect(result.detail, 'tg_posted');
      expect(calls, [
        'sendPhoto',
        'getChat',
        'getUpdates',
        'getUpdates',
        'getUpdates',
        'sendDocument',
      ]);
      expect(polls.map((q) => q['offset']), [null, '5', '8']);
      expect(forms.last, {
        'chat_id': '$_discussion',
        'reply_parameters': '{"message_id":107}',
        'document': 'source-0',
      });
    },
  );

  test(
    'legacy sender_chat on a confirmed post sends 12 documents as 10 + 2',
    () async {
      updates.add([_forward(legacy: 'sender_chat')]);
      final result = await publisher.publish(
        _job(photos: files(12), originals: true, postId: '42', url: _url),
        CancelToken(),
      );
      expect(result.commentStatus, CommentDeliveryStatus.delivered);
      expect(calls, [
        'getUpdates',
        'getUpdates',
        'sendMediaGroup',
        'sendMediaGroup',
      ]);
      for (final (index, count) in [10, 2].indexed) {
        expect(forms[index], {
          'chat_id': '$_discussion',
          'reply_parameters': '{"message_id":107}',
          'media': jsonEncode([
            for (var i = 0; i < count; i++)
              {'type': 'document', 'media': 'attach://doc$i'},
          ]),
          for (var i = 0; i < count; i++) 'doc$i': 'source-${index * 10 + i}',
        });
      }
    },
  );

  test('missing linked group preserves a confirmed post', () async {
    chat.remove('linked_chat_id');
    final result = await adapter(
      group: '',
    ).publish(_job(photos: files(1), originals: true), CancelToken());
    _expectPartial(result, 'tg_no_discussion_group');
    expect(calls, ['sendPhoto', 'getChat']);
  });

  test(
    'too-large originals fail before posting and stay partial on retry',
    () async {
      final photos = files(3);
      for (final (i, photo) in photos.indexed) {
        _sparseFile(photo, extraBytes: i == 1 ? 0 : 1);
      }
      photos[0] = photos[0].copyWith(fileName: '$_token.jpg');
      final result = await publisher.publish(
        _job(photos: photos, originals: true),
        CancelToken(),
      );
      expect(result.status, PublishTargetStatus.failed);
      expect(result.errorCode, 'tg_original_too_large');
      expect(result.errorMessageSafe, contains('50 MB'));
      expect(result.errorMessageSafe, contains('[REDACTED].jpg'));
      expect(result.errorMessageSafe, contains('photo2.jpg'));
      expect(result.errorMessageSafe, isNot(contains('photo1.jpg')));
      expect(result.errorMessageSafe, isNot(contains(_token)));
      final retry = await publisher.publish(
        _job(photos: photos, originals: true, postId: '42', url: _url),
        CancelToken(),
      );
      _expectPartial(retry, 'tg_original_too_large');
      expect(calls, isEmpty);
    },
  );

  test(
    'skip all oversized originals still publishes the photo without polling',
    () async {
      final photos = files(1);
      _sparseFile(photos.single);
      final core = RecordingExporter();
      final result = await adapter(core: core).publish(
        _job(photos: photos, originals: true, skip: true),
        CancelToken(),
      );
      expect(calls, ['sendPhoto']);
      expect(forms.single['photo'], 'export-2560');
      expect(result.status, PublishTargetStatus.published);
      expect(result.remotePostId, '42');
      expect(result.remoteUrl, _url);
      expect(result.commentStatus, CommentDeliveryStatus.notApplicable);
      expect(result.detail, 'tg_posted_oversized_skipped');
      expect(
        File(core.requests.single.outputPath).parent.existsSync(),
        isFalse,
      );
    },
  );

  test(
    'mixed sizes skip only oversized originals and allow legacy forward_from_chat',
    () async {
      final photos = files(2);
      _sparseFile(photos.first);
      updates.add([_forward(legacy: 'forward_from_chat')]);
      final result = await adapter(core: RecordingExporter()).publish(
        _job(photos: photos, originals: true, skip: true),
        CancelToken(),
      );
      expect(calls, [
        'sendMediaGroup',
        'getUpdates',
        'getUpdates',
        'sendDocument',
      ]);
      expect(forms.last['document'], 'source-1');
      expect(result.commentStatus, CommentDeliveryStatus.delivered);
    },
  );

  test(
    'GPS stripping follows the group setting and both temporary batches are cleaned on failure',
    () async {
      final photos = [
        files(1).single.copyWith(exif: const ExifSummary(hasGps: true)),
      ];
      for (final strip in [true, false]) {
        final core = RecordingExporter();
        updates.add([_forward()]);
        fail = 'sendDocument';
        final result = await adapter(core: core).publish(
          _job(photos: photos, originals: true, stripGps: strip),
          CancelToken(),
        );
        _expectPartial(result, 'tg_api_error');
        expect(forms.last['document'], strip ? 'export-4096' : 'source-0');
        expect(
          core.requests.map((r) => r.stripGps),
          strip ? [true, true] : [false],
        );
        for (final request in core.requests) {
          expect(File(request.outputPath).parent.existsSync(), isFalse);
        }
      }
    },
  );

  test(
    'forward timeout preserves the post and retry only polls and replies',
    () async {
      final photos = files(1);
      final client = adapter(
        timeout: const Duration(milliseconds: 200),
        interval: const Duration(seconds: 1),
      );
      final first = await client.publish(
        _job(photos: photos, originals: true),
        CancelToken(),
      );
      _expectPartial(first, 'tg_forward_timeout');
      expect(first.detail, 'tg_comment_timeout');
      expect(calls, ['sendPhoto', 'getUpdates']);
      calls.clear();
      updates.add([_forward()]);
      final retry = await client.publish(
        _job(
          photos: photos,
          originals: true,
          postId: first.remotePostId,
          url: first.remoteUrl,
        ),
        CancelToken(),
      );
      expect(retry.status, PublishTargetStatus.published);
      expect(retry.commentStatus, CommentDeliveryStatus.delivered);
      expect(calls, ['getUpdates', 'getUpdates', 'sendDocument']);
    },
  );

  test(
    'failed document retries use the cached forward until delivery',
    () async {
      final photos = files(1);
      updates.add([_forward()]);
      fail = 'sendDocument';
      final first = await publisher.publish(
        _job(photos: photos, originals: true),
        CancelToken(),
      );
      _expectPartial(first, 'tg_api_error');
      expect(first.errorMessageSafe, isNot(contains(_token)));
      expect('${first.detail}', isNot(contains(_token)));
      expect(calls, ['sendPhoto', 'getUpdates', 'getUpdates', 'sendDocument']);
      calls.clear();
      fail = null;
      final retryJob = _job(
        photos: photos,
        originals: true,
        postId: first.remotePostId,
        url: first.remoteUrl,
      );
      final retry = await publisher.publish(retryJob, CancelToken());
      expect(calls, ['sendDocument']);
      expect(forms.last['reply_parameters'], '{"message_id":107}');
      expect(retry.status, PublishTargetStatus.published);
      expect(retry.commentStatus, CommentDeliveryStatus.delivered);
      calls.clear();
      updates.add([_forward(update: 9)]);
      await publisher.publish(retryJob, CancelToken());
      expect(calls, ['getUpdates', 'getUpdates', 'sendDocument']);
      expect(forms.last['reply_parameters'], '{"message_id":109}');
    },
  );

  test('the forward deadline also bounds an unresponsive getUpdates', () async {
    holdPoll = () {};
    final result = await adapter(timeout: const Duration(milliseconds: 200))
        .publish(_job(photos: files(1), originals: true), CancelToken())
        .timeout(const Duration(seconds: 3));
    _expectPartial(result, 'tg_forward_timeout');
    expect(result.detail, 'tg_comment_timeout');
    expect(calls, ['sendPhoto', 'getUpdates']);
  });

  test(
    'cancellation while polling preserves the post and stops polling',
    () async {
      final cancel = CancelToken();
      holdPoll = cancel.cancel;
      final result = await publisher.publish(
        _job(photos: files(1), originals: true),
        cancel,
      );
      _expectPartial(result, 'cancelled');
      expect(result.detail, 'tg_comment_timeout');
      expect(calls, ['sendPhoto', 'getUpdates']);
    },
  );

  test('confirmed text or photo targets never resend the main post', () async {
    for (final count in [0, 1, 3]) {
      final result = await publisher.publish(
        _job(photos: files(count), postId: '42', url: _url),
        CancelToken(),
      );
      expect(result.remotePostId, '42');
      expect(result.status, PublishTargetStatus.published);
    }
    expect(calls, isEmpty);
  });

  test(
    'an interrupted send retains the attempted channel for reconciliation',
    () async {
      final cancel = CancelToken();
      holdSend = cancel.cancel;
      final result = await publisher.publish(_job(), cancel);
      expect(result.errorCode, 'outcome_unknown');
      expect(result.remotePostId, isNull);
      expect(result.destinationId, channel);
    },
  );

  for (final (count, status, body) in [
    (0, 200, '{'),
    (0, 200, '{"ok":true,"result":{}}'),
    (0, 200, '[]'),
    (0, 503, '{"ok":false}'),
    (1, 200, '{}'),
    (2, 200, '{"ok":true,"result":[{"message_id":1},{}]}'),
    (2, 200, '{"ok":true,"result":[{"message_id":1},null]}'),
    (2, 200, '{"ok":true,"result":[{"message_id":1}]}'),
  ]) {
    test(
      'Telegram treats $status $body for $count photos as unconfirmed',
      () async {
        sendResponse = (status, body);
        final result = await publisher.publish(
          _job(photos: files(count)),
          CancelToken(),
        );
        expect(result.errorCode, 'outcome_unknown');
        expect(result.status, PublishTargetStatus.failed);
        expect(result.destinationId, channel);
        expect(result.remotePostId, isNull);
        expect(result.remotePostIds, isEmpty);
        expect(calls, hasLength(1));
      },
    );
  }

  test('sendMessage timeout requires confirmation for a retry', () async {
    holdSend = () {};
    final result = await adapter(
      requestTimeout: const Duration(milliseconds: 300),
    ).publish(_job(), CancelToken());
    expect(calls, ['sendMessage']);
    expect(result.errorCode, 'outcome_unknown');
  });

  test('missing confirmation IDs fail safely even on HTTP success', () async {
    message = {'message_id': _token};
    final destinations = <String?>[];
    final result = await publisher.publish(
      _job(photos: files(1)),
      CancelToken(),
      onProgress:
          (
            status, {
            detail,
            remotePostId,
            destinationId,
            remotePostIds,
            remoteUrl,
            isSandbox,
            commentStatus,
          }) {
            destinations.add(destinationId);
          },
    );
    expect(destinations, [null, null]);
    expect(result.destinationId, channel);
    expect(result.errorCode, 'outcome_unknown');
    expect(result.status, PublishTargetStatus.failed);
    expect(result.remotePostId, isNull);
    expect(result.errorMessageSafe, isNot(contains(_token)));
    expect(calls, ['sendPhoto']);
  });
}

void _sparseFile(MediaItem item, {int extraBytes = 1}) {
  final file = File(item.sourcePath).openSync(mode: FileMode.write);
  try {
    file.truncateSync(PlatformRules.telegramMaxFileSizeBytes + extraBytes);
  } finally {
    file.closeSync();
  }
}
