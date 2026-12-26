import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:finepost_domain/finepost_domain.dart';

import 'analytics.dart';
import 'media_preparer.dart';
import 'platform_http.dart';
import 'publisher_key.dart';
import 'shared_refresh.dart';

part 'pinterest_analytics_provider.dart';

final class PinterestPublisherConfig {
  const PinterestPublisherConfig({
    this.accessToken = '',
    this.refreshToken = '',
    this.appId = '',
    this.appSecret = '',
    this.standardAccess = false,
    this.accountId = '',
    this.tokenExpiresAt,
    this.credentialGeneration = 0,
    this.onTokenRefreshed,
  });

  final String accessToken;
  final String refreshToken;
  final String appId;
  final String appSecret;
  final bool standardAccess;
  final String accountId;
  final DateTime? tokenExpiresAt;
  final int credentialGeneration;
  final PinterestTokenRefreshCallback? onTokenRefreshed;

  PinterestPublisherConfig _boundTo(String? requested, {bool? standard}) {
    final id = publisherAccountId(accountId, requested);
    final tier = standard ?? standardAccess;
    if (id == accountId && tier == standardAccess) return this;
    return PinterestPublisherConfig(
      accountId: id,
      standardAccess: tier,
      accessToken: accessToken,
      refreshToken: refreshToken,
      appId: appId,
      appSecret: appSecret,
      tokenExpiresAt: tokenExpiresAt,
      credentialGeneration: credentialGeneration,
      onTokenRefreshed: onTokenRefreshed,
    );
  }

  List<String> get _secrets => [
    accessToken,
    refreshToken,
    appSecret,
    if (_hasApp) _basic,
  ];

  bool get _hasApp => appId.trim().isNotEmpty && appSecret.trim().isNotEmpty;
  bool get _canRefresh => _hasApp && refreshToken.trim().isNotEmpty;
  String get _basic =>
      base64Encode(utf8.encode('${appId.trim()}:${appSecret.trim()}'));
}

typedef PinterestTokenRefreshCallback =
    Future<void> Function({
      required String accessToken,
      String? refreshToken,
      DateTime? expiresAt,
    });

typedef PinterestAccountTokenRefreshCallback =
    Future<void> Function({
      required String accountId,
      required String accessToken,
      String? refreshToken,
      DateTime? expiresAt,
    });

final class PinterestBoardException implements Exception {
  const PinterestBoardException(this.messageSafe);
  final String messageSafe;

  @override
  String toString() => messageSafe;
}

/// Share between publishing and analytics for the same credential store.
final class PinterestRefreshCoordinator {
  final _inFlight =
      SharedRefresh<
        (String, bool, int),
        ({String accessToken, String? refreshToken, DateTime? expiresAt})
      >();
}

