import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:finepost_domain/finepost_domain.dart';
import 'package:path/path.dart' as p;

import 'analytics.dart';
import 'media_preparer.dart';
import 'platform_http.dart';
import 'publisher_key.dart';

part 'telegram_analytics_provider.dart';

final class TelegramPublisherConfig {
  const TelegramPublisherConfig({
    required this.botToken,
    this.accountId = '',
    this.destinationId = '',
    this.channelId = '',
    this.discussionGroupId = '',
  });

  final String botToken;
  final String accountId;
  final String destinationId;
  final String channelId;
  final String discussionGroupId;

  String _safe(String value) =>
      SecretSanitizer.redact(value, knownSecrets: [botToken]);
}

final class _TelegramBotPollState {
  final forwards = <String, ({int group, int message})>{};
  int? lastUpdateOffset;
  Future<void> pollChain = Future<void>.value();
}

final class TelegramPublisher implements PlatformPublisher {
  TelegramPublisher({
    required TelegramPublisherConfig config,
    Uri? apiBase,
    this.httpClient = const PlatformHttpClient(),
    this.mediaPreparer = const PublishMediaPreparer(),
    this.requestTimeout = PlatformHttpClient.defaultTimeout,
    this.uploadTimeout = PlatformHttpClient.defaultUploadTimeout,
    this.forwardPollTimeout = const Duration(seconds: 28),
    this.forwardPollInterval = const Duration(milliseconds: 1200),
  }) : apiBase = apiBase ?? Uri.parse('https://api.telegram.org'),
       _configForJob = null,
       _configProvider = (() => config);

  TelegramPublisher.dynamic({
    required FutureOr<TelegramPublisherConfig> Function() configProvider,
    FutureOr<TelegramPublisherConfig> Function(PublishJob job)? configForJob,
    Uri? apiBase,
    this.httpClient = const PlatformHttpClient(),
    this.mediaPreparer = const PublishMediaPreparer(),
    this.requestTimeout = PlatformHttpClient.defaultTimeout,
    this.uploadTimeout = PlatformHttpClient.defaultUploadTimeout,
    this.forwardPollTimeout = const Duration(seconds: 28),
    this.forwardPollInterval = const Duration(milliseconds: 1200),
  }) : apiBase = apiBase ?? Uri.parse('https://api.telegram.org'),
       _configForJob = configForJob,
       _configProvider = configProvider;

  final FutureOr<TelegramPublisherConfig> Function() _configProvider;
  final FutureOr<TelegramPublisherConfig> Function(PublishJob job)?
  _configForJob;
  final Uri apiBase;
  final PlatformHttpClient httpClient;
  final PublishMediaPreparer mediaPreparer;
  final Duration requestTimeout;
  final Duration uploadTimeout;
  final Duration forwardPollTimeout;
  final Duration forwardPollInterval;
  final _botStates = <String, _TelegramBotPollState>{};

  @override
  PlatformKind get kind => PlatformKind.telegram;

  Uri _endpoint(TelegramPublisherConfig config) {
    final token = config.botToken.trim();
    if (token.isEmpty) {
      throw const _Failure('tg_missing_token', 'Enter a bot token');
    }
    return appendUriSegments(apiBase, ['bot$token']);
  }

  @override
  Future<ConnectionCheckResult> testConnection() async {
    var config = const TelegramPublisherConfig(botToken: '');
    try {
      config = await _configProvider();
      final base = _endpoint(config);
      final bot = await _get<JsonMap>(base, 'getMe');
      final username = _requiredText(bot['username']);
      final metadata = {'botUsername': config._safe(username)};
      if (config.channelId.trim().isNotEmpty) {
        final chat = await _get<JsonMap>(
          base,
          'getChat',
          query: {'chat_id': config.channelId.trim()},
        );
        metadata['channelTitle'] = config._safe(_requiredText(chat['title']));
        if (_id(chat['linked_chat_id']) case final id?) {
          metadata['discussionGroupId'] = config._safe('$id');
        }
      }
      return ConnectionCheckResult(
        ok: true,
        messageSafe: config._safe('@$username connected'),
        metadata: metadata,
      );
    } catch (error) {
      return ConnectionCheckResult(
        ok: false,
        messageSafe: config._safe(_failure(error).message),
      );
    }
  }

