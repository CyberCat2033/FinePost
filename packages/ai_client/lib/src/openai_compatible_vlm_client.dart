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
    this.preset = AiProviderPreset.local,
    bool? supportsVision,
    this.allowExternalImages = false,
    this.hybridEnabled = false,
    this.localBaseUrl,
    this.localVisionModel,
    this.localApiKey,
    this.appReferer = 'https://finepost.app',
    this.appTitle = 'FinePost',
    this.onHybridStep,
  }) : _supportsVision = supportsVision;

  final String baseUrl;
  final String model;
  final String? apiKey;
  final AiProviderPreset preset;
  final bool allowExternalImages;
  final bool? _supportsVision;
  bool get supportsVision => _vision(null);
  bool _vision(bool? discovered) {
    if (_supportsVision == false) return false;
    if (preset != AiProviderPreset.openRouter) {
      return _supportsVision ?? knownOpenRouterVision(model) ?? true;
    }
    return resolveModelSupportsVision(
      preset,
      model,
      openRouterCustomSupportsVision: _supportsVision,
      discoveredVision: discovered,
    );
  }

  bool _validModel(String id) =>
      validateAiModel(id) &&
      !_secrets.any(
        (key) =>
            key.isNotEmpty &&
            (id == key || (key.length >= 8 && id.contains(key))),
      );
  final bool hybridEnabled;
  final String? localBaseUrl;
  final String? localVisionModel;
  final String? localApiKey;
  final String appReferer;
  final String appTitle;
  final void Function(int step, int totalSteps)? onHybridStep;

  List<String> get _secrets => [?apiKey?.trim(), ?localApiKey?.trim()];

  String _safe(String message) =>
      SecretSanitizer.redact(message, knownSecrets: _secrets);

  Uri _validatedBase() {
    if (preset == AiProviderPreset.finePostCloud) {
      throw const VlmException(
        VlmErrorCode.invalidConfig,
        'FinePost Cloud AI arrives in Stage 9. Local and BYOK remain available.',
      );
    }
    final router = preset == AiProviderPreset.openRouter;
    if (router && (apiKey?.trim().isEmpty ?? true)) {
      throw const VlmException(
        VlmErrorCode.invalidConfig,
        'Enter an OpenRouter API key in Settings',
      );
    }
    final url = router && baseUrl.trim().isEmpty ? openRouterBaseUrl : baseUrl;
    if (!validateAiBaseUrl(url) ||
        (preset == AiProviderPreset.local && !isLoopbackAiUrl(url))) {
      throw const VlmException(
        VlmErrorCode.invalidConfig,
        'Use HTTPS for external AI and a loopback URL for Local',
      );
    }
    final base = Uri.parse(url);
    if (router &&
        base.origin != Uri.parse(openRouterBaseUrl).origin &&
        !isLoopbackAiUrl(base.host)) {
      throw const VlmException(
        VlmErrorCode.invalidConfig,
        'Use the OpenRouter HTTPS endpoint or a loopback URL',
      );
    }
    return base;
  }

  void _applyHeaders(HttpClientRequest request) {
    // Check the connected peer too, before writing credentials or photos.
    if (isLoopbackAiUrl(request.uri.host) &&
        request.connectionInfo?.remoteAddress.isLoopback != true) {
      throw const VlmException(
        VlmErrorCode.invalidConfig,
        'The loopback AI endpoint did not connect locally',
      );
    }
    request.followRedirects = false;
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final token = apiKey?.trim() ?? '';
    if (token.isNotEmpty) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    if (preset == AiProviderPreset.openRouter) {
      request.headers.set('HTTP-Referer', appReferer);
      request.headers.set('X-Title', appTitle);
    }
  }
}