mixin _PinterestApi {
  PinterestRefreshCoordinator get refreshCoordinator;
  PlatformHttpClient get httpClient;
  Duration get requestTimeout;
  DateTime Function() get clock;
  PinterestTokenRefreshCallback? get onTokenRefreshed;
  PinterestAccountTokenRefreshCallback? get onAccountTokenRefreshed => null;
  Uri get liveApiBase;
  Uri get sandboxApiBase;
  Duration get uploadTimeout => PlatformHttpClient.defaultUploadTimeout;
  Uri _base(PinterestPublisherConfig config) =>
      config.standardAccess ? liveApiBase : sandboxApiBase;

  Future<({String accessToken, String? refreshToken, DateTime? expiresAt})>
  refreshAccessToken(
    PinterestPublisherConfig config, {
    CancelToken? cancelToken,
  }) {
    final key = (
      publisherKey(config.accountId, [
        config.appId.trim(),
        config.refreshToken.trim(),
        config.accessToken.trim(),
        config.appSecret.trim(),
      ]),
      config.standardAccess,
      config.credentialGeneration,
    );
    return refreshCoordinator._inFlight.run(
      key,
      cancelToken,
      _cancelled,
      (token) => _refreshAccessTokenImpl(config, cancelToken: token),
    );
  }

  Future<({String accessToken, String? refreshToken, DateTime? expiresAt})>
  _refreshAccessTokenImpl(
    PinterestPublisherConfig config, {
    CancelToken? cancelToken,
  }) async {
    if (!config._canRefresh) {
      throw const _Failure(
        'pin_refresh_required',
        'Pinterest refresh credentials required',
      );
    }
    final String token;
    final String? refresh;
    final DateTime? expiresAt;
    try {
      final response = await httpClient.postForm(
        uri: appendUriSegments(_base(config), ['oauth', 'token']),
        headers: {HttpHeaders.authorizationHeader: 'Basic ${config._basic}'},
        fields: {
          'grant_type': 'refresh_token',
          'refresh_token': config.refreshToken.trim(),
        },
        cancelToken: cancelToken,
        timeout: requestTimeout,
      );
      if (!response.isSuccess) throw const FormatException();
      final data = response.decodeJsonObject();
      token = data['access_token'] as String;
      final rotated = data['refresh_token'];
      final seconds = int.tryParse('${data['expires_in']}');
      if (token.trim().isEmpty ||
          (data['expires_in'] != null && (seconds == null || seconds <= 0))) {
        throw const FormatException();
      }
      refresh = rotated is String && rotated.trim().isNotEmpty ? rotated : null;
      expiresAt = seconds == null
          ? null
          : clock().toUtc().add(Duration(seconds: seconds));
    } catch (_) {
      if (cancelToken?.isCancelled ?? false) throw _cancelled;
      throw const _Failure(
        'pin_refresh_failed',
        'Pinterest token refresh failed',
      );
    }
    try {
      final accountId = config.accountId.trim();
      if (config.onTokenRefreshed == null &&
          accountId.isNotEmpty &&
          onAccountTokenRefreshed != null) {
        await onAccountTokenRefreshed!(
          accountId: accountId,
          accessToken: token,
          refreshToken: refresh,
          expiresAt: expiresAt,
        );
      } else {
        await (config.onTokenRefreshed ?? onTokenRefreshed)?.call(
          accessToken: token,
          refreshToken: refresh,
          expiresAt: expiresAt,
        );
      }
    } catch (_) {
      throw const _Failure(
        'pin_token_persistence_failed',
        'Could not save refreshed Pinterest credentials',
      );
    }
    return (accessToken: token, refreshToken: refresh, expiresAt: expiresAt);
  }
}