  @override
  Future<PlatformPublishResult> publish(
    PublishJob job,
    CancelToken cancelToken, {
    LegacyPublishProgressCallback? onProgress,
  }) async {
    final existingTarget = job.targets[kind];
    final group = job.group;
    final draft = group.drafts[kind];
    final items = activeMediaItems(job.mediaItems);
    var postIds = existingTarget?.effectiveRemotePostIds ?? const <String>[];
    var postId = postIds.firstOrNull;
    String? destination;
    var url = existingTarget?.remoteUrl;
    var config = const TelegramPublisherConfig(botToken: '');
    String? channelKey;
    PreparedMediaBatch? originals;
    PreparedMediaBatch? photos;

    void progress(PublishTargetStatus status, String detail) {
      onProgress?.call(
        status,
        detail: config._safe(detail),
        remotePostId: postId == null ? null : config._safe(postId),
        destinationId: postId == null ? channelKey : destination,
        remotePostIds: postIds,
        remoteUrl: url,
      );
    }

    try {
      if (items.isEmpty &&
          (job.hadMediaBeforeCulling ||
              group.mediaIds.isNotEmpty ||
              group.coverMediaId != null ||
              existingTarget?.commentStatus == CommentDeliveryStatus.pending)) {
        throw const _Failure('tg_photo_required', 'Select a photo to publish');
      }
      final legacy = existingTarget?.legacyTelegramAddress;
      final saved = existingTarget?.destinationAddress?.trim() ?? '';
      final address = saved.isNotEmpty ? saved : legacy;
      // Neither a raw address nor a newer draft is a local key for this retry.
      final addressOnly =
          address != null &&
          (legacy != null || existingTarget?.destinationId == null);
      final resolverJob = addressOnly && _configForJob != null
          ? PublishJob(
              runId: job.runId,
              group: group.copyWith(
                drafts: {
                  ...group.drafts,
                  if (draft != null)
                    kind: draft.copyWith(telegramChannelId: null),
                },
              ),
              mediaItems: items,
              hadMediaBeforeCulling: job.hadMediaBeforeCulling,
              targets: {
                ...job.targets,
                kind: existingTarget!.copyWith(
                  destinationId: null,
                  destinationAddress: address,
                ),
              },
              skipOversizedTelegramOriginals:
                  job.skipOversizedTelegramOriginals,
            )
          : job;
      config = await (_configForJob?.call(resolverJob) ?? _configProvider());
      final accountId = publisherAccountId(
        config.accountId,
        existingTarget?.accountId ?? draft?.accountId,
      );
      final base = _endpoint(config);
      final key = address == null
          ? config.destinationId.trim()
          : existingTarget?.destinationId?.trim() ?? address;
      if (key.isNotEmpty) channelKey = config._safe(key);
      final channel = address ?? config.channelId.trim();
      destination =
          channelKey ?? (channel.isEmpty ? null : config._safe(channel));
      postIds = List.unmodifiable(postIds.map(config._safe));
      if (channel.isEmpty) {
        throw const _Failure('tg_missing_channel', 'Enter a channel ID');
      }
      if (cancelToken.isCancelled) throw _cancelled;
      final caption = draft?.caption.trim() ?? '';
      if (postId == null && items.isEmpty && caption.isEmpty) {
        throw const _Failure('tg_empty_text', 'Enter a message');
      }
      if (postId == null && items.length > 10) {
        throw const _Failure(
          'tg_too_many_photos',
          'Telegram albums allow at most 10 photos',
        );
      }

      final eligible = <PreparedMediaFile>[];
      final photoItems = items.where((item) => !item.isVideo).toList();
      if (photoItems.isNotEmpty && group.tgAttachOriginals) {
        if (postId == null) {
          await mediaPreparer.validateWatermark(group.watermarkOverride);
        }
        originals = await mediaPreparer.prepareForTelegramOriginals(
          photoItems,
          watermark: group.watermarkOverride,
          stripGps: group.stripGps,
          cancelToken: cancelToken,
        );
        final oversized = <String>[];
        for (final file in originals.files) {
          if (file.fileSizeBytes > PlatformRules.telegramMaxFileSizeBytes) {
            oversized.add(p.basename(file.media.fileName));
          } else {
            eligible.add(file);
          }
        }
        if (oversized.isNotEmpty && !job.skipOversizedTelegramOriginals) {
          throw _Failure(
            'tg_original_too_large',
            'Originals exceed the 50 MB limit: ${oversized.join(', ')}',
          );
        }
      }

      var channelId = int.tryParse(channel);
      if (postId == null) {
        if (items.isNotEmpty) {
          progress(PublishTargetStatus.preparingMedia, 'preparing_media');
          photos = await mediaPreparer.prepareForTelegramPhotos(
            items,
            watermark: group.watermarkOverride,
            stripGps: group.stripGps,
            cancelToken: cancelToken,
          );
        }
        progress(PublishTargetStatus.publishing, 'uploading');
        final List<JsonMap> messages;
        try {
          messages = photos == null
              ? [
                  _result<JsonMap>(
                    await httpClient.postJson(
                      uri: appendUriSegments(base, ['sendMessage']),
                      body: {'chat_id': channel, 'text': caption},
                      cancelToken: cancelToken,
                      timeout: requestTimeout,
                    ),
                    finalSubmit: true,
                  ),
                ]
              : await _upload(
                  base,
                  channel,
                  photos.files,
                  cancelToken,
                  caption: caption,
                );
          // Validate the entire album before committing even the first ID.
          postIds = List.unmodifiable(
            messages.map((m) => config._safe('${_messageId(m)}')),
          );
          postId = postIds.first;
        } on PlatformHttpException {
          throw _outcomeUnknown;
        } on FormatException {
          throw _outcomeUnknown;
        } on _Failure catch (error) {
          if (error == _invalidResponse) throw _outcomeUnknown;
          rethrow;
        }
        if (messages.first['chat'] case final JsonMap chat) {
          channelId = _id(chat['id']) ?? channelId;
          url = _postUrl(chat['username'], postId);
        }
      }
      if (channel.startsWith('@')) {
        url ??= _postUrl(channel.substring(1), postId);
      }
      if (url != null) url = config._safe(url);

      if (eligible.isNotEmpty) {
        // Persist the confirmed post before any fallible discussion work.
        progress(PublishTargetStatus.postActions, 'tg_waiting_forward');
        final messageId = int.tryParse(postId);
        if (messageId == null || messageId <= 0) throw _invalidResponse;
        var discussion = channel == config.channelId.trim()
            ? int.tryParse(config.discussionGroupId.trim())
            : null;
        if (channelId == null || discussion == null) {
          final chat = await _get<JsonMap>(
            base,
            'getChat',
            query: {'chat_id': channel},
            cancelToken: cancelToken,
          );
          channelId ??= _id(chat['id']);
          discussion ??= _id(chat['linked_chat_id']);
          url ??= _postUrl(chat['username'], postId);
          if (url != null) url = config._safe(url);
        }
        if (discussion == null) {
          throw const _Failure(
            'tg_no_discussion_group',
            'No discussion group is linked to this channel',
          );
        }
        if (channelId == null) throw _invalidResponse;
        final key = '$channelId:$messageId';
        final state = _botStates.putIfAbsent(
          publisherKey(accountId, [config.botToken.trim()]),
          _TelegramBotPollState.new,
        );
        final forwardId = await _waitForForward(
          state,
          base,
          key,
          discussion,
          cancelToken,
        );
        progress(PublishTargetStatus.postActions, 'tg_uploading_originals');
        for (var start = 0; start < eligible.length; start += 10) {
          await _upload(
            base,
            '$discussion',
            eligible.sublist(start, math.min(start + 10, eligible.length)),
            cancelToken,
            replyTo: forwardId,
          );
        }
        state.forwards.remove(key);
      } else {
        progress(PublishTargetStatus.postActions, 'tg_posted');
      }

      return PlatformPublishResult(
        platform: kind,
        status: PublishTargetStatus.published,
        remotePostId: config._safe(postId),
        destinationId: destination,
        remotePostIds: postIds,
        remoteUrl: url,
        commentStatus: eligible.isEmpty
            ? CommentDeliveryStatus.notApplicable
            : CommentDeliveryStatus.delivered,
        detail: config._safe(
          originals != null && eligible.isEmpty
              ? 'tg_posted_oversized_skipped'
              : 'tg_posted',
        ),
      );
    } catch (error) {
      final failure = _failure(error);
      return PlatformPublishResult(
        platform: kind,
        status: postId == null
            ? PublishTargetStatus.failed
            : PublishTargetStatus.partialFailed,
        remotePostId: postId == null ? null : config._safe(postId),
        destinationId: postId != null || failure.code == 'outcome_unknown'
            ? destination
            : null,
        remotePostIds: postIds,
        remoteUrl: url == null ? null : config._safe(url),
        commentStatus: postId == null
            ? CommentDeliveryStatus.notApplicable
            : CommentDeliveryStatus.failed,
        errorCode: config._safe(failure.code),
        errorMessageSafe: config._safe(failure.message),
        detail: failure.detail == null ? null : config._safe(failure.detail!),
      );
    } finally {
      await photos?.cleanup();
      await originals?.cleanup();
    }
  }

