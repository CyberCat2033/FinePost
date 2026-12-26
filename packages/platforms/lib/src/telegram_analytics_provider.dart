part of 'telegram_publisher.dart';

final class TelegramAnalyticsProvider implements PlatformAnalyticsProvider {
  TelegramAnalyticsProvider({
    required TelegramPublisherConfig config,
    FutureOr<TelegramPublisherConfig?> Function(String? accountId)?
    resolveConfig,
    Uri? apiBase,
    Uri? embedBaseUri,
    PlatformHttpClient? httpClient,
    DateTime Function()? clock,
  }) : this.dynamic(
         configProvider: () => config,
         resolveConfig: resolveConfig,
         apiBase: apiBase,
         embedBaseUri: embedBaseUri,
         httpClient: httpClient,
         clock: clock,
       );

  TelegramAnalyticsProvider.dynamic({
    required FutureOr<TelegramPublisherConfig> Function() configProvider,
    FutureOr<TelegramPublisherConfig?> Function(String? accountId)?
    resolveConfig,
    Uri? apiBase,
    Uri? embedBaseUri,
    PlatformHttpClient? httpClient,
    DateTime Function()? clock,
  }) : _configProvider = analyticsConfig(configProvider, resolveConfig),
       _apiBase = analyticsBase(apiBase, 'https://api.telegram.org'),
       _embedBase = analyticsBase(embedBaseUri, 'https://t.me'),
       _http = httpClient ?? const PlatformHttpClient(),
       _clock = clock ?? DateTime.now;

  final FutureOr<TelegramPublisherConfig?> Function(String?) _configProvider;
  final Uri _apiBase;
  final Uri _embedBase;
  final PlatformHttpClient _http;
  final DateTime Function() _clock;

  @override
  PlatformKind get kind => PlatformKind.telegram;

  @override
  Future<PlatformMetricsSnapshot> fetchMetrics(
    AnalyticsFetchRequest request,
    CancelToken cancelToken,
  ) async {
    final now = _clock().toUtc();
    try {
      if (cancelToken.isCancelled) throw _cancelled;
      final target = request.target;
      final destination =
          (target.destinationAddress ?? target.destinationId)?.trim() ?? '';
      final url = target.remoteUrl?.trim() ?? '';
      final link = _publicLink.firstMatch(url);
      final private =
          int.tryParse(destination) != null || _privateLink.hasMatch(url);
      final channel = !private && link != null ? '@${link[1]}' : destination;
      if (channel.isEmpty) {
        return PlatformMetricsSnapshot(
          platform: kind,
          capturedAt: now,
          availability: MetricAvailability.unsupported,
          noteSafe: private
              ? 'tg_private_views_unavailable'
              : 'tg_legacy_channel_unknown',
        );
      }
      final accountId = request.accountId ?? request.target.accountId;
      final config = await _configProvider(accountId);
      if (config == null) {
        return analyticsFailure(kind, now, 'analytics_config_missing');
      }
      publisherAccountId(config.accountId, accountId);
      final token = config.botToken.trim();
      if (token.isEmpty) {
        return analyticsFailure(kind, now, 'analytics_config_missing');
      }
      int? subscribers;
      String? countError;
      try {
        final response = await _http.postJson(
          uri: appendUriSegments(_apiBase, ['bot$token', 'getChatMemberCount']),
          body: {'chat_id': channel},
          cancelToken: cancelToken,
        );
        subscribers = _result<int>(response);
        if (subscribers < 0) throw _invalidResponse;
      } catch (_) {
        if (cancelToken.isCancelled) throw _cancelled;
        subscribers = null;
        countError = 'analytics_refresh_failed';
      }

      PlatformMetricsSnapshot snapshot(
        MetricAvailability availability,
        String note, {
        int? views,
        String? error,
      }) => PlatformMetricsSnapshot(
        platform: kind,
        capturedAt: now,
        availability: availability,
        subscribers: subscribers,
        views: views,
        noteSafe: note,
        errorCode: error ?? countError,
      );

      final username = channel.startsWith('@') ? channel.substring(1) : '';
      if (private || !_username.hasMatch(username)) {
        return snapshot(
          MetricAvailability.unsupported,
          'tg_private_views_unavailable',
        );
      }
      final message =
          target.effectiveRemotePostIds.firstOrNull ?? link?[2] ?? '';
      if (!_message.hasMatch(message) ||
          config._safe(username) != username ||
          config._safe(message) != message) {
        return snapshot(
          MetricAvailability.unsupported,
          'tg_embed_views_unavailable',
        );
      }
      final response = await _http.send(
        method: 'GET',
        uri: appendUriSegments(_embedBase, [username, message], {'embed': '1'}),
        maxResponseBytes: 512 * 1024,
        cancelToken: cancelToken,
      );
      if (!response.isSuccess) {
        return snapshot(
          MetricAvailability.failed,
          'analytics_refresh_failed',
          error: 'analytics_refresh_failed',
        );
      }
      final views = _parseViews(response.bodyText);
      if (views == null) {
        return snapshot(
          MetricAvailability.unsupported,
          'tg_embed_views_unavailable',
        );
      }
      return snapshot(
        MetricAvailability.available,
        countError ?? 'tg_embed_and_subscribers',
        views: views,
      );
    } catch (error) {
      return analyticsFailure(
        kind,
        now,
        cancelToken.isCancelled ? 'cancelled' : _failure(error).code,
      );
    }
  }

