import 'dart:async';
import 'dart:io';

import 'package:finepost_domain/finepost_domain.dart';

import 'analytics.dart';
import 'media_preparer.dart';
import 'platform_http.dart';
import 'publisher_key.dart';
import 'shared_refresh.dart';

part 'instagram_analytics_provider.dart';

final class InstagramPublisherConfig {
  const InstagramPublisherConfig({
    required this.accessToken,
    this.userId = '',
    this.accountId = '',
    this.authMode = InstagramAuthMode.instagramLogin,
    this.tokenExpiresAt,
    this.credentialGeneration = 0,
    this.onTokenRefreshed,
  });

  final String accessToken;
  final String userId;
  final String accountId;
  final InstagramAuthMode authMode;
  bool get supportsTokenRefresh => authMode == InstagramAuthMode.instagramLogin;
  final DateTime? tokenExpiresAt;
  final int credentialGeneration;
  final InstagramTokenRefreshCallback? onTokenRefreshed;

  InstagramPublisherConfig _boundTo(String? requested) {
    final id = publisherAccountId(accountId, requested);
    if (id == accountId) return this;
    return InstagramPublisherConfig(
      accountId: id,
      userId: userId,
      authMode: authMode,
      accessToken: accessToken,
      tokenExpiresAt: tokenExpiresAt,
      credentialGeneration: credentialGeneration,
      onTokenRefreshed: onTokenRefreshed,
    );
  }
}

typedef InstagramTokenRefreshCallback =
    Future<void> Function(String accessToken, DateTime? expiresAt);

typedef InstagramAccountTokenRefreshCallback =
    Future<void> Function(
      String accountId,
      String accessToken,
      DateTime? expiresAt,
    );

/// Share between publishing and analytics for the same credential store.
final class InstagramRefreshCoordinator {
  final _inFlight =
      SharedRefresh<
        (String, InstagramAuthMode, int),
        ({String accessToken, DateTime? expiresAt})
      >();
}

const _instagramOrigin = 'https://graph.instagram.com';
const _instagramGraph = '$_instagramOrigin/v22.0';
const _facebookGraph = 'https://graph.facebook.com/v22.0';

mixin _InstagramApi {
  InstagramRefreshCoordinator get refreshCoordinator;
  PlatformHttpClient get httpClient;
  Duration get requestTimeout;
  DateTime Function() get clock;
  InstagramTokenRefreshCallback? get onTokenRefreshed;
  InstagramAccountTokenRefreshCallback? get onAccountTokenRefreshed => null;
  Uri get apiBase;
  Uri get facebookApiBase;

  Uri apiBaseFor(InstagramPublisherConfig config) => switch (config.authMode) {
    InstagramAuthMode.instagramLogin => apiBase,
    InstagramAuthMode.facebookBusinessSystemUser => facebookApiBase,
  };

  Uri get refreshApiBase;
  Duration get tokenRefreshWindow => const Duration(days: 7);

  Future<({String accessToken, DateTime? expiresAt})> refreshAccessToken(
    InstagramPublisherConfig config, {
    CancelToken? cancelToken,
  }) {
    if (!config.supportsTokenRefresh) {
      return Future.error(
        const _Failure(
          'ig_refresh_unsupported',
          'Instagram token refresh is not supported for Unified Login',
        ),
      );
    }
    final key = (
      publisherKey(config.accountId, [config.accessToken.trim()]),
      config.authMode,
      config.credentialGeneration,
    );
    return refreshCoordinator._inFlight.run(
      key,
      cancelToken,
      _cancelled,
      (token) => _refreshAccessTokenImpl(config, cancelToken: token),
    );
  }

  Future<({String accessToken, DateTime? expiresAt})> _refreshAccessTokenImpl(
    InstagramPublisherConfig config, {
    CancelToken? cancelToken,
  }) async {
    try {
      if (config.accessToken.trim().isEmpty) throw const FormatException();
      final response = await httpClient.send(
        method: 'GET',
        uri: appendUriSegments(
          refreshApiBase,
          ['refresh_access_token'],
          {
            'grant_type': 'ig_refresh_token',
            'access_token': config.accessToken.trim(),
          },
        ),
        cancelToken: cancelToken,
        timeout: requestTimeout,
      );
      if (!response.isSuccess) throw const FormatException();
      final data = response.decodeJsonObject();
      final token = data['access_token'];
      final seconds = int.tryParse('${data['expires_in']}');
      if (token is! String ||
          token.trim().isEmpty ||
          (data['expires_in'] != null && (seconds == null || seconds <= 0))) {
        throw const FormatException();
      }
      final expiresAt = seconds == null
          ? null
          : clock().toUtc().add(Duration(seconds: seconds));
      final accountId = config.accountId.trim();
      if (config.onTokenRefreshed != null) {
        await config.onTokenRefreshed!(token, expiresAt);
      } else if (accountId.isNotEmpty && onAccountTokenRefreshed != null) {
        await onAccountTokenRefreshed!(accountId, token, expiresAt);
      } else {
        await onTokenRefreshed?.call(token, expiresAt);
      }
      return (accessToken: token, expiresAt: expiresAt);
    } catch (_) {
      if (cancelToken?.isCancelled ?? false) throw _cancelled;
      throw const _Failure(
        'ig_refresh_failed',
        'Instagram token refresh failed',
      );
    }
  }
}