/// OpenAI-compatible local and BYOK client.
///
/// Heavy generations execute strictly sequentially (`concurrency = 1`) and
/// support immediate socket-level cancellation.
final class OpenAiCompatibleVlmClient implements VlmClient {
  OpenAiCompatibleVlmClient({
    required String baseUrl,
    required String model,
    String? apiKey,
    AiProviderPreset preset = AiProviderPreset.local,
    bool? supportsVision,
    bool allowExternalImages = false,
    bool hybridEnabled = false,
    String? localBaseUrl,
    String? localVisionModel,
    String? localApiKey,
    String appReferer = 'https://finepost.app',
    String appTitle = 'FinePost',
    void Function(int step, int totalSteps)? onHybridStep,
    this.mediaCore,
    this.probeTimeout = defaultProbeTimeout,
    this.generationTimeout = defaultGenerationTimeout,
    this.maxResponseBytes = defaultMaxResponseBytes,
  }) : _configProvider = (() => VlmEndpointConfig(
         baseUrl: baseUrl,
         model: model,
         apiKey: apiKey,
         preset: preset,
         supportsVision: supportsVision,
         allowExternalImages: allowExternalImages,
         hybridEnabled: hybridEnabled,
         localBaseUrl: localBaseUrl,
         localVisionModel: localVisionModel,
         localApiKey: localApiKey,
         appReferer: appReferer,
         appTitle: appTitle,
         onHybridStep: onHybridStep,
       ));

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
  ConnectionCheckResult? _routerCatalog;
  Uri? _catalogBase;

