import 'dart:async';
import 'dart:io';

import 'package:finepost_domain/finepost_domain.dart';

import 'media_preparer.dart';
import 'platform_http.dart';
import 'publisher_key.dart';

final class InstagramPublisherConfig {
  const InstagramPublisherConfig({
    required this.accessToken,
    this.userId = '',
    this.accountId = '',
    this.tokenExpiresAt,
  });

  final String accessToken;
  final String userId;
  final String accountId;
  final DateTime? tokenExpiresAt;
}

typedef InstagramTokenRefreshCallback =
    Future<void> Function(String accessToken, DateTime? expiresAt);

typedef InstagramAccountTokenRefreshCallback =
    Future<void> Function(
      String accountId,
      String accessToken,
      DateTime? expiresAt,
    );

final class InstagramPublisher implements PlatformPublisher {
  InstagramPublisher({
    required InstagramPublisherConfig config,
    required this.stagingProviderFactory,
    this.onTokenRefreshed,
    this.onAccountTokenRefreshed,
    Uri? apiBase,
    Uri? refreshApiBase,
    this.httpClient = const PlatformHttpClient(),
    this.mediaPreparer = const PublishMediaPreparer(),
    this.pollInterval = const Duration(seconds: 2),
    this.containerTimeout = const Duration(seconds: 90),
    this.requestTimeout = PlatformHttpClient.defaultTimeout,
    this.clock = DateTime.now,
  }) : _configForJob = null,
       _configProvider = (() => config),
       apiBase = apiBase ?? Uri.parse('https://graph.instagram.com/v22.0'),
       refreshApiBase =
           refreshApiBase ?? Uri.parse('https://graph.instagram.com');

  InstagramPublisher.dynamic({
    required FutureOr<InstagramPublisherConfig> Function() configProvider,
    FutureOr<InstagramPublisherConfig> Function(PublishJob job)? configForJob,
    required this.stagingProviderFactory,
    this.onTokenRefreshed,
    this.onAccountTokenRefreshed,
    Uri? apiBase,
    Uri? refreshApiBase,
    this.httpClient = const PlatformHttpClient(),
    this.mediaPreparer = const PublishMediaPreparer(),
    this.pollInterval = const Duration(seconds: 2),
    this.containerTimeout = const Duration(seconds: 90),
    this.requestTimeout = PlatformHttpClient.defaultTimeout,
    this.clock = DateTime.now,
  }) : _configForJob = configForJob,
       _configProvider = configProvider,
       apiBase = apiBase ?? Uri.parse('https://graph.instagram.com/v22.0'),
       refreshApiBase =
           refreshApiBase ?? Uri.parse('https://graph.instagram.com');

  final FutureOr<InstagramPublisherConfig> Function() _configProvider;
  final FutureOr<InstagramPublisherConfig> Function(PublishJob job)?
  _configForJob;
  final MediaStagingProvider Function() stagingProviderFactory;
  final InstagramTokenRefreshCallback? onTokenRefreshed;
  final InstagramAccountTokenRefreshCallback? onAccountTokenRefreshed;
  final Uri apiBase;
  final Uri refreshApiBase;
  final PlatformHttpClient httpClient;
  final PublishMediaPreparer mediaPreparer;
  final Duration pollInterval;
  final Duration containerTimeout;
  final Duration requestTimeout;
  final DateTime Function() clock;
  final _refreshInFlightByKey =
      <String, Future<({String accessToken, DateTime? expiresAt})>>{};

  @override
  PlatformKind get kind => PlatformKind.instagram;

  @override
  Future<ConnectionCheckResult> testConnection() async {
    try {
      final graph = _Graph(this, await _configProvider(), CancelToken());
      final account = await graph.request(['me'], fields: 'id,username');
      final username = account['username'];
      if (username is! String || username.trim().isEmpty) {
        throw const FormatException();
      }
      return ConnectionCheckResult(
        ok: true,
        messageSafe: 'Instagram connected',
        metadata: {
          'instagramUserId': graph.id(account['id']),
          'username': graph.redact(username),
        },
      );
    } catch (error) {
      return ConnectionCheckResult(
        ok: false,
        messageSafe: _failure(error).message,
      );
    }
  }

  Future<({String accessToken, DateTime? expiresAt})> refreshAccessToken(
    String currentToken, {
    String accountId = '',
    CancelToken? cancelToken,
  }) {
    final key = publisherKey(accountId, [currentToken.trim()]);
    final existing = _refreshInFlightByKey[key];
    if (existing != null) return existing;
    final run = _refreshAccessTokenImpl(
      currentToken,
      accountId: accountId.trim(),
      cancelToken: cancelToken,
    );
    _refreshInFlightByKey[key] = run;
    return run.whenComplete(() {
      _refreshInFlightByKey.remove(key);
    });
  }