final class InstagramPublisher with _InstagramApi implements PlatformPublisher {
  InstagramPublisher({
    required InstagramPublisherConfig config,
    required this.stagingProviderFactory,
    this.onTokenRefreshed,
    this.onAccountTokenRefreshed,
    InstagramRefreshCoordinator? refreshCoordinator,
    Uri? apiBase,
    Uri? facebookApiBase,
    Uri? refreshApiBase,
    this.httpClient = const PlatformHttpClient(),
    this.mediaPreparer = const PublishMediaPreparer(),
    this.pollInterval = const Duration(seconds: 2),
    this.containerTimeout = const Duration(seconds: 90),
    this.requestTimeout = PlatformHttpClient.defaultTimeout,
    this.clock = DateTime.now,
  }) : _configForJob = null,
       _configProvider = (() => config),
       refreshCoordinator = refreshCoordinator ?? InstagramRefreshCoordinator(),
       apiBase = analyticsBase(apiBase, _instagramGraph),
       facebookApiBase = analyticsBase(facebookApiBase, _facebookGraph),
       refreshApiBase = analyticsBase(refreshApiBase, _instagramOrigin);

  InstagramPublisher.dynamic({
    required FutureOr<InstagramPublisherConfig> Function() configProvider,
    FutureOr<InstagramPublisherConfig> Function(PublishJob job)? configForJob,
    required this.stagingProviderFactory,
    this.onTokenRefreshed,
    this.onAccountTokenRefreshed,
    InstagramRefreshCoordinator? refreshCoordinator,
    Uri? apiBase,
    Uri? facebookApiBase,
    Uri? refreshApiBase,
    this.httpClient = const PlatformHttpClient(),
    this.mediaPreparer = const PublishMediaPreparer(),
    this.pollInterval = const Duration(seconds: 2),
    this.containerTimeout = const Duration(seconds: 90),
    this.requestTimeout = PlatformHttpClient.defaultTimeout,
    this.clock = DateTime.now,
  }) : _configForJob = configForJob,
       _configProvider = configProvider,
       refreshCoordinator = refreshCoordinator ?? InstagramRefreshCoordinator(),
       apiBase = analyticsBase(apiBase, _instagramGraph),
       facebookApiBase = analyticsBase(facebookApiBase, _facebookGraph),
       refreshApiBase = analyticsBase(refreshApiBase, _instagramOrigin);