final class PinterestPublisher
    with _PinterestApi
    implements PlatformPublisher, PinterestBoardCatalog {
  PinterestPublisher({
    required PinterestPublisherConfig config,
    Uri? liveApiBase,
    Uri? sandboxApiBase,
    this.stagingProviderFactory,
    this.onTokenRefreshed,
    this.onAccountTokenRefreshed,
    PinterestRefreshCoordinator? refreshCoordinator,
    this.maxBase64Bytes = 10 * 1024 * 1024,
    this.httpClient = const PlatformHttpClient(),
    this.mediaPreparer = const PublishMediaPreparer(),
    this.requestTimeout = PlatformHttpClient.defaultTimeout,
    this.uploadTimeout = PlatformHttpClient.defaultUploadTimeout,
    this.clock = DateTime.now,
  }) : _configForAccount = null,
       _configProvider = (() => config),
       refreshCoordinator = refreshCoordinator ?? PinterestRefreshCoordinator(),
       liveApiBase = liveApiBase ?? Uri.parse('https://api.pinterest.com/v5'),
       sandboxApiBase =
           sandboxApiBase ?? Uri.parse('https://api-sandbox.pinterest.com/v5');

  PinterestPublisher.dynamic({
    required FutureOr<PinterestPublisherConfig> Function() configProvider,
    FutureOr<PinterestPublisherConfig> Function(String? accountId)?
    configForAccount,
    Uri? liveApiBase,
    Uri? sandboxApiBase,
    this.stagingProviderFactory,
    this.onTokenRefreshed,
    this.onAccountTokenRefreshed,
    PinterestRefreshCoordinator? refreshCoordinator,
    this.maxBase64Bytes = 10 * 1024 * 1024,
    this.httpClient = const PlatformHttpClient(),
    this.mediaPreparer = const PublishMediaPreparer(),
    this.requestTimeout = PlatformHttpClient.defaultTimeout,
    this.uploadTimeout = PlatformHttpClient.defaultUploadTimeout,
    this.clock = DateTime.now,
  }) : _configForAccount = configForAccount,
       _configProvider = configProvider,
       refreshCoordinator = refreshCoordinator ?? PinterestRefreshCoordinator(),
       liveApiBase = liveApiBase ?? Uri.parse('https://api.pinterest.com/v5'),
       sandboxApiBase =
           sandboxApiBase ?? Uri.parse('https://api-sandbox.pinterest.com/v5');

  final FutureOr<PinterestPublisherConfig> Function() _configProvider;
  final FutureOr<PinterestPublisherConfig> Function(String? accountId)?
  _configForAccount;
  @override
  final Uri liveApiBase;
  @override
  final Uri sandboxApiBase;
  final MediaStagingProvider Function()? stagingProviderFactory;
  @override
  final PinterestTokenRefreshCallback? onTokenRefreshed;
  @override
  final PinterestAccountTokenRefreshCallback? onAccountTokenRefreshed;
  @override
  final PinterestRefreshCoordinator refreshCoordinator;
  final int maxBase64Bytes;
  @override
  final PlatformHttpClient httpClient;
  final PublishMediaPreparer mediaPreparer;
  @override
  final Duration requestTimeout;
  @override
  final Duration uploadTimeout;
  @override
  final DateTime Function() clock;
  @override
  PlatformKind get kind => PlatformKind.pinterest;

  @override
  Future<ConnectionCheckResult> testConnection() async {
    String? tier;
    try {
      final config = await _configProvider();
      tier = config.standardAccess ? 'standard' : 'trial';
      if (config.accessToken.trim().isEmpty && config._hasApp) {
        return ConnectionCheckResult(
          ok: true,
          accessTier: tier,
          messageSafe: 'App credentials configured, account not verified',
          metadata: const {'mode': 'app_only'},
        );
      }
      final session = _Session(this, config, null);
      final account = await session.request('user_account');
      return ConnectionCheckResult(
        ok: true,
        accessTier: tier,
        messageSafe: 'Pinterest connected',
        metadata: {
          'username': session.text(account['username'], required: true),
          if (account['account_type'] case final String type)
            'account_type': session.text(type),
        },
      );
    } catch (error) {
      return ConnectionCheckResult(
        ok: false,
        accessTier: tier,
        messageSafe: _failure(error).message,
      );
    }
  }

  Future<PinterestPublisherConfig> _resolveConfig({
    String? accountId,
    bool? standard,
  }) async {
    final config =
        await (_configForAccount?.call(accountId) ?? _configProvider());
    return config._boundTo(accountId, standard: standard);
  }

  @override
  Future<List<PinterestBoard>> listBoards({
    String? accountId,
    CancelToken? cancelToken,
  }) async {
    try {
      final config = await _resolveConfig(accountId: accountId);
      final session = _Session(this, config, cancelToken);
      final resolvedId = config.accountId.trim();
      final boardAccountId = resolvedId.isNotEmpty ? resolvedId : accountId;
      final boards = <PinterestBoard>[];
      final seenBoardIds = <String>{};
      final seenBookmarks = <String>{};
      String? bookmark;
      for (var page = 0; page < 25; page++) {
        final data = await session.request(
          'boards',
          query: {'page_size': '100', 'bookmark': ?bookmark},
        );
        final items = data['items'];
        if (items is! List<Object?>) throw const FormatException();
        for (final item in items) {
          if (item is! JsonMap) throw const FormatException();
          final id = session.id(item['id']);
          if (!seenBoardIds.add(id)) continue;
          boards.add(
            PinterestBoard(
              id: id,
              accountId: boardAccountId == null
                  ? null
                  : session.text(boardAccountId),
              name: session.text(item['name'], required: true),
              description: session.text(item['description']),
              privacy: session.text(item['privacy']),
            ),
          );
        }
        bookmark = data['bookmark'] as String?;
        if (bookmark == null ||
            bookmark.isEmpty ||
            !seenBookmarks.add(bookmark)) {
          break;
        }
      }
      return boards;
    } catch (error) {
      throw PinterestBoardException(_failure(error).message);
    }
  }

  @override
  Future<PlatformPublishResult> publish(
    PublishJob job,
    CancelToken cancelToken, {
    PublishProgressCallback? onProgress,
  }) async {
    final ids = <String>[];
    String? destination;
    bool? isSandbox;
    var knownSecrets = <String>[];
    String? safeDestination() => destination == null
        ? null
        : SecretSanitizer.redact(destination, knownSecrets: knownSecrets);
    try {
      final draft = job.group.drafts[kind];
      final existingTarget = job.targets[kind];
      final targetAccountId = existingTarget?.accountId ?? draft?.accountId;
      final config = await _resolveConfig(
        accountId: targetAccountId,
        standard:
            existingTarget?.standardAccess ??
            (existingTarget?.isSandboxTier == true ? false : null),
      );
      isSandbox = !config.standardAccess;
      knownSecrets = config._secrets;
      final accountId = config.accountId.trim();
      if (accountId.isNotEmpty) destination = accountId;
      if (job.mediaItems.isEmpty) {
        throw const _Failure(
          'pin_photo_required',
          'Pinterest requires a photo',
        );
      }
      final board = (existingTarget?.boardId ?? draft?.boardId ?? '').trim();
      if (draft == null || board.isEmpty) {
        throw const _Failure('pin_board_required', 'Select a Pinterest board');
      }
      final session = _Session(this, config, cancelToken);
      knownSecrets = session._secrets;
      final photos = draft.pinterestAllPhotos
          ? job.mediaItems
          : [
              job.mediaItems.firstWhere(
                (photo) => photo.id == job.group.coverMediaId,
                orElse: () => job.mediaItems.first,
              ),
            ];
      final boardId = session.id(board);
      destination ??= boardId;
      final existing =
          existingTarget?.effectiveRemotePostIds ?? const <String>[];
      ids.addAll(existing.map(session.id));
      final description = [
        draft.caption.trim(),
        draft.hashtags.join(' ').trim(),
      ].where((part) => part.isNotEmpty).join('\n\n');
      final fields = {
        'board_id': boardId,
        'title': _limit(draft.title.trim(), 100),
        'description': _limit(description, 800),
      };
      void confirmed(String pinId) {
        ids.add(pinId);
        onProgress?.call(
          PublishTargetStatus.publishing,
          detail: config.standardAccess
              ? 'pin_published'
              : 'pin_published_trial',
          destinationId: safeDestination(),
          isSandbox: isSandbox,
          remotePostId: ids.join(','),
          remotePostIds: List.unmodifiable(ids),
        );
      }

      onProgress?.call(
        PublishTargetStatus.preparingMedia,
        remotePostId: ids.isEmpty ? null : ids.join(','),
        remotePostIds: ids.isEmpty ? null : List.unmodifiable(ids),
        destinationId: safeDestination(),
        isSandbox: isSandbox,
      );
      // On retry, publishing progress must extend the confirmed ID list.
      if (ids.isEmpty) {
        onProgress?.call(
          PublishTargetStatus.publishing,
          detail: 'uploading',
          destinationId: safeDestination(),
          isSandbox: isSandbox,
        );
      }
      for (final photo in photos.skip(ids.length)) {
        await _createPin(
          session,
          photo,
          job.group.stripGps,
          cancelToken,
          fields,
          confirmed,
        );
      }
      return PlatformPublishResult(
        platform: kind,
        destinationId: safeDestination(),
        status: PublishTargetStatus.published,
        isSandbox: isSandbox,
        remotePostIds: List.unmodifiable(ids),
        remotePostId: ids.join(','),
        remoteUrl: config.standardAccess && ids.isNotEmpty
            ? 'https://www.pinterest.com/pin/${ids.first}/'
            : null,
        detail: config.standardAccess
            ? 'pin_published_standard'
            : 'pin_published_trial',
      );
    } catch (error) {
      final failure = cancelToken.isCancelled && error is! _Failure
          ? _cancelled
          : _failure(error);
      return PlatformPublishResult(
        platform: kind,
        destinationId: safeDestination(),
        status: ids.isEmpty
            ? PublishTargetStatus.failed
            : PublishTargetStatus.partialFailed,
        isSandbox: isSandbox,
        remotePostIds: List.unmodifiable(ids),
        remotePostId: ids.isEmpty ? null : ids.join(','),
        errorCode: failure.code,
        errorMessageSafe: SecretSanitizer.redact(
          failure.message,
          knownSecrets: knownSecrets,
        ),
      );
    }
  }

  Future<void> _createPin(
    _Session session,
    MediaItem photo,
    bool stripGps,
    CancelToken cancelToken,
    Map<String, String> fields,
    void Function(String) confirmed,
  ) async {
    final batch = await mediaPreparer.prepareForPinterest(
      [photo],
      stripGps: stripGps,
      cancelToken: cancelToken,
    );
    MediaStagingProvider? staging;
    StagedMediaHandle? handle;
    try {
      final file = batch.files.single;
      final Map<String, String> source;
      if (file.fileSizeBytes <= maxBase64Bytes) {
        source = {
          'source_type': 'image_base64',
          'content_type': 'image/jpeg',
          'data': base64Encode(await File(file.filePath).readAsBytes()),
        };
      } else {
        staging = stagingProviderFactory?.call();
        if (staging == null) {
          throw const _Failure(
            'pin_image_too_large',
            'Pinterest photo too large for direct upload',
          );
        }
        handle = await staging.stageFile(file.filePath, cancelToken);
        source = {
          'source_type': 'image_url',
          'url': handle.publicUrl.toString(),
        };
      }
      final JsonMap response;
      try {
        response = await session.request(
          'pins',
          body: {...fields, 'media_source': source},
        );
      } on PlatformHttpException catch (error) {
        if (error.isCancelled ||
            error.code == PlatformHttpErrorCode.timeout ||
            error.code == PlatformHttpErrorCode.unreachable) {
          throw const _Failure(
            'outcome_unknown',
            'Connection interrupted while confirming Pinterest pin — check Pinterest before retrying',
          );
        }
        rethrow;
      }
      confirmed(session.id(response['id']));
    } finally {
      if (handle != null) {
        try {
          await staging?.deleteStaged(handle);
        } catch (_) {}
      }
      try {
        await staging?.dispose();
      } catch (_) {}
      await batch.cleanup();
    }
  }
}

