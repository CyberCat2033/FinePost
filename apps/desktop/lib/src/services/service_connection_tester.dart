import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:finepost_ai_client/finepost_ai_client.dart';
import 'package:finepost_platforms/finepost_platforms.dart';

typedef _Json = Map<String, dynamic>;

/// Read-only probes. A successful check does not imply publish permissions.
final class LiveServiceConnectionTester implements AiProviderConnectionTester {
  LiveServiceConnectionTester({
    this.timeout = const Duration(seconds: 8),
    Uri? telegramApiBase,
    Uri? instagramApiBase,
    Uri? facebookApiBase,
    Uri? pinterestApiBase,
    Uri? pinterestSandboxApiBase,
    this.r2EndpointBuilder,
    Future<ProcessResult> Function(String, List<String>)? processRunner,
  }) : telegramApiBase =
           telegramApiBase ?? Uri.parse('https://api.telegram.org'),
       instagramApiBase =
           instagramApiBase ?? Uri.parse('https://graph.instagram.com/v22.0'),
       facebookApiBase =
           facebookApiBase ?? Uri.parse('https://graph.facebook.com/v22.0'),
       pinterestApiBase =
           pinterestApiBase ?? Uri.parse('https://api.pinterest.com/v5'),
       pinterestSandboxApiBase =
           pinterestSandboxApiBase ??
           Uri.parse('https://api-sandbox.pinterest.com/v5'),
       _processRunner = processRunner;

  final Duration timeout;
  final Uri telegramApiBase;
  final Uri instagramApiBase;
  final Uri facebookApiBase;
  final Uri pinterestApiBase;
  final Uri pinterestSandboxApiBase;
  final Uri Function(String accountId, String bucketName)? r2EndpointBuilder;
  final Future<ProcessResult> Function(String, List<String>)? _processRunner;

  @override
  Future<ConnectionCheckResult> testAi({
    required String baseUrl,
    String? apiKey,
    AiProviderPreset preset = AiProviderPreset.local,
  }) async {
    final client = OpenAiCompatibleVlmClient(
      baseUrl: baseUrl,
      model: '',
      preset: preset,
      apiKey: apiKey,
      probeTimeout: timeout,
    );
    try {
      return await client.testConnection();
    } finally {
      client.dispose();
    }
  }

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
    InstagramAuthMode authMode = InstagramAuthMode.instagramLogin,
  }) => InstagramPublisher(
    config: InstagramPublisherConfig(
      accessToken: accessToken,
      userId: userId,
      authMode: authMode,
    ),
    stagingProviderFactory: _unusedStaging,
    apiBase: instagramApiBase,
    facebookApiBase: facebookApiBase,
    requestTimeout: timeout,
  ).testConnection();

  static MediaStagingProvider _unusedStaging() =>
      throw UnsupportedError('Staging unused during connection check');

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
      CloudflaredTunnelStaging(
        config: CloudflaredConfig(binaryPath: binaryPath),
        processRunner: _processRunner,
        checkTimeout: timeout,
      ).testConnection();

  @override
  Future<ConnectionCheckResult> testR2({
    required String accountId,
    required String bucketName,
    required String publicBaseUrl,
    required String accessKeyId,
    required String secretAccessKey,
  }) => CloudflareR2Staging(
    config: CloudflareR2Config(
      accountId: accountId,
      bucketName: bucketName,
      publicBaseUrl: publicBaseUrl,
      accessKeyId: accessKeyId,
      secretAccessKey: secretAccessKey,
    ),
    endpointBuilder: r2EndpointBuilder == null
        ? null
        : (account, bucket, _) => r2EndpointBuilder!(account, bucket),
    timeout: timeout,
  ).testConnection();

  Future<_Json> _request(Uri uri, {String? bearer}) async {
    final client = HttpClient()..connectionTimeout = timeout;
    Future<_Json> send() async {
      final request = await client.getUrl(uri);
      request.followRedirects = false;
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
  const _Details(this.message, {this.metadata = const {}});
  final String message;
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