  final FutureOr<InstagramPublisherConfig> Function() _configProvider;
  final FutureOr<InstagramPublisherConfig> Function(PublishJob job)?
  _configForJob;
  final MediaStagingProvider Function() stagingProviderFactory;
  @override
  final InstagramTokenRefreshCallback? onTokenRefreshed;
  @override
  final InstagramAccountTokenRefreshCallback? onAccountTokenRefreshed;
  @override
  final InstagramRefreshCoordinator refreshCoordinator;
  @override
  final Uri apiBase;
  @override
  final Uri facebookApiBase;
  @override
  final Uri refreshApiBase;
  @override
  final PlatformHttpClient httpClient;
  final PublishMediaPreparer mediaPreparer;
  final Duration pollInterval;
  final Duration containerTimeout;
  @override
  final Duration requestTimeout;
  @override
  final DateTime Function() clock;
  @override
  PlatformKind get kind => PlatformKind.instagram;

  @override
  Future<ConnectionCheckResult> testConnection() async {
    var accessToken = '';
    try {
      final config = await _configProvider();
      accessToken = config.accessToken;
      if (accessToken.trim().isEmpty) {
        throw const _Failure('ig_token_required', 'Enter an access token');
      }
      final graph = _Graph(this, config, CancelToken());
      final (:accountId, :username) = await graph.verifyAccount();
      if (username is! String || username.trim().isEmpty) {
        throw const FormatException();
      }
      final name = graph.redact(username);
      final unified =
          config.authMode == InstagramAuthMode.facebookBusinessSystemUser;
      return ConnectionCheckResult(
        ok: true,
        messageSafe: unified
            ? '@$name connected (Unified Login)'
            : '@$name connected',
        metadata: {
          'instagramUserId': accountId,
          'username': name,
          if (unified) 'authMode': config.authMode.name,
        },
      );
    } catch (error) {
      final failure = _failure(error);
      final reason = SecretSanitizer.redact(
        failure.message,
        knownSecrets: [accessToken],
      );
      return ConnectionCheckResult(
        ok: false,
        messageSafe: 'Instagram · $reason',
        metadata: {'code': failure.code},
      );
    }
  }

