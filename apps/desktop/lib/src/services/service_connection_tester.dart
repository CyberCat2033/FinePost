import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:finepost_domain/finepost_domain.dart';

typedef _Json = Map<String, dynamic>;

/// Read-only probes. A successful check does not imply publish permissions.
final class LiveServiceConnectionTester implements ServiceConnectionTester {
  LiveServiceConnectionTester({
    this.timeout = const Duration(seconds: 8),
    Uri? telegramApiBase,
    Uri? instagramApiBase,
    Uri? pinterestApiBase,
    Uri? pinterestSandboxApiBase,
    this.r2EndpointBuilder,
    Future<ProcessResult> Function(String, List<String>)? processRunner,
  }) : telegramApiBase =
           telegramApiBase ?? Uri.parse('https://api.telegram.org'),
       instagramApiBase =
           instagramApiBase ?? Uri.parse('https://graph.instagram.com/v22.0'),
       pinterestApiBase =
           pinterestApiBase ?? Uri.parse('https://api.pinterest.com/v5'),
       pinterestSandboxApiBase =
           pinterestSandboxApiBase ??
           Uri.parse('https://api-sandbox.pinterest.com/v5'),
       processRunner = processRunner ?? Process.run;

  final Duration timeout;
  final Uri telegramApiBase;
  final Uri instagramApiBase;
  final Uri pinterestApiBase;
  final Uri pinterestSandboxApiBase;
  final Uri Function(String accountId, String bucketName)? r2EndpointBuilder;
  final Future<ProcessResult> Function(String, List<String>) processRunner;

  @override
  Future<ConnectionCheckResult> testAi({
    required String baseUrl,
    String? apiKey,
  }) => _check('AI', [apiKey ?? ''], () async {
    final base = _baseUri(baseUrl);
    if (base == null) {
      throw const _Failure('Enter a valid HTTP or HTTPS base URL');
    }

    // Either API may be absent on an otherwise healthy server.
    final names = <String>{};
    Exception? firstFailure;
    var connected = false;
    for (final (uri, listKey, nameKey) in [
      (_endpoint(base, ['models']), 'data', 'id'),
      (base.resolve('/api/tags'), 'models', 'name'),
    ]) {
      try {
        final response = await _request(uri, bearer: apiKey);
        final entries = response[listKey];
        if (entries is! List<dynamic>) throw const FormatException();
        final models = [
          for (final entry in entries)
            if (entry is _Json)
              if (entry[nameKey] case final String name
                  when name.trim().isNotEmpty)
                name.trim(),
        ];
        if (entries.isNotEmpty && models.isEmpty) throw const FormatException();
        names.addAll(models);
        connected = true;
      } on Exception catch (error) {
        firstFailure ??= error;
      }
    }
    if (!connected) throw firstFailure!;
    return _Details(
      'Connected · ${names.length} models available',
      models: names.toList()..sort(),
    );
  });

  @override
  Future<ConnectionCheckResult> testTelegram({
    required String botToken,
    String channelId = '',
  }) => _check('Telegram', [botToken], () async {
    final token = botToken.trim();
    if (token.isEmpty) throw const _Failure('Enter a bot token');
    final channel = channelId.trim();

    Future<_Json> get(String method, [Map<String, String>? query]) async {
      final uri = _endpoint(telegramApiBase, ['bot$token', method], query);
      final response = await _request(uri);
      final result = response['result'];
      if (response['ok'] != true || result is! _Json) {
        throw _Failure('$method failed');
      }
      return result;
    }

    final username = _requiredString((await get('getMe'))['username']);
    final metadata = {'botUsername': username};
    if (channel.isEmpty) {
      return _Details('@$username connected', metadata: metadata);
    }

    final chat = await get('getChat', {'chat_id': channel});
    final title = _requiredString(chat['title']);
    metadata['channelTitle'] = title;
    final linked = chat['linked_chat_id'];
    if (linked != null) metadata['discussionGroupId'] = _id(linked);
    return _Details(
      '@$username · Channel "$title"${linked == null ? '' : ' (discussion linked)'}',
      metadata: metadata,
    );
  });

