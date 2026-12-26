import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:finepost_domain/finepost_domain.dart';

import 'prompt_builder.dart';
import 'response_parser.dart';
import 'serial_queue.dart';
import 'video_frames.dart';

typedef _Json = Map<String, Object?>;

/// Endpoint configuration resolved per call so Settings edits take effect
/// immediately without recreating the client or breaking queue serialization.
final class VlmEndpointConfig {
  const VlmEndpointConfig({
    required this.baseUrl,
    required this.model,
    this.apiKey,
  });

  final String baseUrl;
  final String model;
  final String? apiKey;
}

/// OpenAI-compatible local VLM client supporting Ollama and `llama-server`.
///
/// Heavy generations execute strictly sequentially (`concurrency = 1`) and
/// support immediate socket-level cancellation.
final class OpenAiCompatibleVlmClient implements VlmClient {
  OpenAiCompatibleVlmClient({
    required String baseUrl,
    required String model,
    String? apiKey,
    this.mediaCore,
    this.probeTimeout = defaultProbeTimeout,
    this.generationTimeout = defaultGenerationTimeout,
    this.maxResponseBytes = defaultMaxResponseBytes,
  }) : _configProvider = (() =>
           VlmEndpointConfig(baseUrl: baseUrl, model: model, apiKey: apiKey));

  OpenAiCompatibleVlmClient.dynamic({
    required FutureOr<VlmEndpointConfig> Function() configProvider,
    this.mediaCore,
    this.probeTimeout = defaultProbeTimeout,
    this.generationTimeout = defaultGenerationTimeout,
    this.maxResponseBytes = defaultMaxResponseBytes,
  }) : _configProvider = configProvider;

  static const Duration defaultProbeTimeout = Duration(seconds: 8);
  static const Duration defaultGenerationTimeout = Duration(seconds: 180);
  static const int defaultMaxResponseBytes = 4 * 1024 * 1024;

  final FutureOr<VlmEndpointConfig> Function() _configProvider;
  final MediaCoreClient? mediaCore;
  final Duration probeTimeout;
  final Duration generationTimeout;
  final int maxResponseBytes;
  final SerialGenerationQueue _queue = SerialGenerationQueue();

  final Completer<void> _disposedCompleter = Completer<void>();
  HttpClient? _activeClient;
  void Function()? _abortActive;
  bool _disposed = false;

  @override
  Future<ConnectionCheckResult> testConnection() async {
    final VlmEndpointConfig config;
    try {
      config = await _resolveConfig(null);
    } on VlmException catch (error) {
      return ConnectionCheckResult(ok: false, messageSafe: error.messageSafe);
    }
    final secrets = _secretsOf(config);
    String safe(String message) =>
        SecretSanitizer.redact(message, knownSecrets: secrets);

    final base = _parseBaseUri(config.baseUrl);
    if (base == null) {
      return ConnectionCheckResult(
        ok: false,
        messageSafe: safe('AI · Enter a valid HTTP or HTTPS base URL'),
      );
    }

    final names = <String>{};
    Exception? firstFailure;
    var connected = false;
    var openAiSucceeded = false;

    final openAiUris = <Uri>[
      _appendSegments(base, const <String>['models']),
      if (base.pathSegments.where((s) => s.isNotEmpty).isEmpty)
        _appendSegments(base, const <String>['v1', 'models']),
    ];

    for (final uri in openAiUris) {
      try {
        final response = await _getJson(
          uri,
          apiKey: config.apiKey,
          timeout: probeTimeout,
        );
        names.addAll(
          _extractModelNames(response, listKey: 'data', nameKey: 'id'),
        );
        connected = true;
        openAiSucceeded = true;
        break;
      } on Exception catch (error) {
        firstFailure ??= error;
      }
    }

    try {
      final response = await _getJson(
        base.resolve('/api/tags'),
        apiKey: config.apiKey,
        timeout: probeTimeout,
      );
      names.addAll(
        _extractModelNames(response, listKey: 'models', nameKey: 'name'),
      );
      connected = true;
    } on Exception catch (error) {
      if (!openAiSucceeded) firstFailure ??= error;
    }

    if (!connected) {
      final reason = _probeErrorReason(firstFailure);
      return ConnectionCheckResult(
        ok: false,
        messageSafe: safe('AI · $reason'),
      );
    }

    final sorted = names.toList()..sort();
    return ConnectionCheckResult(
      ok: true,
      messageSafe: safe('Connected · ${sorted.length} models available'),
      discoveredModels: sorted.map(safe).toList(growable: false),
    );
  }