  Future<List<JsonMap>> _upload(
    Uri base,
    String chat,
    List<PreparedMediaFile> files,
    CancelToken cancelToken, {
    String caption = '',
    int? replyTo,
  }) async {
    final album = files.length > 1;
    for (final file in files) {
      if (file.fileSizeBytes > PlatformRules.telegramMaxFileBytes) {
        throw _Failure(
          file.media.isVideo
              ? 'telegram_video_too_large'
              : 'tg_original_too_large',
          'Telegram files must be 50 MiB or smaller',
        );
      }
    }
    String type(int index) => replyTo != null
        ? 'document'
        : files[index].media.isVideo
        ? 'video'
        : 'photo';
    final method = album
        ? 'sendMediaGroup'
        : switch (type(0)) {
            'document' => 'sendDocument',
            'video' => 'sendVideo',
            _ => 'sendPhoto',
          };
    String field(int index) => !album
        ? type(index)
        : replyTo != null
        ? 'doc$index'
        : '${type(index)}$index';
    Map<String, Object> videoFields(PreparedMediaFile file) => {
      'supports_streaming': true,
      'duration': math.max(1, (file.durationMs! / 1000).round()),
      if (file.width > 0) 'width': file.width,
      if (file.height > 0) 'height': file.height,
    };
    final response = await httpClient.postMultipart(
      uri: appendUriSegments(base, [method]),
      fields: {
        'chat_id': chat,
        if (replyTo != null)
          'reply_parameters': jsonEncode({'message_id': replyTo}),
        if (!album && type(0) == 'video')
          ...videoFields(
            files.single,
          ).map((key, value) => MapEntry(key, value.toString())),
        if (!album && caption.isNotEmpty) 'caption': caption,
        if (album)
          'media': jsonEncode([
            for (var i = 0; i < files.length; i++)
              {
                'type': type(i),
                if (type(i) == 'video') ...videoFields(files[i]),
                if (files[i].posterPath != null)
                  'thumbnail': 'attach://thumb$i',
                'media': 'attach://${field(i)}',
                if (i == 0 && caption.isNotEmpty) 'caption': caption,
              },
          ]),
      },
      files: [
        for (final (i, file) in files.indexed)
          MultipartFilePart(
            fieldName: field(i),
            filePath: file.filePath,
            fileName: file.fileName,
            contentType: file.contentType,
          ),
        for (final (i, file) in files.indexed)
          if (file.posterPath case final poster?)
            MultipartFilePart(
              fieldName: album ? 'thumb$i' : 'thumbnail',
              filePath: poster,
              fileName: 'cover.jpg',
              contentType: 'image/jpeg',
            ),
      ],
      cancelToken: cancelToken,
      timeout: uploadTimeout,
    );
    final results = album
        ? _result<List<Object?>>(response, finalSubmit: replyTo == null)
        : [_result<JsonMap>(response, finalSubmit: replyTo == null)];
    if (results.length != files.length || results.any((r) => r is! JsonMap)) {
      throw _invalidResponse;
    }
    final messages = results.cast<JsonMap>();
    if (replyTo != null) {
      for (final message in messages) {
        _messageId(message);
      }
    }
    return messages;
  }