String _limit(String text, int max) =>
    text.length <= max ? text : String.fromCharCodes(text.runes.take(max));

const _cancelled = _Failure('cancelled', 'Publish cancelled');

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
        : 'Pinterest network request failed',
  ),
  MediaPreparationException() => _Failure(error.code, error.messageSafe),
  _ => const _Failure('pin_failed', 'Pinterest request failed'),
};

final class _Session {
  _Session(this.publisher, this.config, this.cancel)
    : _access = config.accessToken.trim(),
      _secrets = config._secrets {
    if (_access.isEmpty && !config._canRefresh) {
      throw const _Failure(
        'pin_token_required',
        'Pinterest access token required',
      );
    }
  }

  final _PinterestApi publisher;
  final PinterestPublisherConfig config;
  final CancelToken? cancel;
  final List<String> _secrets;
  String _access;
  bool _refreshed = false;

  String text(Object? value, {bool required = false}) {
    if (value == null && !required) return '';
    if (value is! String || (required && value.trim().isEmpty)) {
      throw const FormatException();
    }
    return SecretSanitizer.redact(value, knownSecrets: _secrets);
  }

  String id(Object? value) {
    final raw = value is int ? value.toString() : value;
    final id = text(raw, required: true);
    if (id != raw || !RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(id)) {
      throw const FormatException();
    }
    return id;
  }