  @override
  Future<List<String>> listModels() async {
    final check = await testConnection();
    if (!check.ok) {
      throw VlmException(VlmErrorCode.unreachable, check.messageSafe);
    }
    return check.discoveredModels;
  }

  @override
  Future<VlmGenerationResult> generateDrafts(
    VlmGenerationRequest request,
    CancelToken cancelToken, {
    List<MediaItem>? mediaItems,
  }) => _queue.run(
    cancelToken,
    () async {
      if (_disposed || cancelToken.isCancelled) {
        throw const VlmException(
          VlmErrorCode.cancelled,
          'Generation cancelled',
        );
      }

      final config = await _resolveConfig(cancelToken);
      final secrets = _secretsOf(config);
      String safe(String message) =>
          SecretSanitizer.redact(message, knownSecrets: secrets);

      final base = _parseBaseUri(config.baseUrl);
      if (base == null) {
        throw VlmException(
          VlmErrorCode.invalidConfig,
          safe('Enter a valid HTTP or HTTPS AI base URL'),
        );
      }
      final model = config.model.trim();
      if (model.isEmpty) {
        throw VlmException(
          VlmErrorCode.invalidConfig,
          safe('Select a VLM model in Settings'),
        );
      }

      final hasPath = base.pathSegments.where((s) => s.isNotEmpty).isNotEmpty;
      final endpoint = _appendSegments(
        base,
        hasPath
            ? const <String>['chat', 'completions']
            : const <String>['v1', 'chat', 'completions'],
      );

      final videos = activeMediaItems(
        mediaItems ?? request.mediaItems,
      ).where((item) => item.isVideo).toList();
      final prepared = await attachVideoFrames(
        request,
        videos,
        mediaCore,
        () => _disposed || cancelToken.isCancelled,
      );
      const modes = <ResponseFormatMode>[
        ResponseFormatMode.jsonSchema,
        ResponseFormatMode.jsonObject,
        ResponseFormatMode.none,
      ];

      for (var i = 0; i < modes.length; i++) {
        if (_disposed || cancelToken.isCancelled) {
          throw const VlmException(
            VlmErrorCode.cancelled,
            'Generation cancelled',
          );
        }
        final mode = modes[i];
        final body = VlmPromptBuilder.buildRequestBody(
          model: model,
          request: prepared,
          responseFormatMode: mode,
        );
        try {
          final rawResponse = await _postJson(
            endpoint,
            body: body,
            apiKey: config.apiKey,
            cancelToken: cancelToken,
            timeout: generationTimeout,
          );
          return VlmResponseParser.parseChatCompletion(
            rawResponse,
            prepared,
            fallbackModel: model,
          );
        } on _HttpStatusError catch (error) {
          final canFallbackSchema =
              i < modes.length - 1 &&
              (error.statusCode == HttpStatus.badRequest ||
                  error.statusCode == HttpStatus.unprocessableEntity);
          if (canFallbackSchema) continue;
          throw _mapHttpStatus(error.statusCode, safe(model));
        } on VlmException {
          rethrow;
        } on TimeoutException {
          throw VlmException(
            VlmErrorCode.timeout,
            safe('AI generation timed out'),
          );
        } on SocketException {
          if (cancelToken.isCancelled || _disposed) {
            throw const VlmException(
              VlmErrorCode.cancelled,
              'Generation cancelled',
            );
          }
          throw VlmException(
            VlmErrorCode.unreachable,
            safe('Could not reach local AI server'),
          );
        } on HandshakeException {
          throw VlmException(
            VlmErrorCode.unreachable,
            safe('TLS handshake failed with AI server'),
          );
        } on HttpException {
          if (cancelToken.isCancelled || _disposed) {
            throw const VlmException(
              VlmErrorCode.cancelled,
              'Generation cancelled',
            );
          }
          throw VlmException(
            VlmErrorCode.unreachable,
            safe('Connection closed by AI server'),
          );
        } on _ResponseTooLargeError {
          throw VlmException(
            VlmErrorCode.invalidResponse,
            safe('AI response exceeded size limit'),
          );
        } on FormatException {
          throw VlmException(
            VlmErrorCode.invalidResponse,
            safe('AI server returned invalid JSON'),
          );
        } catch (_) {
          if (cancelToken.isCancelled || _disposed) {
            throw const VlmException(
              VlmErrorCode.cancelled,
              'Generation cancelled',
            );
          }
          throw VlmException(
            VlmErrorCode.unreachable,
            safe('AI generation request failed'),
          );
        }
      }

      throw VlmException(
        VlmErrorCode.httpError,
        safe('AI server rejected the generation request'),
      );
    },
    onDispose: _disposedCompleter.future,
    isDisposed: () => _disposed,
  );