  Future<T> _get<T>(
    Uri base,
    String method, {
    Map<String, String>? query,
    CancelToken? cancelToken,
    Duration? timeout,
  }) async => _result<T>(
    await httpClient.send(
      method: 'GET',
      uri: appendUriSegments(base, [method], query),
      cancelToken: cancelToken,
      timeout: timeout ?? requestTimeout,
    ),
  );

  Future<int> _waitForForward(
    _TelegramBotPollState state,
    Uri base,
    String key,
    int discussion,
    CancelToken cancelToken,
  ) async {
    final clock = Stopwatch()..start();
    Duration remaining() => forwardPollTimeout - clock.elapsed;

    Future<void> pollOnce() {
      final run = state.pollChain.then((_) async {
        // Another concurrent publish may have already cached our forward.
        final cached = state.forwards[key];
        if (cached != null && cached.group == discussion) return;
        final left = remaining();
        if (left <= Duration.zero || cancelToken.isCancelled) return;
        final updates = await _get<List<Object?>>(
          base,
          'getUpdates',
          query: {
            'timeout': '0',
            'allowed_updates': '["message"]',
            if (state.lastUpdateOffset != null)
              'offset': '${state.lastUpdateOffset}',
          },
          cancelToken: cancelToken,
          timeout: left < requestTimeout ? left : requestTimeout,
        );
        var matchedThisPoll = false;
        for (final update in updates) {
          if (update is! JsonMap) continue;
          final id = update['update_id'];
          if (id is! int ||
              (state.lastUpdateOffset != null &&
                  id < state.lastUpdateOffset!)) {
            continue;
          }
          state.lastUpdateOffset = id + 1;
          final message = update['message'];
          if (message is! JsonMap) continue;
          final extracted = _extractAutomaticForward(message);
          if (extracted != null) {
            final extractedKey = '${extracted.channel}:${extracted.post}';
            state.forwards[extractedKey] = (
              group: extracted.group,
              message: extracted.forwardMessage,
            );
            if (extractedKey == key && extracted.group == discussion) {
              matchedThisPoll = true;
              break;
            }
          }
        }
        if (matchedThisPoll) {
          final ackLeft = remaining();
          if (ackLeft > Duration.zero && !cancelToken.isCancelled) {
            try {
              await _get<List<Object?>>(
                base,
                'getUpdates',
                query: {
                  'timeout': '0',
                  'allowed_updates': '["message"]',
                  'offset': '${state.lastUpdateOffset}',
                },
                cancelToken: cancelToken,
                timeout: ackLeft < requestTimeout ? ackLeft : requestTimeout,
              );
            } catch (_) {
              // Forward IDs are already cached; best-effort ack only.
            }
          }
        }
      });
      state.pollChain = run.catchError((Object _) {});
      return run;
    }

    try {
      while (!cancelToken.isCancelled && remaining() > Duration.zero) {
        final hitBefore = state.forwards[key];
        if (hitBefore != null && hitBefore.group == discussion) {
          return hitBefore.message;
        }
        await pollOnce();
        final hitAfter = state.forwards[key];
        if (hitAfter != null && hitAfter.group == discussion) {
          return hitAfter.message;
        }
        final left = remaining();
        if (left <= Duration.zero) break;
        await cancellableDelay(
          left < forwardPollInterval ? left : forwardPollInterval,
          cancelToken,
        );
      }
    } on PlatformHttpException catch (error) {
      if (!error.isCancelled && error.code != PlatformHttpErrorCode.timeout) {
        rethrow;
      }
    }
    if (cancelToken.isCancelled) {
      throw const _Failure(
        'cancelled',
        'Publish cancelled',
        'tg_comment_timeout',
      );
    }
    throw _forwardTimeout;
  }
}