  Future<void> _refresh() async {
    final next = await publisher.refreshAccessToken(
      config,
      cancelToken: cancel,
    );
    _refreshed = true;
    _access = next.accessToken;
    _secrets.add(_access);
    if (next.refreshToken case final String refresh) _secrets.add(refresh);
  }

  Future<JsonMap> request(
    String path, {
    List<String> segments = const [],
    Map<String, String>? query,
    JsonMap? body,
  }) async {
    final expiry = config.tokenExpiresAt;
    if (!_refreshed &&
        config._canRefresh &&
        (_access.isEmpty ||
            (expiry != null &&
                expiry.difference(publisher.clock().toUtc()) <=
                    const Duration(minutes: 10)))) {
      await _refresh();
    }
    final uri = appendUriSegments(publisher._base(config), [
      path,
      ...segments,
    ], query);
    while (true) {
      final headers = {HttpHeaders.authorizationHeader: 'Bearer $_access'};
      final response = body == null
          ? await publisher.httpClient.send(
              method: 'GET',
              uri: uri,
              headers: headers,
              cancelToken: cancel,
              timeout: publisher.requestTimeout,
            )
          : await publisher.httpClient.postJson(
              uri: uri,
              headers: headers,
              body: body,
              cancelToken: cancel,
              timeout: publisher.uploadTimeout,
            );
      if (response.statusCode == HttpStatus.unauthorized &&
          !_refreshed &&
          config._canRefresh) {
        await _refresh();
        continue;
      }
      if (!response.isSuccess) {
        throw _Failure(
          'pin_http_${response.statusCode}',
          safeHttpStatusMessage(response.statusCode),
        );
      }
      return response.decodeJsonObject();
    }
  }
}
