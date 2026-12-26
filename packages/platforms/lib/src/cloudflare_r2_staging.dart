import 'dart:async';
import 'dart:io';
import 'package:crypto/crypto.dart';

import 'package:finepost_domain/finepost_domain.dart';

import 'aws_sigv4.dart';
import 'platform_http.dart';

final class StagingException implements Exception {
  const StagingException(this.code, this.messageSafe);

  final String code;
  final String messageSafe;

  @override
  String toString() => 'StagingException($code: $messageSafe)';
}

final class CloudflareR2Config {
  const CloudflareR2Config({
    required this.accountId,
    required this.bucketName,
    required this.publicBaseUrl,
    required this.accessKeyId,
    required this.secretAccessKey,
  });

  final String accountId;
  final String bucketName;
  final String publicBaseUrl;
  final String accessKeyId;
  final String secretAccessKey;

  String _safe(String message) => SecretSanitizer.redact(
    message,
    knownSecrets: [accessKeyId, secretAccessKey],
  );

  Uri _validate() {
    if ([
      accountId,
      bucketName,
      publicBaseUrl,
      accessKeyId,
      secretAccessKey,
    ].any((value) => value.trim().isEmpty)) {
      throw const StagingException(
        'invalid_config',
        'Fill in all five R2 fields',
      );
    }
    final base = parseHttpBaseUri(publicBaseUrl, httpsOnly: true);
    if (base == null) {
      throw const StagingException(
        'invalid_config',
        'Enter a valid HTTPS public base URL',
      );
    }
    final validName = RegExp(r'^[A-Za-z0-9-]+$');
    if (!validName.hasMatch(accountId.trim()) ||
        !validName.hasMatch(bucketName.trim())) {
      throw const StagingException(
        'invalid_config',
        'Invalid account ID or bucket name',
      );
    }
    return base;
  }
}

typedef R2EndpointBuilder =
    Uri Function(String accountId, String bucketName, String? objectKey);

final class CloudflareR2Staging implements MediaStagingProvider {
  CloudflareR2Staging({
    required CloudflareR2Config config,
    R2EndpointBuilder? endpointBuilder,
    PlatformHttpClient httpClient = const PlatformHttpClient(),
    Duration timeout = PlatformHttpClient.defaultUploadTimeout,
    DateTime Function() clock = DateTime.now,
  }) : this.dynamic(
         configProvider: () => config,
         endpointBuilder: endpointBuilder,
         httpClient: httpClient,
         timeout: timeout,
         clock: clock,
       );

  CloudflareR2Staging.dynamic({
    required FutureOr<CloudflareR2Config> Function() configProvider,
    this.endpointBuilder,
    this.httpClient = const PlatformHttpClient(),
    this.timeout = PlatformHttpClient.defaultUploadTimeout,
    this.clock = DateTime.now,
  }) : _configProvider = configProvider;

  final FutureOr<CloudflareR2Config> Function() _configProvider;
  final R2EndpointBuilder? endpointBuilder;
  final PlatformHttpClient httpClient;
  final Duration timeout;
  final DateTime Function() clock;
  final Map<String, CloudflareR2Config> _uploadedConfigs =
      <String, CloudflareR2Config>{};

  @override
  StagingProviderKind get kind => StagingProviderKind.cloudflareR2;

  Future<T> _withConfig<T>(
    Future<T> Function(CloudflareR2Config, Uri) action,
  ) async {
    final CloudflareR2Config config;
    try {
      config = await _configProvider();
    } catch (_) {
      throw const StagingException(
        'invalid_config',
        'Could not load R2 settings',
      );
    }
    try {
      return await action(config, config._validate());
    } catch (error) {
      final (code, message) = switch (error) {
        StagingException() => (error.code, error.messageSafe),
        PlatformHttpException() => (error.code.name, error.messageSafe),
        FileSystemException() => (
          'file_error',
          'Could not read the staged photo',
        ),
        _ => ('r2_error', 'R2 request failed'),
      };
      throw StagingException(code, config._safe(message));
    }
  }