({int group, int channel, int post, int forwardMessage})?
_extractAutomaticForward(JsonMap message) {
  if (message['is_automatic_forward'] != true) return null;
  final group = _chatId(message['chat']);
  final forwardMessage = _id(message['message_id']);
  if (group == null || forwardMessage == null || forwardMessage <= 0) {
    return null;
  }
  final origin = message['forward_origin'];
  if (origin is JsonMap && origin['type'] == 'channel') {
    final channel = _chatId(origin['chat']);
    final post = _id(origin['message_id']);
    if (channel != null && post != null && post > 0) {
      return (
        group: group,
        channel: channel,
        post: post,
        forwardMessage: forwardMessage,
      );
    }
  }
  final legacyPost = _id(message['forward_from_message_id']);
  final legacyChannel =
      _chatId(message['forward_from_chat']) ?? _chatId(message['sender_chat']);
  if (legacyChannel != null && legacyPost != null && legacyPost > 0) {
    return (
      group: group,
      channel: legacyChannel,
      post: legacyPost,
      forwardMessage: forwardMessage,
    );
  }
  return null;
}

int? _chatId(Object? chat) => chat is JsonMap ? _id(chat['id']) : null;

int? _id(Object? value) => switch (value) {
  final int id => id,
  final String id => int.tryParse(id),
  _ => null,
};