  @override
  Future<PlatformPublishResult> publish(
    PublishJob job,
    CancelToken cancelToken, {
    LegacyPublishProgressCallback? onProgress,
  }) async {
    PreparedMediaBatch? batch;
    String? uploadId;
    void checkpoint(String? id) {
      uploadId = id;
      if (onProgress is PublishProgressCallback) {
        onProgress(
          PublishTargetStatus.publishing,
          detail: 'uploading',
          intermediateUploadId: id,
          clearIntermediateUploadId: id == null,
        );
      }
    }

    MediaStagingProvider? staging;
    final handles = <StagedMediaHandle>[];
    var isR2 = true;
    var cleanupFailed = false;
    var knownSecrets = <String>[];
    String? destinationId;
    String? safeDestination() => destinationId == null
        ? null
        : SecretSanitizer.redact(destinationId, knownSecrets: knownSecrets);

    Future<void> cleanupAll() async {
      for (final handle in handles) {
        try {
          await staging?.deleteStaged(handle);
        } catch (_) {
          cleanupFailed = true;
        }
      }
      handles.clear();
      try {
        await staging?.dispose();
      } catch (_) {}
      staging = null;
      await batch?.cleanup();
      batch = null;
    }

    try {
      final target = job.targets[kind];
      final draft = job.group.drafts[kind];
      final config = (await (_configForJob?.call(job) ?? _configProvider()))
          ._boundTo(target?.accountId ?? draft?.accountId);
      knownSecrets.add(config.accessToken);
      final account = config.accountId.trim();
      final user = config.userId.trim();
      final frozenUser = target?.destinationAddress?.trim();
      final frozenMode = target?.instagramAuthMode;
      if ((frozenUser != null && frozenUser != user) ||
          (frozenMode != null && frozenMode != config.authMode)) {
        throw const _Failure(
          'ig_target_account_mismatch',
          'Instagram account or login mode differs from the original target',
        );
      }
      destinationId = account.isNotEmpty
          ? account
          : (user.isNotEmpty ? user : null);
      final items = activeMediaItems(job.mediaItems);
      if (items.isEmpty) {
        throw const _Failure('ig_photo_required', 'Instagram requires a photo');
      }
      if (items.length > 10) {
        throw const _Failure(
          'ig_too_many_photos',
          'Instagram accepts up to 10 photos',
        );
      }
      final graph = _Graph(this, config, cancelToken);
      knownSecrets = graph._tokens;
      final confirmed = target?.effectiveRemotePostIds.firstOrNull;
      if (confirmed != null && confirmed.isNotEmpty) {
        final id = graph.id(confirmed);
        destinationId = target?.destinationId ?? destinationId;
        onProgress?.call(
          PublishTargetStatus.postActions,
          destinationId: safeDestination(),
          remotePostId: id,
          remotePostIds: [id],
        );
        return PlatformPublishResult(
          platform: kind,
          destinationId: safeDestination(),
          status: PublishTargetStatus.published,
          remotePostId: id,
          remotePostIds: [id],
        );
      }
      final reel = items.any((item) => item.isVideo);
      if (reel) {
        final validation = PlatformRules.validateVideo(kind, items);
        if (validation.issues.contains(VideoIssue.missingMetadata)) {
          throw PublishMediaPreparer.invalidVideoMetadata;
        }
        if (!validation.isEligible) {
          throw const _Failure(
            'ig_invalid_reel',
            'Select one MP4 or MOV video between 3 seconds and 15 minutes',
          );
        }
      }
      final mark = job.group.watermarkOverride;
      Future<PreparedMediaBatch> prepare() {
        onProgress?.call(
          PublishTargetStatus.preparingMedia,
          destinationId: safeDestination(),
        );
        if (reel) {
          return mediaPreparer.prepareVideoForInstagramReels(
            items.single,
            stripGps: job.group.stripGps,
            cancelToken: cancelToken,
          );
        }
        return mediaPreparer.prepareForInstagram(
          items,
          watermark: mark,
          cropMode: job.group.igCropMode,
          stripGps: job.group.stripGps,
          cancelToken: cancelToken,
        );
      }

      // Only native export can confirm the logo actually decodes. Do this
      // before account verification or refresh for watermarked posts.
      if (!reel && mark?.isEnabled == true) batch = await prepare();
      await graph.refreshIfNeeded(config.tokenExpiresAt);
      final userId = (await graph.verifyAccount(publishing: true)).accountId;
      destinationId ??= userId;
      if (reel && target?.intermediateUploadId != null) {
        uploadId = graph.id(target!.intermediateUploadId);
        if (!await graph.waitUntilReady(
          uploadId!,
          this,
          reel: true,
          resume: true,
        )) {
          checkpoint(null);
        }
      }
      if (uploadId == null) {
        batch ??= await prepare();
        staging = stagingProviderFactory();
        isR2 = staging!.kind == StagingProviderKind.cloudflareR2;
        onProgress?.call(
          PublishTargetStatus.staging,
          destinationId: safeDestination(),
          detail: isR2 ? 'staging_r2' : 'staging_tunnel',
        );
        for (final file in batch!.files) {
          if (cancelToken.isCancelled) throw _cancelled;
          handles.add(await staging!.stageFile(file.filePath, cancelToken));
        }
        if (cancelToken.isCancelled) throw _cancelled;
      }
      onProgress?.call(
        PublishTargetStatus.publishing,
        destinationId: safeDestination(),
      );
      final caption = [
        draft?.caption.trim() ?? '',
        draft?.hashtags.join(' ').trim() ?? '',
      ].where((part) => part.isNotEmpty).join('\n\n');

      String container;
      if (uploadId != null) {
        container = uploadId!;
      } else {
        final children = <String>[];
        if (handles.length > 1) {
          for (final handle in handles) {
            children.add(
              await graph.createContainer(userId, {
                'image_url': handle.publicUrl.toString(),
                'is_carousel_item': 'true',
              }),
            );
          }
          for (final id in children) {
            await graph.waitUntilReady(id, this);
          }
        }
        container = await graph.createContainer(userId, {
          if (reel) ...{
            'media_type': 'REELS',
            'video_url': handles.single.publicUrl.toString(),
            'thumb_offset': items.single.video!.coverTimestampMs.toString(),
            'share_to_feed': 'true',
          } else if (children.isEmpty)
            'image_url': handles.single.publicUrl.toString()
          else ...{
            'media_type': 'CAROUSEL',
            'children': children.join(','),
          },
          if (caption.isNotEmpty) 'caption': caption,
        });
        if (reel) checkpoint(container);
        await graph.waitUntilReady(container, this, reel: reel);
      }
      if (cancelToken.isCancelled) throw _cancelled;
      final String publishedId;
      try {
        final published = await graph.request(
          [userId, 'media_publish'],
          form: {'creation_id': container},
        );
        publishedId = graph.id(published['id']);
      } on FormatException {
        throw _outcomeUnknown;
      } on PlatformHttpException {
        throw _outcomeUnknown;
      }
      uploadId = null;
      onProgress?.call(
        PublishTargetStatus.postActions,
        destinationId: safeDestination(),
        remotePostId: publishedId,
        remotePostIds: [publishedId],
      );
      String? url;
      try {
        final post = await graph.request([publishedId], fields: 'permalink');
        if (post['permalink'] case final String link) {
          final uri = Uri.tryParse(link);
          final host = uri?.host.toLowerCase() ?? '';
          final validHost =
              host == 'instagram.com' ||
              host == 'www.instagram.com' ||
              host.endsWith('.instagram.com');
          if (uri != null &&
              uri.scheme == 'https' &&
              validHost &&
              uri.userInfo.isEmpty &&
              !uri.hasQuery &&
              !uri.hasFragment &&
              graph.redact(link) == link &&
              !handles.any((h) => link.contains(h.publicUrl.toString()))) {
            url = link;
          }
        }
      } catch (_) {
        // The publish ID already confirms success.
      }
      await cleanupAll();
      final detail = !isR2
          ? 'ig_published_tunnel'
          : (cleanupFailed ? 'ig_published_cleanup_warning' : 'ig_published');
      return PlatformPublishResult(
        platform: kind,
        destinationId: safeDestination(),
        status: PublishTargetStatus.published,
        remotePostId: publishedId,
        remotePostIds: [publishedId],
        remoteUrl: url,
        detail: detail,
      );
    } catch (error) {
      await cleanupAll();
      final failure = cancelToken.isCancelled && error is! _Failure
          ? _cancelled
          : _failure(error);
      final isTimeout = failure == _containerTimeout;
      final safeMsg = isTimeout
          ? (isR2
                ? (cleanupFailed
                      ? 'Instagram media container timed out (could not confirm R2 file deletion; 24h lifecycle rule applies)'
                      : failure.message)
                : 'Instagram media container timed out (temporary tunnel stopped)')
          : SecretSanitizer.redact(failure.message, knownSecrets: knownSecrets);
      return PlatformPublishResult(
        platform: kind,
        destinationId: safeDestination(),
        status: PublishTargetStatus.failed,
        intermediateUploadId: uploadId,
        errorCode: failure.code,
        errorMessageSafe: safeMsg,
        detail: isTimeout
            ? (cleanupFailed ? 'ig_timeout_cleanup_failed' : 'ig_timeout')
            : null,
      );
    } finally {
      await cleanupAll();
    }
  }
}