  @override
  Future<ConnectionCheckResult> testInstagram({
    required String accessToken,
    String userId = '',
  }) => _check('Instagram', [accessToken], () async {
    if (accessToken.trim().isEmpty) {
      throw const _Failure('Enter an access token');
    }
    final account = await _request(
      _endpoint(instagramApiBase, ['me'], {'fields': 'id,username'}),
      bearer: accessToken,
    );
    final username = _requiredString(account['username']);
    return _Details(
      '@$username connected',
      metadata: {'instagramUserId': _id(account['id']), 'username': username},
    );
  });

  @override
  Future<ConnectionCheckResult> testPinterest({
    String accessToken = '',
    String appId = '',
    String appSecret = '',
    bool standardAccess = false,
  }) => _check(
    'Pinterest',
    [accessToken, appSecret],
    () async {
      if (accessToken.trim().isEmpty) {
        if (appId.trim().isEmpty || appSecret.trim().isEmpty) {
          throw const _Failure(
            'Enter an access token or both app ID and app secret',
          );
        }
        return const _Details(
          'App credentials saved (connect OAuth access token to verify account)',
          metadata: {'mode': 'app_only'},
        );
      }
      final base = standardAccess ? pinterestApiBase : pinterestSandboxApiBase;
      final account = await _request(
        _endpoint(base, ['user_account']),
        bearer: accessToken,
      );
      final username = _requiredString(account['username']);
      return _Details(
        '@$username connected',
        metadata: {
          'username': username,
          if (account['account_type'] case final String type)
            'account_type': type,
        },
      );
    },
    accessTier: standardAccess ? 'standard' : 'trial',
  );

  @override
  Future<ConnectionCheckResult> testCloudflared({String binaryPath = ''}) =>
      _check('cloudflared', const [], () async {
        final path = binaryPath.trim();
        final result = await processRunner(
          path.isEmpty ? 'cloudflared' : path,
          ['--version'],
        ).timeout(timeout);
        if (result.exitCode != 0) {
          throw _Failure('Version check failed (exit ${result.exitCode})');
        }
        final version = [result.stdout, result.stderr]
            .whereType<String>()
            .expand(const LineSplitter().convert)
            .map((line) => line.trim())
            .where((line) => line.isNotEmpty)
            .firstOrNull;
        if (version == null) throw const _Failure('No version reported');
        return _Details(version, metadata: {'version': version});
      });

  @override
  Future<ConnectionCheckResult> testR2({
    required String accountId,
    required String bucketName,
    required String publicBaseUrl,
    required String accessKeyId,
    required String secretAccessKey,
  }) => _check('R2', [accessKeyId, secretAccessKey], () async {
    final account = accountId.trim();
    final bucket = bucketName.trim();
    final key = accessKeyId.trim();
    final secret = secretAccessKey.trim();
    if ([account, bucket, publicBaseUrl.trim(), key, secret].contains('')) {
      throw const _Failure('Fill in all five R2 fields');
    }
    if (_baseUri(publicBaseUrl)?.scheme != 'https') {
      throw const _Failure('Enter a valid HTTPS public base URL');
    }
    if (!RegExp(r'^[A-Za-z0-9-]+$').hasMatch(account) ||
        !RegExp(r'^[A-Za-z0-9-]+$').hasMatch(bucket)) {
      throw const _Failure('Invalid account ID or bucket name');
    }
    final uri =
        r2EndpointBuilder?.call(account, bucket) ??
        Uri.https('$account.r2.cloudflarestorage.com', '/$bucket');
    await _request(uri, headHeaders: _signedHead(uri, key, secret));
    return _Details('R2 bucket "$bucket" reachable (read-only check)');
  });

  Future<_Json> _request(
    Uri uri, {
    String? bearer,
    Map<String, String>? headHeaders,
  }) async {
    final client = HttpClient()..connectionTimeout = timeout;
    Future<_Json> send() async {
      final request = headHeaders == null
          ? await client.getUrl(uri)
          : await client.headUrl(uri);
      request.followRedirects = false;
      headHeaders?.forEach(request.headers.set);
      final token = bearer?.trim() ?? '';
      if (token.isNotEmpty) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        final status = switch (response.statusCode) {
          HttpStatus.unauthorized => 'HTTP 401 · Authentication failed',
          HttpStatus.forbidden => 'HTTP 403 · Access denied',
          HttpStatus.notFound => 'HTTP 404 · Resource not found',
          _ => 'HTTP ${response.statusCode}',
        };
        throw _Failure(status);
      }
      if (headHeaders != null) return const {};
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response) {
        if (bytes.length + chunk.length > 4 * 1024 * 1024) {
          throw const _Failure('Response too large');
        }
        bytes.add(chunk);
      }
      final data = jsonDecode(utf8.decode(bytes.takeBytes()));
      if (data is! _Json) throw const FormatException();
      return data;
    }

    try {
      return await send().timeout(timeout);
    } finally {
      client.close(force: true);
    }
  }
}