int _messageId(JsonMap message) {
  final id = _id(message['message_id']);
  if (id == null || id <= 0) throw _invalidResponse;
  return id;
}

String _requiredText(Object? value) {
  if (value is! String || value.trim().isEmpty) throw _invalidResponse;
  return value.trim();
}

String? _postUrl(Object? username, String id) =>
    username is String && RegExp(r'^[A-Za-z0-9_]+$').hasMatch(username)
    ? 'https://t.me/$username/$id'
    : null;

T _result<T>(PlatformHttpResponse response, {bool finalSubmit = false}) {
  if (finalSubmit && response.isServerError) throw _outcomeUnknown;
  if (!response.isSuccess) {
    throw _Failure(
      'tg_http_${response.statusCode}',
      safeHttpStatusMessage(response.statusCode),
    );
  }
  final body = response.decodeJsonObject();
  if (body['ok'] != true) {
    if (finalSubmit) throw _outcomeUnknown;
    throw const _Failure('tg_api_error', 'Telegram rejected the request');
  }
  final result = body['result'];
  if (result is! T) throw _invalidResponse;
  return result;
}

final class _Failure implements Exception {
  const _Failure(this.code, this.message, [this.detail]);
  final String code;
  final String message;
  final String? detail;
}

const _invalidResponse = _Failure(
  'tg_invalid_response',
  'Invalid Telegram response',
);
const _outcomeUnknown = _Failure(
  'outcome_unknown',
  'Could not confirm the Telegram post. Check the channel before retrying',
);
const _cancelled = _Failure('cancelled', 'Publish cancelled');
const _forwardTimeout = _Failure(
  'tg_forward_timeout',
  'Timed out waiting for the discussion message',
  'tg_comment_timeout',
);

_Failure _failure(Object error) => switch (error) {
  _Failure() => error,
  MediaPreparationException() => _Failure(error.code, error.messageSafe),
  PlatformHttpException() => _Failure(error.code.name, error.messageSafe),
  FormatException() => _invalidResponse,
  _ => const _Failure('tg_error', 'Telegram request failed'),
};