const _cancelled = _Failure('cancelled', 'Publish cancelled');
const _outcomeUnknown = _Failure(
  'outcome_unknown',
  'Could not confirm the post. Check Instagram before retrying',
);
const _containerTimeout = _Failure(
  'ig_container_timeout',
  'Instagram media container timed out (temporary staged files deleted)',
);

final class _Failure implements Exception {
  const _Failure(this.code, this.message);
  final String code;
  final String message;

  @override
  String toString() => message;
}

_Failure _failure(Object error) => switch (error) {
  _Failure() => error,
  PlatformHttpException() => _Failure(
    error.code.name,
    error.isCancelled
        ? 'Request cancelled'
        : 'Instagram network request failed',
  ),
  MediaPreparationException() => _Failure(error.code, error.messageSafe),
  _ => const _Failure('ig_failed', 'Instagram request failed'),
};

int? _graphInt(Object? value) => switch (value) {
  final int number => number,
  final String text => int.tryParse(text.trim()),
  _ => null,
};

// Credentials and the single refresh attempt belong to one operation.
final class _Graph {
  _Graph(this.publisher, this.config, this.cancel)
    : _tokens = [config.accessToken.trim()] {
    if (_tokens.last.isEmpty) {
      throw const _Failure(
        'ig_token_required',
        'Instagram access token required',
      );
    }
  }