Uri? _baseUri(String input) {
  final uri = Uri.tryParse(input.trim());
  if (uri == null ||
      !['http', 'https'].contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.host.contains('%') ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      uri.port > 65535) {
    return null;
  }
  return uri;
}

Uri _endpoint(Uri base, List<String> segments, [Map<String, String>? query]) =>
    base.replace(
      pathSegments: [
        ...base.pathSegments.where((s) => s.isNotEmpty),
        ...segments,
      ],
      queryParameters: query,
    );

String _requiredString(Object? value) {
  if (value is String && value.trim().isNotEmpty) return value.trim();
  throw const FormatException();
}

String _id(Object? value) =>
    value is int ? value.toString() : _requiredString(value);

final class _Details {
  const _Details(
    this.message, {
    this.models = const [],
    this.metadata = const {},
  });
  final String message;
  final List<String> models;
  final Map<String, String> metadata;
}

final class _Failure implements Exception {
  const _Failure(this.reason);
  final String reason;
}

// Only locally constructed reasons are safe. Exceptions may include request
// URLs, authorization headers, process arguments or parts of a response body.
Future<ConnectionCheckResult> _check(
  String service,
  List<String> secrets,
  Future<_Details> Function() probe, {
  String? accessTier,
}) async {
  String safe(String value) =>
      SecretSanitizer.redact(value, knownSecrets: secrets);
  try {
    final details = await probe();
    return ConnectionCheckResult(
      ok: true,
      messageSafe: safe(details.message),
      accessTier: accessTier,
      discoveredModels: details.models.map(safe).toList(),
      metadata: details.metadata.map(
        (key, value) => MapEntry(key, safe(value)),
      ),
    );
  } catch (error) {
    final reason = switch (error) {
      _Failure(:final reason) => reason,
      TimeoutException() => 'Connection timed out',
      ProcessException() => 'Executable not found or could not be started',
      FormatException() => 'Invalid response',
      SocketException() => 'Could not reach server',
      HandshakeException() => 'TLS handshake failed',
      _ => 'Connection check failed',
    };
    return ConnectionCheckResult(
      ok: false,
      messageSafe: safe('$service · $reason'),
      accessTier: accessTier,
    );
  }
}

// SigV4 for S3 HeadBucket. The request has no query or payload.
Map<String, String> _signedHead(Uri uri, String key, String secret) {
  const payload =
      'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855';
  const signedHeaders = 'host;x-amz-content-sha256;x-amz-date';
  final utc = DateTime.now().toUtc().toIso8601String();
  final timestamp = "${utc.substring(0, 19).replaceAll(RegExp('[-:]'), '')}Z";
  final date = timestamp.substring(0, 8);
  final scope = '$date/auto/s3/aws4_request';
  final canonical = [
    'HEAD',
    uri.path.isEmpty ? '/' : uri.path,
    '',
    'host:${uri.authority}',
    'x-amz-content-sha256:$payload',
    'x-amz-date:$timestamp',
    '',
    signedHeaders,
    payload,
  ].join('\n');
  final digest = sha256.convert(utf8.encode(canonical));
  final toSign = 'AWS4-HMAC-SHA256\n$timestamp\n$scope\n$digest';

  List<int> signingKey = utf8.encode('AWS4$secret');
  for (final part in [date, 'auto', 's3', 'aws4_request']) {
    signingKey = Hmac(sha256, signingKey).convert(utf8.encode(part)).bytes;
  }
  final signature = Hmac(sha256, signingKey).convert(utf8.encode(toSign));
  return {
    'x-amz-content-sha256': payload,
    'x-amz-date': timestamp,
    HttpHeaders.authorizationHeader:
        'AWS4-HMAC-SHA256 Credential=$key/$scope, '
        'SignedHeaders=$signedHeaders, Signature=$signature',
  };
}