  void dispose() {
    _disposed = true;
    if (!_disposedCompleter.isCompleted) _disposedCompleter.complete();
    _abortActive?.call();
    _abortActive = null;
    _activeClient?.close(force: true);
    _activeClient = null;
  }

  Future<VlmEndpointConfig> _resolveConfig(CancelToken? cancelToken) async {
    if (_disposed || (cancelToken?.isCancelled ?? false)) {
      throw const VlmException(VlmErrorCode.cancelled, 'Generation cancelled');
    }
    final completer = Completer<VlmEndpointConfig>();
    void fail(Object error, StackTrace stack) {
      if (!completer.isCompleted) completer.completeError(error, stack);
    }

    void cancelNow() {
      fail(
        const VlmException(VlmErrorCode.cancelled, 'Generation cancelled'),
        StackTrace.current,
      );
    }

    unawaited(_disposedCompleter.future.then((_) => cancelNow()));
    if (cancelToken != null) {
      unawaited(cancelToken.onCancel.then((_) => cancelNow()));
    }

    unawaited(
      Future<VlmEndpointConfig>.sync(_configProvider)
          .timeout(probeTimeout)
          .then(
            (value) {
              if (_disposed || (cancelToken?.isCancelled ?? false)) {
                cancelNow();
              } else if (!completer.isCompleted) {
                completer.complete(value);
              }
            },
            onError: (Object error, StackTrace stack) {
              if (_disposed || (cancelToken?.isCancelled ?? false)) {
                cancelNow();
              } else if (error is VlmException) {
                fail(error, stack);
              } else if (error is TimeoutException) {
                fail(
                  const VlmException(
                    VlmErrorCode.timeout,
                    'Timed out loading AI endpoint configuration',
                  ),
                  stack,
                );
              } else {
                fail(
                  const VlmException(
                    VlmErrorCode.invalidConfig,
                    'Could not load AI endpoint configuration',
                  ),
                  stack,
                );
              }
            },
          ),
    );
    return completer.future;
  }

  static HttpClient _createHttpClient(Uri uri, Duration connectionTimeout) {
    final client = HttpClient()..connectionTimeout = connectionTimeout;
    // Never forward loopback requests (photos or local keys) to HTTP_PROXY.
    if (_isLoopbackHost(uri.host)) {
      client.findProxy = (_) => 'DIRECT';
    }
    return client;
  }

  Future<_Json> _getJson(
    Uri uri, {
    String? apiKey,
    required Duration timeout,
  }) async {
    final client = _createHttpClient(uri, timeout);
    Future<_Json> send() async {
      final request = await client.getUrl(uri);
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      _applyAuth(request, apiKey);
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw _HttpStatusError(response.statusCode);
      }
      return _readJsonObject(response);
    }