  final _InstagramApi publisher;
  final InstagramPublisherConfig config;
  final CancelToken cancel;
  final List<String> _tokens;
  bool _refreshTried = false;

  String redact(String value) =>
      SecretSanitizer.redact(value, knownSecrets: _tokens);

  String id(Object? value) {
    if (value is! String && value is! int) throw const FormatException();
    final id = value.toString().trim();
    if (redact(id) != id || !RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(id)) {
      throw const FormatException();
    }
    return id;
  }

  String? get unifiedAccountId {
    if (config.authMode == InstagramAuthMode.instagramLogin) return null;
    try {
      final accountId = id(config.userId);
      if (!RegExp(r'^\d+$').hasMatch(accountId)) throw const FormatException();
      return accountId;
    } on FormatException {
      throw const _Failure(
        'ig_account_id_required',
        'Enter an Instagram Account ID for Unified Login',
      );
    }
  }

  Future<({String accountId, Object? username})> verifyAccount({
    bool publishing = false,
  }) async {
    // SUAT identifies a system user at /me. Instagram Login identifies the
    // profile there, even when a previous token already supplied its ID.
    final unifiedId = unifiedAccountId;
    final expectedId = config.userId.trim();
    final account = await request(
      [unifiedId ?? 'me'],
      fields: publishing && unifiedId == null ? 'id' : 'id,username',
      retryAuth: publishing,
    );
    final accountId = id(account['id']);
    if (expectedId.isNotEmpty && accountId != expectedId) {
      throw const _Failure(
        'ig_account_mismatch',
        'Instagram Account ID mismatch',
      );
    }
    return (accountId: accountId, username: account['username']);
  }

  Future<void> refreshIfNeeded(DateTime? expiry) async {
    if (!config.supportsTokenRefresh ||
        expiry == null ||
        expiry.difference(publisher.clock().toUtc()) >
            publisher.tokenRefreshWindow) {
      return;
    }
    try {
      await _refresh(cancel);
    } on _Failure {
      if (cancel.isCancelled || !expiry.isAfter(publisher.clock().toUtc())) {
        rethrow;
      }
    }
  }

  Future<void> _refresh(CancelToken token) async {
    _refreshTried = true;
    final refreshed = await publisher.refreshAccessToken(
      config,
      cancelToken: token,
    );
    _tokens.add(refreshed.accessToken);
  }

