import 'dart:async';

import 'package:finepost_domain/finepost_domain.dart';

import 'platform_http.dart';

// A missing bound account must never fall back to another account's credentials.
FutureOr<T?> Function(String?) analyticsConfig<T>(
  FutureOr<T> Function() defaultConfig,
  FutureOr<T?> Function(String?)? resolveConfig,
) =>
    (accountId) => accountId != null && resolveConfig != null
    ? resolveConfig(accountId)
    : defaultConfig();

// Test endpoints may use loopback. Outside loopback credentials stay on the
// platform's HTTPS origin, even when a caller overrides the base URI.
Uri analyticsBase(Uri? override, String origin) {
  final base = override ?? Uri.parse(origin);
  if (parseHttpBaseUri(base.toString()) == null ||
      (!isLoopbackHost(base.host) && base.origin != Uri.parse(origin).origin)) {
    throw ArgumentError('Invalid analytics endpoint');
  }
  return base;
}

int? metricCount(Object? value) {
  if (value == null) return null;
  if (value is int && value >= 0) return value;
  if (value is double &&
      value >= 0 &&
      value.isFinite &&
      value.toInt() == value) {
    return value.toInt();
  }
  throw const FormatException();
}

PlatformMetricsSnapshot analyticsFailure(
  PlatformKind platform,
  DateTime now,
  String code,
) {
  final (availability, safeCode) = switch (code) {
    'ig_token_revoked' ||
    'ig_permission_denied' => (MetricAvailability.permissionDenied, code),
    'ig_http_401' || 'ig_http_403' => (
      MetricAvailability.permissionDenied,
      'ig_permission_denied',
    ),
    'pin_http_401' || 'pin_http_403' => (
      MetricAvailability.permissionDenied,
      'pin_permission_denied',
    ),
    'ig_account_not_accessible' ||
    'ig_rate_limited' ||
    'analytics_config_missing' => (MetricAvailability.failed, code),
    'cancelled' => (MetricAvailability.failed, 'analytics_cancelled'),
    _ => (MetricAvailability.failed, 'analytics_refresh_failed'),
  };
  return PlatformMetricsSnapshot(
    platform: platform,
    capturedAt: now,
    availability: availability,
    errorCode: safeCode,
    noteSafe: safeCode,
  );
}
