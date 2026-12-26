part of 'pinterest_publisher.dart';

final class PinterestAnalyticsProvider
    with _PinterestApi
    implements PlatformAnalyticsProvider {
  PinterestAnalyticsProvider({
    required PinterestPublisherConfig config,
    FutureOr<PinterestPublisherConfig?> Function(String? accountId)?
    resolveConfig,
    Uri? apiBaseUri,
    Uri? sandboxApiBaseUri,
    PinterestTokenRefreshCallback? onTokenRefreshed,
    PinterestRefreshCoordinator? refreshCoordinator,
    PlatformHttpClient? httpClient,
    DateTime Function()? clock,
  }) : this.dynamic(
         configProvider: () => config,
         resolveConfig: resolveConfig,
         apiBaseUri: apiBaseUri,
         sandboxApiBaseUri: sandboxApiBaseUri,
         onTokenRefreshed: onTokenRefreshed,
         refreshCoordinator: refreshCoordinator,
         httpClient: httpClient,
         clock: clock,
       );

  PinterestAnalyticsProvider.dynamic({
    required FutureOr<PinterestPublisherConfig> Function() configProvider,
    FutureOr<PinterestPublisherConfig?> Function(String? accountId)?
    resolveConfig,
    Uri? apiBaseUri,
    Uri? sandboxApiBaseUri,
    this.onTokenRefreshed,
    PinterestRefreshCoordinator? refreshCoordinator,
    PlatformHttpClient? httpClient,
    DateTime Function()? clock,
  }) : _configProvider = analyticsConfig(configProvider, resolveConfig),
       refreshCoordinator = refreshCoordinator ?? PinterestRefreshCoordinator(),
       liveApiBase = _v5(
         analyticsBase(apiBaseUri, 'https://api.pinterest.com/v5'),
       ),
       sandboxApiBase = _v5(
         analyticsBase(
           sandboxApiBaseUri,
           'https://api-sandbox.pinterest.com/v5',
         ),
       ),
       httpClient = httpClient ?? const PlatformHttpClient(),
       clock = clock ?? DateTime.now;

  static Uri _v5(Uri base) =>
      base.pathSegments.where((s) => s.isNotEmpty).lastOrNull == 'v5'
      ? base
      : appendUriSegments(base, ['v5']);

  final FutureOr<PinterestPublisherConfig?> Function(String?) _configProvider;
  @override
  final Uri liveApiBase;
  @override
  final Uri sandboxApiBase;
  @override
  final PinterestTokenRefreshCallback? onTokenRefreshed;
  @override
  final PinterestRefreshCoordinator refreshCoordinator;
  @override
  final PlatformHttpClient httpClient;
  @override
  final DateTime Function() clock;
  @override
  Duration get requestTimeout => PlatformHttpClient.defaultTimeout;

  @override
  PlatformKind get kind => PlatformKind.pinterest;

  static const _names = ['IMPRESSION', 'SAVE', 'PIN_CLICK', 'OUTBOUND_CLICK'];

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
      if (config == null) {
        return analyticsFailure(kind, now, 'analytics_config_missing');
      }
      final target = request.target;
      final isSandbox =
          target.isSandbox ??
          (target.detail == 'pin_published_trial' || !config.standardAccess);
      if (isSandbox) {
        return PlatformMetricsSnapshot(
          platform: kind,
          availability: MetricAvailability.sandbox,
          capturedAt: now,
          noteSafe: 'pin_sandbox_no_analytics',
        );
      }
      final ids = target.effectiveRemotePostIds;
      if (ids.isEmpty ||
          (config.accessToken.trim().isEmpty && !config._canRefresh)) {
        return analyticsFailure(kind, now, 'analytics_config_missing');
      }
      final session = _Session(
        this,
        config._boundTo(accountId, standard: true),
        cancelToken,
      );
      final earliest = now.subtract(const Duration(days: 89));
      final created = request.run.createdAt.toUtc();
      final start = created.isBefore(earliest)
          ? earliest
          : created.isAfter(now)
          ? now
          : created;
      final query = {
        'start_date': start.toIso8601String().substring(0, 10),
        'end_date': now.toIso8601String().substring(0, 10),
        'metric_types': _names.join(','),
      };
      final totals = <String, int>{};
      final presentCount = <String, int>{};
      for (final id in ids) {
        final data = await session.request(
          'pins',
          segments: [session.id(id), 'analytics'],
          query: query,
        );
        final all = data['all'];
        if (all is! JsonMap) throw const FormatException();
        final summary = all['summary_metrics'] as JsonMap?;
        final daily = all['daily_metrics'] as List<Object?>?;
        for (final name in _names) {
          var count = metricCount(summary?[name]);
          if (count == null && daily != null) {
            for (final day in daily) {
              if (day case {'metrics': final JsonMap metrics}) {
                final value = metricCount(metrics[name]);
                if (value != null) count = (count ?? 0) + value;
              }
            }
          }
          if (count != null) {
            totals[name] = (totals[name] ?? 0) + count;
            presentCount[name] = (presentCount[name] ?? 0) + 1;
          }
        }
      }
      totals.removeWhere((name, _) => presentCount[name] != ids.length);
      return PlatformMetricsSnapshot(
        platform: kind,
        availability: MetricAvailability.available,
        capturedAt: now,
        views: totals['IMPRESSION'],
        saves: totals['SAVE'],
        clicks: totals['PIN_CLICK'],
        outboundClicks: totals['OUTBOUND_CLICK'],
        noteSafe: totals.length < presentCount.length
            ? 'pin_partial_metrics'
            : null,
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