  Future<JsonMap> request(
    List<String> path, {
    String? fields,
    String? metric,
    bool retryAuth = true,
    Map<String, String>? form,
    CancelToken? pollCancel,
  }) async {
    final token = pollCancel ?? cancel;
    final uri = appendUriSegments(
      publisher.apiBaseFor(config),
      path,
      fields == null && metric == null
          ? null
          : {'fields': ?fields, 'metric': ?metric},
    );
    while (true) {
      final headers = {
        HttpHeaders.authorizationHeader: 'Bearer ${_tokens.last}',
      };
      final response = form == null
          ? await publisher.httpClient.send(
              method: 'GET',
              uri: uri,
              headers: headers,
              cancelToken: token,
              timeout: publisher.requestTimeout,
            )
          : await publisher.httpClient.postForm(
              uri: uri,
              headers: headers,
              fields: form,
              cancelToken: token,
              timeout: publisher.requestTimeout,
            );
      JsonMap? data;
      try {
        data = response.decodeJsonObject();
      } on FormatException {
        if (response.isSuccess) rethrow;
      } on PlatformHttpException {
        if (response.isSuccess) rethrow;
      }
      final error = data?['error'];
      final status = response.statusCode;
      // Even a Graph auth error in an ambiguous response must not trigger
      // a token refresh and a second media_publish.
      if (form != null &&
          path.last == 'media_publish' &&
          (response.isServerError || (response.isSuccess && error != null))) {
        throw _outcomeUnknown;
      }
      final code = error is JsonMap ? _graphInt(error['code']) : null;
      final subcode = error is JsonMap
          ? _graphInt(error['error_subcode'])
          : null;
      if (status == HttpStatus.unauthorized || code == 190) {
        if (config.supportsTokenRefresh && retryAuth && !_refreshTried) {
          await _refresh(token);
          continue;
        }
        if (code == 190 || !config.supportsTokenRefresh) {
          throw const _Failure(
            'ig_token_revoked',
            'Instagram access token expired or revoked',
          );
        }
      }
      if (code == 10 || code == 200) {
        throw const _Failure(
          'ig_permission_denied',
          'Missing required Instagram permissions',
        );
      }
      if ((code == 100 && subcode == 33) || status == HttpStatus.notFound) {
        throw const _Failure(
          'ig_account_not_accessible',
          'Instagram Account ID not found or not assigned to this token',
        );
      }
      if (code == 4 ||
          code == 17 ||
          code == 32 ||
          status == HttpStatus.tooManyRequests) {
        throw const _Failure('ig_rate_limited', 'Instagram rate limit reached');
      }
      if (status == HttpStatus.badRequest && code == 100) {
        throw const _Failure(
          'ig_graph_invalid_request',
          'Instagram rejected the request',
        );
      }
      if (!response.isSuccess) {
        throw _Failure('ig_http_$status', safeHttpStatusMessage(status));
      }
      if (error != null || data == null) {
        throw const _Failure(
          'ig_graph_error',
          'Instagram rejected the request',
        );
      }
      return data;
    }
  }

  Future<String> createContainer(
    String userId,
    Map<String, String> form,
  ) async => id((await request([userId, 'media'], form: form))['id']);

  Future<bool> waitUntilReady(
    String id,
    InstagramPublisher options, {
    bool reel = false,
    bool resume = false,
  }) async {
    // Limit both the HTTP calls and the delays without cancelling other targets.
    final poll = CancelToken();
    unawaited(cancel.onCancel.then((_) => poll.cancel()));
    final timer = Timer(options.containerTimeout, poll.cancel);
    try {
      while (!poll.isCancelled) {
        final data = await request(
          [id],
          fields: reel ? 'status_code' : 'status_code,status',
          pollCancel: poll,
        );
        switch (data['status_code']) {
          case 'FINISHED':
            return true;
          case 'PUBLISHED':
            if (reel) {
              throw const _Failure(
                'outcome_unknown',
                'Reel already published. Check Instagram before retrying',
              );
            }
            return true;
          case 'ERROR' || 'EXPIRED':
            if (resume) return false;
            throw const _Failure(
              'ig_container_error',
              'Instagram media container failed',
            );
          case 'IN_PROGRESS':
            await cancellableDelay(options.pollInterval, poll);
          default:
            throw const FormatException();
        }
      }
      throw _containerTimeout;
    } catch (_) {
      if (cancel.isCancelled) throw _cancelled;
      if (poll.isCancelled) throw _containerTimeout;
      rethrow;
    } finally {
      timer.cancel();
    }
  }
}