    try {
      return await send().timeout(timeout);
    } finally {
      client.close(force: true);
    }
  }

  Future<_Json> _postJson(
    Uri uri, {
    required Map<String, Object?> body,
    String? apiKey,
    required CancelToken cancelToken,
    required Duration timeout,
  }) async {
    final client = _createHttpClient(uri, probeTimeout);
    _activeClient = client;
    var closed = false;

    void abortClient() {
      if (!closed) {
        closed = true;
        client.close(force: true);
      }
    }

    final completer = Completer<_Json>();
    void fail(Object error, StackTrace stack) {
      if (!completer.isCompleted) completer.completeError(error, stack);
    }

    void cancelNow() {
      abortClient();
      fail(
        const VlmException(VlmErrorCode.cancelled, 'Generation cancelled'),
        StackTrace.current,
      );
    }

    _abortActive = cancelNow;
    unawaited(cancelToken.onCancel.then((_) => cancelNow()));

    Future<_Json> send() async {
      final request = await client.postUrl(uri);
      request.followRedirects = false;
      request.headers.contentType = ContentType.json;
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      _applyAuth(request, apiKey);
      request.add(utf8.encode(jsonEncode(body)));
      final response = await request.close();
      if (cancelToken.isCancelled || _disposed) {
        throw const VlmException(
          VlmErrorCode.cancelled,
          'Generation cancelled',
        );
      }
      if (response.statusCode != HttpStatus.ok) {
        throw _HttpStatusError(response.statusCode);
      }
      return _readJsonObject(response, cancelToken: cancelToken);
    }

    unawaited(
      send()
          .timeout(timeout)
          .then(
            (value) {
              if (cancelToken.isCancelled || _disposed) {
                cancelNow();
              } else if (!completer.isCompleted) {
                completer.complete(value);
              }
            },
            onError: (Object error, StackTrace stack) {
              if (cancelToken.isCancelled || _disposed) {
                fail(
                  const VlmException(
                    VlmErrorCode.cancelled,
                    'Generation cancelled',
                  ),
                  stack,
                );
              } else {
                fail(error, stack);
              }
            },
          ),
    );

    try {
      return await completer.future;
    } finally {
      abortClient();
      if (identical(_activeClient, client)) {
        _activeClient = null;
      }
      if (identical(_abortActive, cancelNow)) {
        _abortActive = null;
      }
    }
  }

  Future<_Json> _readJsonObject(
    HttpClientResponse response, {
    CancelToken? cancelToken,
  }) async {
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (cancelToken?.isCancelled ?? false) {
        throw const VlmException(
          VlmErrorCode.cancelled,
          'Generation cancelled',
        );
      }
      if (bytes.length + chunk.length > maxResponseBytes) {
        throw const _ResponseTooLargeError();
      }
      bytes.add(chunk);
    }
    final decoded = jsonDecode(utf8.decode(bytes.takeBytes()));
    if (decoded is! _Json) throw const FormatException();
    return decoded;
  }

  static void _applyAuth(HttpClientRequest request, String? apiKey) {
    final token = apiKey?.trim() ?? '';
    if (token.isNotEmpty) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
  }

  static List<String> _extractModelNames(
    _Json response, {
    required String listKey,
    required String nameKey,
  }) {
    final entries = response[listKey];
    if (entries is! List<Object?>) throw const FormatException();
    final models = <String>[
      for (final entry in entries)
        if (entry is _Json)
          if (entry[nameKey] case final String name when name.trim().isNotEmpty)
            name.trim(),
    ];
    if (entries.isNotEmpty && models.isEmpty) throw const FormatException();
    return models;
  }

  static List<String> _secretsOf(VlmEndpointConfig config) => <String>[
    if (config.apiKey != null && config.apiKey!.trim().isNotEmpty)
      config.apiKey!.trim(),
  ];

  static VlmException _mapHttpStatus(int statusCode, String safeModel) =>
      switch (statusCode) {
        HttpStatus.unauthorized || HttpStatus.forbidden => VlmException(
          VlmErrorCode.unauthorized,
          'AI authentication failed (HTTP $statusCode)',
          statusCode: statusCode,
        ),
        HttpStatus.notFound => VlmException(
          VlmErrorCode.modelNotFound,
          'Model "$safeModel" or chat endpoint not found (HTTP 404)',
          statusCode: statusCode,
        ),
        _ => VlmException(
          VlmErrorCode.httpError,
          'AI server returned HTTP $statusCode',
          statusCode: statusCode,
        ),
      };

  static String _probeErrorReason(Exception? error) => switch (error) {
    _HttpStatusError(:final statusCode) => switch (statusCode) {
      HttpStatus.unauthorized => 'HTTP 401 · Authentication failed',
      HttpStatus.forbidden => 'HTTP 403 · Access denied',
      HttpStatus.notFound => 'HTTP 404 · Resource not found',
      _ => 'HTTP $statusCode',
    },
    _ResponseTooLargeError() => 'Response too large',
    TimeoutException() => 'Connection timed out',
    FormatException() => 'Invalid response',
    SocketException() => 'Could not reach server',
    HandshakeException() => 'TLS handshake failed',
    _ => 'Connection check failed',
  };
}

bool _isLoopbackHost(String host) {
  final lower = host.trim().toLowerCase();
  if (lower == 'localhost' || lower == '::1' || lower == '[::1]') return true;
  final addr = InternetAddress.tryParse(lower);
  return addr != null && addr.isLoopback;
}

Uri? _parseBaseUri(String input) {
  final uri = Uri.tryParse(input.trim());
  if (uri == null ||
      !const <String>['http', 'https'].contains(uri.scheme) ||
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

Uri _appendSegments(Uri base, List<String> segments) => base.replace(
  pathSegments: <String>[
    ...base.pathSegments.where((s) => s.isNotEmpty),
    ...segments,
  ],
);

final class _HttpStatusError implements Exception {
  const _HttpStatusError(this.statusCode);
  final int statusCode;
}

final class _ResponseTooLargeError implements Exception {
  const _ResponseTooLargeError();
}