  Future<void> _send(
    CloudflareR2Config config,
    String method, {
    String? key,
    File? file,
    CancelToken? cancelToken,
    Duration? timeoutOverride,
  }) async {
    final account = config.accountId.trim();
    final bucket = config.bucketName.trim();
    final uri =
        endpointBuilder?.call(account, bucket, key) ??
        Uri.https(
          '$account.r2.cloudflarestorage.com',
          key == null ? '/$bucket' : '/$bucket/$key',
        );
    final hash = file == null
        ? null
        : await sha256
              .bind(
                file.openRead().map((chunk) {
                  if (cancelToken?.isCancelled == true) {
                    throw const StagingException(
                      'cancelled',
                      'Staging cancelled',
                    );
                  }
                  return chunk;
                }),
              )
              .first;
    final response = await httpClient.send(
      method: method,
      uri: uri,
      headers: AwsSigV4Signer.signS3Request(
        method: method,
        uri: uri,
        accessKeyId: config.accessKeyId.trim(),
        secretAccessKey: config.secretAccessKey.trim(),
        payloadSha256: hash?.toString(),
        contentType: file == null
            ? null
            : key!.endsWith('.mp4')
            ? 'video/mp4'
            : 'image/jpeg',
        cacheControl: method == 'PUT' ? 'no-store' : null,
        now: clock(),
      ),
      bodyFile: file,
      cancelToken: cancelToken,
      timeout: timeoutOverride ?? timeout,
    );
    final status = response.statusCode;
    final ok = method == 'DELETE'
        ? const {200, 204, 404}.contains(status)
        : response.isSuccess;
    if (!ok) {
      throw StagingException(
        'r2_http',
        'R2 $method · ${safeHttpStatusMessage(status)}',
      );
    }
  }

  Future<ConnectionCheckResult> testConnection() async {
    try {
      return await _withConfig((config, _) async {
        await _send(config, 'HEAD');
        return ConnectionCheckResult(
          ok: true,
          messageSafe: config._safe(
            'R2 bucket "${config.bucketName.trim()}" reachable (read-only check)',
          ),
        );
      });
    } on StagingException catch (error) {
      return ConnectionCheckResult(ok: false, messageSafe: error.messageSafe);
    }
  }

  @override
  Future<StagedMediaHandle> stageFile(String path, CancelToken cancelToken) =>
      _withConfig((config, base) async {
        if (cancelToken.isCancelled) {
          throw const StagingException('cancelled', 'Staging cancelled');
        }
        final file = File(path);
        if (!await file.exists()) {
          throw const StagingException(
            'source_missing',
            'Staged photo not found',
          );
        }
        if (await file.length() == 0) {
          throw const StagingException('source_empty', 'Staged photo is empty');
        }
        final ext = path.toLowerCase().endsWith('.mp4') ? 'mp4' : 'jpg';
        final name = '${randomHexToken(16)}.$ext';
        final key = 'staging/$name';
        _uploadedConfigs[key] = config;
        try {
          await _send(
            config,
            'PUT',
            key: key,
            file: file,
            cancelToken: cancelToken,
          );
        } catch (error) {
          // If the PUT response was lost or cancelled in-flight, trigger a
          // bounded best-effort DELETE against the same snapshotted bucket.
          final maybeUploaded =
              error is PlatformHttpException &&
              (error.isCancelled ||
                  error.code == PlatformHttpErrorCode.timeout ||
                  error.code == PlatformHttpErrorCode.unreachable);
          if (maybeUploaded) {
            final cleanup = _send(
              config,
              'DELETE',
              key: key,
              timeoutOverride: const Duration(seconds: 4),
            ).then<void>((_) {}, onError: (Object _) {});
            if (error.isCancelled) {
              unawaited(cleanup);
            } else {
              await cleanup;
            }
          }
          _uploadedConfigs.remove(key);
          rethrow;
        }
        return StagedMediaHandle(
          publicUrl: appendUriSegments(base, ['staging', name]),
          cleanupKey: key,
        );
      });

  @override
  Future<void> deleteStaged(StagedMediaHandle handle) async {
    final key = handle.cleanupKey;
    if (!RegExp(r'^staging/[A-Za-z0-9_-][A-Za-z0-9_.-]*$').hasMatch(key) ||
        key.contains('..')) {
      throw const StagingException('invalid_key', 'Invalid R2 cleanup key');
    }
    final snapped = _uploadedConfigs[key];
    if (snapped != null) {
      try {
        await _send(snapped, 'DELETE', key: key);
        _uploadedConfigs.remove(key);
        return;
      } catch (error) {
        final (code, message) = switch (error) {
          StagingException() => (error.code, error.messageSafe),
          PlatformHttpException() => (error.code.name, error.messageSafe),
          _ => ('r2_error', 'R2 cleanup failed'),
        };
        throw StagingException(code, snapped._safe(message));
      }
    }
    return _withConfig((config, _) async {
      await _send(config, 'DELETE', key: key);
    });
  }

  @override
  Future<void> dispose() async {}
}