  Future<({String accessToken, DateTime? expiresAt})> _refreshAccessTokenImpl(
    String currentToken, {
    required String accountId,
    CancelToken? cancelToken,
  }) async {
    try {
      if (currentToken.trim().isEmpty) throw const FormatException();
      final response = await httpClient.send(
        method: 'GET',
        uri: appendUriSegments(
          refreshApiBase,
          ['refresh_access_token'],
          {
            'grant_type': 'ig_refresh_token',
            'access_token': currentToken.trim(),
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
      if (onAccountTokenRefreshed == null) {
        await onTokenRefreshed?.call(token, expiresAt);
      } else if (accountId.isNotEmpty) {
        await onAccountTokenRefreshed!(accountId, token, expiresAt);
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

  @override
  Future<PlatformPublishResult> publish(
    PublishJob job,
    CancelToken cancelToken, {
    PublishProgressCallback? onProgress,
  }) async {
    PreparedMediaBatch? batch;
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
      final config = await (_configForJob != null
          ? _configForJob(job)
          : _configProvider());
      knownSecrets.add(config.accessToken);
      final account = config.accountId.trim();
      final user = config.userId.trim();
      destinationId = account.isNotEmpty
          ? account
          : (user.isNotEmpty ? user : null);
      if (job.mediaItems.isEmpty) {
        throw const _Failure('ig_photo_required', 'Instagram requires a photo');
      }
      if (job.mediaItems.length > 10) {
        throw const _Failure(
          'ig_too_many_photos',
          'Instagram accepts up to 10 photos',
        );
      }
      final graph = _Graph(this, config, cancelToken);
      knownSecrets = graph._tokens;
      final confirmed = job.targets[kind]?.remotePostId;
      if (confirmed != null && confirmed.isNotEmpty) {
        return PlatformPublishResult(
          platform: kind,
          destinationId: safeDestination(),
          status: PublishTargetStatus.published,
          remotePostId: graph.id(confirmed),
        );
      }
      await graph.refreshIfNeeded(config.tokenExpiresAt);

      onProgress?.call(
        PublishTargetStatus.preparingMedia,
        destinationId: safeDestination(),
      );
      batch = await mediaPreparer.prepareForInstagram(
        job.mediaItems,
        cropMode: job.group.igCropMode,
        stripGps: job.group.stripGps,
        cancelToken: cancelToken,
      );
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
      onProgress?.call(
        PublishTargetStatus.publishing,
        destinationId: safeDestination(),
      );
      final userId = user.isNotEmpty
          ? user
          : graph.id((await graph.request(['me'], fields: 'id'))['id']);
      final draft = job.group.drafts[kind];
      final caption = [
        draft?.caption.trim() ?? '',
        draft?.hashtags.join(' ').trim() ?? '',
      ].where((part) => part.isNotEmpty).join('\n\n');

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
          await graph.waitUntilReady(id);
        }
      }
      final container = await graph.createContainer(userId, {
        if (children.isEmpty)
          'image_url': handles.single.publicUrl.toString()
        else ...{
          'media_type': 'CAROUSEL',
          'children': children.join(','),
        },
        if (caption.isNotEmpty) 'caption': caption,
      });
      await graph.waitUntilReady(container);
      final JsonMap published;
      try {
        published = await graph.request(
          [userId, 'media_publish'],
          form: {'creation_id': container},
        );
      } on PlatformHttpException catch (error) {
        if (error.isCancelled ||
            error.code == PlatformHttpErrorCode.timeout ||
            error.code == PlatformHttpErrorCode.unreachable) {
          throw const _Failure(
            'outcome_unknown',
            'Connection interrupted while confirming Instagram publish — check Instagram before retrying',
          );
        }
        rethrow;
      }
      final publishedId = graph.id(published['id']);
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

// Credentials and the single refresh attempt belong to one operation.
final class _Graph {
  _Graph(this.publisher, InstagramPublisherConfig config, this.cancel)
    : _accountId = config.accountId,
      _tokens = [config.accessToken.trim()] {
    if (_tokens.last.isEmpty) {
      throw const _Failure(
        'ig_token_required',
        'Instagram access token required',
      );
    }
  }

  final InstagramPublisher publisher;
  final CancelToken cancel;
  final String _accountId;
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

  Future<void> refreshIfNeeded(DateTime? expiry) async {
    if (expiry == null ||
        expiry.difference(publisher.clock().toUtc()) >
            const Duration(days: 7)) {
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
      _tokens.last,
      accountId: _accountId,
      cancelToken: token,
    );
    _tokens.add(refreshed.accessToken);
  }

  Future<JsonMap> request(
    List<String> path, {
    String? fields,
    Map<String, String>? form,
    CancelToken? pollCancel,
  }) async {
    final token = pollCancel ?? cancel;
    final uri = appendUriSegments(
      publisher.apiBase,
      path,
      fields == null ? null : {'fields': fields},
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
      final unauthorized =
          response.statusCode == HttpStatus.unauthorized ||
          (error is JsonMap && '${error['code']}' == '190');
      if (unauthorized && !_refreshTried) {
        await _refresh(token);
        continue;
      }
      if (!response.isSuccess) {
        throw _Failure(
          'ig_http_${response.statusCode}',
          safeHttpStatusMessage(response.statusCode),
        );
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

  Future<void> waitUntilReady(String id) async {
    // Limit both the HTTP calls and the delays without cancelling other targets.
    final poll = CancelToken();
    unawaited(cancel.onCancel.then((_) => poll.cancel()));
    final timer = Timer(publisher.containerTimeout, poll.cancel);
    try {
      while (!poll.isCancelled) {
        final data = await request(
          [id],
          fields: 'status_code,status',
          pollCancel: poll,
        );
        switch (data['status_code']) {
          case 'FINISHED' || 'PUBLISHED':
            return;
          case 'ERROR' || 'EXPIRED':
            throw const _Failure(
              'ig_container_error',
              'Instagram media container failed',
            );
          case 'IN_PROGRESS':
            await cancellableDelay(publisher.pollInterval, poll);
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