  @override
  Future<ConnectionCheckResult> testConnection() async {
    final VlmEndpointConfig config;
    try {
      config = await _resolveConfig(null);
    } on VlmException catch (error) {
      return ConnectionCheckResult(
        ok: false,
        messageSafe: error.messageSafe,
        metadata: {'errorCode': error.code.name},
      );
    }
    final safe = config._safe;
    final Uri base;
    try {
      base = config._validatedBase();
    } on VlmException catch (error) {
      return ConnectionCheckResult(
        ok: false,
        messageSafe: safe('AI · ${error.messageSafe}'),
        metadata: {
          'errorCode': switch (config.preset) {
            AiProviderPreset.finePostCloud => 'cloudUnavailable',
            AiProviderPreset.openRouter
                when config.apiKey?.trim().isEmpty ?? true =>
              'missingKey',
            AiProviderPreset.local
                when validateAiBaseUrl(config.baseUrl) &&
                    !isLoopbackAiUrl(config.baseUrl) =>
              'localRequired',
            _ => 'invalidUrl',
          },
        },
      );
    }

    final names = <String>{};
    final metadata = <String, String>{};
    Object? firstFailure;
    var connected = false;

    final openAiUris = <Uri>[
      _appendSegments(base, const <String>['models']),
      if (base.pathSegments.where((s) => s.isNotEmpty).isEmpty)
        _appendSegments(base, const <String>['v1', 'models']),
    ];

    for (final uri in openAiUris) {
      try {
        final response = await _getJson(
          uri,
          config: config,
          timeout: probeTimeout,
        );
        names.addAll(
          _extractModelNames(response, listKey: 'data', nameKey: 'id'),
        );
        if (config.preset == AiProviderPreset.openRouter) {
          for (final entry in (response['data'] as List).whereType<_Json>()) {
            final architecture = entry['architecture'];
            final id = entry['id'];
            if (id is! String ||
                architecture is! _Json ||
                !names.contains(id) ||
                !validateAiModel(id) ||
                safe(id) != id) {
              continue;
            }
            final modalities = architecture['input_modalities'];
            if (modalities is List) {
              metadata['vision:$id'] =
                  (modalities.contains('image') &&
                          metadata['vision:$id'] != 'false')
                      .toString();
            }
          }
        }
        connected = true;
        break;
      } catch (error) {
        if (config.preset != AiProviderPreset.local &&
            error is _HttpStatusError &&
            error.isQuotaError) {
          firstFailure = error;
          break;
        }
        firstFailure ??= error;
      }
    }

    if (config.preset == AiProviderPreset.local && isLoopbackAiUrl(base.host)) {
      try {
        final response = await _getJson(
          base.resolve('/api/tags'),
          config: config,
          timeout: probeTimeout,
        );
        names.addAll(
          _extractModelNames(response, listKey: 'models', nameKey: 'name'),
        );
        connected = true;
      } catch (error) {
        firstFailure ??= error;
      }
    }

    if (!connected) {
      final reason = _probeErrorReason(firstFailure);
      return ConnectionCheckResult(
        ok: false,
        messageSafe: safe('AI · $reason'),
        metadata: _probeMetadata(firstFailure),
      );
    }

    final sorted = names.toList()..sort();
    final result = ConnectionCheckResult(
      ok: true,
      messageSafe: safe('Connected · ${sorted.length} models available'),
      discoveredModels: sorted.map(safe).toList(growable: false),
      metadata: metadata,
    );
    if (config.preset == AiProviderPreset.openRouter) {
      _routerCatalog = result;
      _catalogBase = base;
    }
    return result;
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
      final elapsed = Stopwatch()..start();
      final config = await _resolveConfig(cancelToken);
      try {
        final base = config._validatedBase();
        final vision = config._vision(
          _catalogBase == base ? _routerCatalog?.visionFor(config.model) : null,
        );
        if (!config._validModel(config.model)) {
          throw const VlmException(
            VlmErrorCode.invalidConfig,
            'Select a VLM model in Settings',
          );
        }

        final videos = activeMediaItems(
          mediaItems ?? request.mediaItems,
        ).where((item) => item.isVideo).toList();
        final visual = request.images.isNotEmpty || videos.isNotEmpty;
        if (visual &&
            vision &&
            !isLoopbackAiUrl(base.toString()) &&
            !config.allowExternalImages) {
          throw const VlmException(
            VlmErrorCode.invalidConfig,
            'External image authorization required',
          );
        }
        if (!vision && !config.hybridEnabled && visual) {
          throw const VlmException(
            VlmErrorCode.visionNotSupported,
            'This model only accepts text. Enable hybrid generation or select a vision model.',
          );
        }
        final prepared = await attachVideoFrames(
          request,
          videos,
          mediaCore,
          () => _disposed || cancelToken.isCancelled,
        );
        _checkCancelled(cancelToken);

        var draftRequest = prepared;
        var localTokens = 0;
        if (!vision && config.hybridEnabled && prepared.images.isNotEmpty) {
          final scene = await _describeScene(config, prepared, cancelToken);
          _checkCancelled(cancelToken);
          draftRequest = prepared.withSceneBrief(scene.brief);
          localTokens = scene.tokens;
          config.onHybridStep?.call(2, 2);
        }

        final payload = await _generateCopy(
          config,
          base,
          draftRequest,
          cancelToken,
          vision,
        );
        _checkCancelled(cancelToken);
        return VlmResponseParser.parseChatCompletion(
          payload,
          draftRequest,
          fallbackModel: config.model.trim(),
          providerPreset: config.preset,
          durationMs: elapsed.elapsedMilliseconds,
          localVisionTokens: localTokens,
          knownSecrets: config._secrets,
        );
      } on VlmException catch (error) {
        throw VlmException(
          error.code,
          config._safe(error.messageSafe),
          statusCode: error.statusCode,
          retryAfter: error.retryAfter,
        );
      } catch (error) {
        _checkCancelled(cancelToken);
        throw switch (error) {
          TimeoutException() => const VlmException(
            VlmErrorCode.timeout,
            'AI generation timed out',
          ),
          SocketException() => const VlmException(
            VlmErrorCode.unreachable,
            'Could not reach AI server',
          ),
          HandshakeException() => const VlmException(
            VlmErrorCode.unreachable,
            'TLS handshake failed with AI server',
          ),
          HttpException() => const VlmException(
            VlmErrorCode.unreachable,
            'Connection closed by AI server',
          ),
          _ResponseTooLargeError() => const VlmException(
            VlmErrorCode.invalidResponse,
            'AI response exceeded size limit',
          ),
          FormatException() => const VlmException(
            VlmErrorCode.invalidResponse,
            'AI server returned invalid JSON',
          ),
          _ => const VlmException(
            VlmErrorCode.unreachable,
            'AI generation request failed',
          ),
        };
      }
    },
    onDispose: _disposedCompleter.future,
    isDisposed: () => _disposed,
  );

  void _checkCancelled(CancelToken token) {
    if (_disposed || token.isCancelled) {
      throw const VlmException(VlmErrorCode.cancelled, 'Generation cancelled');
    }
  }

  Future<({String brief, int tokens})> _describeScene(
    VlmEndpointConfig config,
    VlmGenerationRequest prepared,
    CancelToken token,
  ) async {
    // Separate config keeps provider credentials and attribution out of step 1.
    final local = VlmEndpointConfig(
      baseUrl: config.localBaseUrl ?? defaultLocalOllamaBaseUrl,
      model: config.localVisionModel ?? defaultLocalVisionModel,
      apiKey: config.localApiKey,
    );
    final base = local._validatedBase();
    if (!local.supportsVision ||
        !config._validModel(local.model) ||
        isCloudBackedLocalModel(local.model)) {
      throw const VlmException(
        VlmErrorCode.invalidConfig,
        'Hybrid generation requires a loopback URL and a local vision model',
      );
    }
    config.onHybridStep?.call(1, 2);
    _checkCancelled(token);
    final payload = await _postJson(
      _chatEndpoint(base),
      body: VlmPromptBuilder.buildSceneRequest(
        model: local.model,
        images: prepared.images,
      ),
      config: local,
      cancelToken: token,
      timeout: generationTimeout,
    );
    _checkCancelled(token);
    return VlmResponseParser.parseSceneBrief(
      payload,
      knownSecrets: config._secrets,
    );
  }

  Future<_Json> _generateCopy(
    VlmEndpointConfig config,
    Uri base,
    VlmGenerationRequest request,
    CancelToken token,
    bool vision,
  ) async {
    final endpoint = _chatEndpoint(base);
    // All schema retries use this same immutable, capability-checked request.
    if (!vision && request.images.isNotEmpty) {
      throw const VlmException(
        VlmErrorCode.visionNotSupported,
        'This model only accepts text',
      );
    }
    for (final mode in ResponseFormatMode.values) {
      _checkCancelled(token);
      try {
        return await _postJson(
          endpoint,
          body: VlmPromptBuilder.buildRequestBody(
            model: config.model,
            request: request,
            responseFormatMode: mode,
          ),
          config: config,
          cancelToken: token,
          timeout: generationTimeout,
        );
      } on VlmException catch (error) {
        if (mode == ResponseFormatMode.none ||
            (error.statusCode != HttpStatus.badRequest &&
                error.statusCode != HttpStatus.unprocessableEntity)) {
          rethrow;
        }
      }
    }
    throw const VlmException(
      VlmErrorCode.httpError,
      'AI server rejected the generation request',
    );
  }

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
                // The provider failed before giving us the secrets to redact.
                fail(
                  VlmException(
                    error.code,
                    error.isCancelled
                        ? 'Generation cancelled'
                        : 'Could not load AI endpoint configuration',
                    statusCode: error.statusCode,
                    retryAfter: error.retryAfter,
                  ),
                  stack,
                );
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
    if (isLoopbackAiUrl(uri.host)) {
      client.findProxy = (_) => 'DIRECT';
    }
    return client;
  }

  Future<_Json> _getJson(
    Uri uri, {
    required VlmEndpointConfig config,
    required Duration timeout,
  }) async {
    if (_disposed) throw const VlmException(VlmErrorCode.cancelled, 'Disposed');
    final client = _createHttpClient(uri, timeout);
    var closed = false;
    Future<_Json> send() async {
      final request = await client.getUrl(uri);
      if (closed || _disposed) _abortRequest(request);
      config._applyHeaders(request);
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw _HttpStatusError(response);
      }
      return _readJsonObject(response);
    }

    try {
      return await Future.any<_Json>([
        send().timeout(timeout),
        _disposedCompleter.future.then<_Json>(
          (_) => throw const VlmException(VlmErrorCode.cancelled, 'Disposed'),
        ),
      ]);
    } finally {
      closed = true;
      client.close(force: true);
    }
  }

  Future<_Json> _postJson(
    Uri uri, {
    required Map<String, Object?> body,
    required VlmEndpointConfig config,
    required CancelToken cancelToken,
    required Duration timeout,
  }) async {
    _checkCancelled(cancelToken);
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
      if (closed || _disposed || cancelToken.isCancelled) {
        _abortRequest(request);
      }
      config._applyHeaders(request);
      request.headers.contentType = ContentType.json;
      request.add(utf8.encode(jsonEncode(body)));
      final response = await request.close();
      if (cancelToken.isCancelled || _disposed) {
        throw const VlmException(
          VlmErrorCode.cancelled,
          'Generation cancelled',
        );
      }
      if (response.statusCode != HttpStatus.ok) {
        throw _HttpStatusError(response);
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
    } on _HttpStatusError catch (error) {
      throw _mapHttpStatus(error, config._safe(config.model.trim()));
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

  static VlmException _mapHttpStatus(_HttpStatusError error, String model) {
    final statusCode = error.statusCode;
    final delay = error.retryAfter;
    return switch (statusCode) {
      HttpStatus.tooManyRequests => VlmException(
        VlmErrorCode.rateLimited,
        'AI provider rate limited (HTTP 429)${delay == null ? '' : '. Retry after ${delay.inSeconds}s'}',
        statusCode: statusCode,
        retryAfter: delay,
      ),
      HttpStatus.paymentRequired => const VlmException(
        VlmErrorCode.insufficientCredits,
        'AI provider credit balance exhausted (HTTP 402)',
        statusCode: 402,
      ),
      HttpStatus.unauthorized || HttpStatus.forbidden => VlmException(
        VlmErrorCode.unauthorized,
        'AI authentication failed (HTTP $statusCode)',
        statusCode: statusCode,
      ),
      HttpStatus.notFound => VlmException(
        VlmErrorCode.modelNotFound,
        'Model "$model" or chat endpoint not found (HTTP 404)',
        statusCode: statusCode,
      ),
      _ => VlmException(
        VlmErrorCode.httpError,
        'AI server returned HTTP $statusCode',
        statusCode: statusCode,
      ),
    };
  }

  static Map<String, String> _probeMetadata(Object? error) {
    if (error is _HttpStatusError) {
      return {
        'errorCode': _mapHttpStatus(error, '').code.name,
        'statusCode': error.statusCode.toString(),
        if (error.retryAfter case final delay?)
          'retryAfterSeconds': delay.inSeconds.toString(),
      };
    }
    return {
      'errorCode': switch (error) {
        TimeoutException() => 'timeout',
        HandshakeException() || TlsException() => 'tls',
        FormatException() || _ResponseTooLargeError() => 'invalidResponse',
        VlmException(:final code) => code.name,
        _ => 'unreachable',
      },
    };
  }

  static String _probeErrorReason(Object? error) => switch (error) {
    _HttpStatusError() when error.isQuotaError => _mapHttpStatus(
      error,
      '',
    ).messageSafe,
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

Never _abortRequest(HttpClientRequest request) {
  try {
    request.abort();
  } catch (_) {
    // The socket may already have been closed by cancellation or timeout.
  }
  throw const VlmException(VlmErrorCode.cancelled, 'Request cancelled');
}

Uri _chatEndpoint(Uri base) => _appendSegments(base, [
  if (base.pathSegments.every((s) => s.isEmpty)) 'v1',
  'chat',
  'completions',
]);

Uri _appendSegments(Uri base, List<String> segments) => base.replace(
  pathSegments: <String>[
    ...base.pathSegments.where((s) => s.isNotEmpty),
    ...segments,
  ],
);

final class _HttpStatusError implements Exception {
  _HttpStatusError(HttpClientResponse response)
    : statusCode = response.statusCode,
      retryAfter = response.statusCode == HttpStatus.tooManyRequests
          ? _parseRetryAfter(
              response.headers[HttpHeaders.retryAfterHeader]?.firstOrNull,
            )
          : null;

  final int statusCode;
  final Duration? retryAfter;
  bool get isQuotaError =>
      statusCode == HttpStatus.tooManyRequests ||
      statusCode == HttpStatus.paymentRequired;

  static Duration? _parseRetryAfter(String? value) {
    if (value == null || value.isEmpty) return null;
    final int seconds;
    if (RegExp(r'^[0-9]+$').hasMatch(value)) {
      seconds = int.tryParse(value) ?? Duration.secondsPerDay;
    } else {
      try {
        final delay = HttpDate.parse(value).difference(DateTime.now().toUtc());
        if (delay.isNegative) return null;
        seconds = (delay.inMilliseconds / 1000).ceil();
      } catch (_) {
        return null;
      }
    }
    return Duration(seconds: seconds.clamp(1, Duration.secondsPerDay));
  }
}

final class _ResponseTooLargeError implements Exception {
  const _ResponseTooLargeError();
}
