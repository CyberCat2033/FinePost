part of 'instagram_publisher.dart';

final class InstagramAnalyticsProvider
    with _InstagramApi
    implements PlatformAnalyticsProvider {
  InstagramAnalyticsProvider({
    required InstagramPublisherConfig config,
    FutureOr<InstagramPublisherConfig?> Function(String? accountId)?
    resolveConfig,
    Uri? graphBaseUri,
    Uri? facebookGraphBaseUri,
    InstagramTokenRefreshCallback? onTokenRefreshed,
    InstagramRefreshCoordinator? refreshCoordinator,
    Duration tokenRefreshWindow = const Duration(days: 7),
    PlatformHttpClient? httpClient,
    DateTime Function()? clock,
  }) : this.dynamic(
         configProvider: () => config,
         resolveConfig: resolveConfig,
         graphBaseUri: graphBaseUri,
         facebookGraphBaseUri: facebookGraphBaseUri,
         onTokenRefreshed: onTokenRefreshed,
         refreshCoordinator: refreshCoordinator,
         tokenRefreshWindow: tokenRefreshWindow,
         httpClient: httpClient,
         clock: clock,
       );

  InstagramAnalyticsProvider.dynamic({
    required FutureOr<InstagramPublisherConfig> Function() configProvider,
    FutureOr<InstagramPublisherConfig?> Function(String? accountId)?
    resolveConfig,
    Uri? graphBaseUri,
    Uri? facebookGraphBaseUri,
    this.onTokenRefreshed,
    InstagramRefreshCoordinator? refreshCoordinator,
    this.tokenRefreshWindow = const Duration(days: 7),
    PlatformHttpClient? httpClient,
    DateTime Function()? clock,
  }) : _configProvider = analyticsConfig(configProvider, resolveConfig),
       refreshCoordinator = refreshCoordinator ?? InstagramRefreshCoordinator(),
       apiBase = analyticsBase(graphBaseUri, _instagramGraph),
       facebookApiBase = analyticsBase(facebookGraphBaseUri, _facebookGraph),
       httpClient = httpClient ?? const PlatformHttpClient(),
       clock = clock ?? DateTime.now;

  final FutureOr<InstagramPublisherConfig?> Function(String?) _configProvider;
  @override
  final Uri apiBase;
  @override
  final Uri facebookApiBase;
  @override
  Uri get refreshApiBase => Uri.parse(apiBase.origin);
  @override
  final InstagramTokenRefreshCallback? onTokenRefreshed;
  @override
  final InstagramRefreshCoordinator refreshCoordinator;
  @override
  final Duration tokenRefreshWindow;
  @override
  final PlatformHttpClient httpClient;
  @override
  final DateTime Function() clock;
  @override
  Duration get requestTimeout => PlatformHttpClient.defaultTimeout;

  @override
  PlatformKind get kind => PlatformKind.instagram;

  @override
  Future<PlatformMetricsSnapshot> fetchMetrics(
    AnalyticsFetchRequest request,
    CancelToken cancelToken,
  ) async {
    final now = clock().toUtc();
    try {
      if (cancelToken.isCancelled) throw _cancelled;
      final accountId = request.accountId ?? request.target.accountId;
      final config = await _configProvider(accountId);
      final id = request.target.effectiveRemotePostIds.firstOrNull;
      if (config == null || id == null || config.accessToken.trim().isEmpty) {
        return analyticsFailure(kind, now, 'analytics_config_missing');
      }
      final graph = _Graph(this, config._boundTo(accountId), cancelToken);
      final mediaId = graph.id(id);
      if (config.supportsTokenRefresh) {
        await graph.refreshIfNeeded(config.tokenExpiresAt);
      }
      final post = await graph.request(
        [mediaId],
        fields: 'like_count,comments_count,permalink',
        retryAuth: false,
      );
      final likes = metricCount(post['like_count']);
      final comments = metricCount(post['comments_count']);
      final metrics = <String, int?>{};
      String? note;
      try {
        final insights = await graph.request(
          [mediaId, 'insights'],
          metric: 'views,reach,saved,shares',
          retryAuth: false,
        );
        final data = insights['data'];
        if (data is! List<Object?>) throw const FormatException();
        for (final entry in data) {
          if (entry is! JsonMap || entry['name'] is! String) {
            throw const FormatException();
          }
          final name = entry['name'] as String;
          if (!const {'views', 'reach', 'saved', 'shares'}.contains(name)) {
            continue;
          }
          final value = switch (entry) {
            {'values': [{'value': final value}, ...]} => value,
            {'total_value': {'value': final value}} => value,
            _ => null,
          };
          metrics[name] = metricCount(value);
        }
      } on _Failure catch (error) {
        switch (error.code) {
          case 'ig_http_403' || 'ig_permission_denied':
            note = 'ig_insights_permission_missing';
          // Instagram Login cannot attribute a missing media object to a SUAT assignment.
          case 'ig_account_not_accessible'
              when config.authMode == InstagramAuthMode.instagramLogin:
            return analyticsFailure(kind, now, 'analytics_refresh_failed');
          case 'ig_graph_invalid_request' || 'ig_http_400':
            note = 'ig_insights_unavailable';
          default:
            rethrow;
        }
      }
      return PlatformMetricsSnapshot(
        platform: kind,
        availability: MetricAvailability.available,
        capturedAt: now,
        likes: likes,
        comments: comments,
        views: metrics['views'],
        reach: metrics['reach'],
        saves: metrics['saved'],
        shares: metrics['shares'],
        noteSafe: note,
      );
    } catch (error) {
      return analyticsFailure(
        kind,
        now,
        cancelToken.isCancelled ? 'cancelled' : _failure(error).code,
      );
    }
  }
}