  static final _privateLink = RegExp(r'^https://t\.me(?::443)?/c/');
  static final _publicLink = RegExp(
    r'^https://t\.me(?::443)?/([A-Za-z][A-Za-z0-9_]{3,31})/([1-9][0-9]{0,18})$',
  );
  static final _username = RegExp(r'^[A-Za-z][A-Za-z0-9_]{3,31}$');
  static final _message = RegExp(r'^[1-9][0-9]{0,18}$');

  // Scan disjoint tags. Never run an unbounded HTML regex on the embed.
  static int? _parseViews(String html) {
    const marker = 'tgme_widget_message_views';
    var cursor = 0;
    while (true) {
      final start = html.indexOf('<', cursor);
      if (start < 0) return null;
      final end = html.indexOf('>', start + 1);
      if (end < 0) return null;
      cursor = end + 1;
      final tag = html.substring(start + 1, end);
      if (!tag.contains(marker)) continue;
      if (!_hasClass(tag, marker)) continue;
      final close = html.indexOf('<', cursor);
      if (close < 0 || close - cursor > 64) return null;
      final text = html
          .substring(cursor, close)
          .trim()
          .replaceAll('&nbsp;', ' ');
      return _parseCount(text);
    }
  }

  static final _quote = RegExp(r'''["']''');
  static final _whitespace = RegExp(r'\s');
  static final _separator = RegExp(r'[,\s]');
  static final _nonDigit = RegExp(r'[^0-9]');

  static bool _hasClass(String tag, String marker) {
    var cursor = 0;
    while (true) {
      final start = tag.indexOf(_quote, cursor);
      if (start < 0) return false;
      final end = tag.indexOf(tag[start], start + 1);
      if (end < 0) return false;
      final key = tag.substring(cursor, start).trimRight();
      if (key.endsWith('=')) {
        final name = key
            .substring(0, key.length - 1)
            .trimRight()
            .split(_whitespace)
            .last;
        if (name == 'class') {
          return tag
              .substring(start + 1, end)
              .split(_whitespace)
              .contains(marker);
        }
      }
      cursor = end + 1;
    }
  }

  static int? _parseCount(String text) {
    if (text.isEmpty) return null;
    final scale = switch (text[text.length - 1].toUpperCase()) {
      'K' => 1000,
      'M' => 1000000,
      _ => 1,
    };
    final number = scale == 1 ? text : text.substring(0, text.length - 1);
    final parts = number.split('.');
    if (parts.length > 2 || (parts.length == 2 && scale == 1)) return null;
    final groups = parts.first.split(_separator);
    if (groups.length > 1 &&
        (groups.first.length > 3 || groups.skip(1).any((g) => g.length != 3))) {
      return null;
    }
    parts.first = groups.join();
    if (parts.any((p) => p.isEmpty || _nonDigit.hasMatch(p))) return null;
    if (scale == 1) return int.tryParse(parts.first);
    final scaled = double.parse(parts.join('.')) * scale;
    return scaled < 0x7fffffffffffffff ? scaled.round() : null;
  }
}
