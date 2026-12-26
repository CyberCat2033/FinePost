import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:finepost_domain/finepost_domain.dart';
import 'package:path/path.dart' as p;

typedef JsonMap = Map<String, Object?>;

enum PlatformHttpErrorCode {
  cancelled,
  timeout,
  unreachable,
  tlsError,
  responseTooLarge,
  invalidResponse,
}

final class PlatformHttpException implements Exception {
  const PlatformHttpException(this.code, this.messageSafe);

  final PlatformHttpErrorCode code;
  final String messageSafe;

  bool get isCancelled => code == PlatformHttpErrorCode.cancelled;

  @override
  String toString() => 'PlatformHttpException(${code.name}: $messageSafe)';
}

final class PlatformHttpResponse {
  PlatformHttpResponse({
    required this.statusCode,
    required Map<String, String> headers,
    required this.bodyBytes,
  }) : headers = Map.unmodifiable(headers);

  final int statusCode;
  final Map<String, String> headers;
  final Uint8List bodyBytes;

  bool get isSuccess => statusCode >= 200 && statusCode < 300;
  bool get isServerError => statusCode >= 500 && statusCode < 600;

  String get bodyText => utf8.decode(bodyBytes, allowMalformed: true);

  JsonMap decodeJsonObject() {
    final decoded = jsonDecode(utf8.decode(bodyBytes));
    if (decoded is! JsonMap) {
      throw const PlatformHttpException(
        PlatformHttpErrorCode.invalidResponse,
        'Server returned an unexpected JSON shape',
      );
    }
    return decoded;
  }
}

final class MultipartFilePart {
  const MultipartFilePart({
    required this.fieldName,
    required this.filePath,
    this.fileName,
    this.contentType = 'application/octet-stream',
  });

  final String fieldName;
  final String filePath;
  final String? fileName;
  final String contentType;
}

/// Shared `dart:io` HTTP helper for platform adapters with strict timeouts,
/// redirect blocking, loopback proxy bypass, streaming multipart uploads, and
/// immediate socket-level cancellation.
final class PlatformHttpClient {
  const PlatformHttpClient();

  static const Duration defaultTimeout = Duration(seconds: 30);
  static const Duration defaultUploadTimeout = Duration(seconds: 90);
  static const int defaultMaxResponseBytes = 4 * 1024 * 1024;

  static HttpClient _createClient(Uri uri, Duration connectionTimeout) {
    final client = HttpClient()..connectionTimeout = connectionTimeout;
    // Never forward loopback traffic (mock tests / local tunnels) to HTTP_PROXY.
    if (isLoopbackHost(uri.host)) {
      client.findProxy = (_) => 'DIRECT';
    }
    return client;
  }

  Future<PlatformHttpResponse> send({
    required String method,
    required Uri uri,
    Map<String, String> headers = const <String, String>{},
    Uint8List? bodyBytes,
    File? bodyFile,
    CancelToken? cancelToken,
    Duration timeout = defaultTimeout,
    int maxResponseBytes = defaultMaxResponseBytes,
  }) => _execute(
    uri: uri,
    cancelToken: cancelToken,
    timeout: timeout,
    maxResponseBytes: maxResponseBytes,
    writeRequest: (client) async {
      final request = await client.openUrl(method, uri);
      request.followRedirects = false;
      headers.forEach(request.headers.set);
      if (bodyFile != null) {
        request.contentLength = await bodyFile.length();
        await request.addStream(bodyFile.openRead());
      } else if (bodyBytes != null) {
        request.contentLength = bodyBytes.length;
        request.add(bodyBytes);
      }
      return request.close();
    },
  );

  Future<PlatformHttpResponse> postJson({
    required Uri uri,
    required Map<String, Object?> body,
    Map<String, String> headers = const <String, String>{},
    CancelToken? cancelToken,
    Duration timeout = defaultTimeout,
    int maxResponseBytes = defaultMaxResponseBytes,
  }) => send(
    method: 'POST',
    uri: uri,
    headers: <String, String>{
      HttpHeaders.acceptHeader: 'application/json',
      HttpHeaders.contentTypeHeader: 'application/json; charset=utf-8',
      ...headers,
    },
    bodyBytes: Uint8List.fromList(utf8.encode(jsonEncode(body))),
    cancelToken: cancelToken,
    timeout: timeout,
    maxResponseBytes: maxResponseBytes,
  );

  Future<PlatformHttpResponse> postForm({
    required Uri uri,
    required Map<String, String> fields,
    Map<String, String> headers = const <String, String>{},
    CancelToken? cancelToken,
    Duration timeout = defaultTimeout,
    int maxResponseBytes = defaultMaxResponseBytes,
  }) {
    final encoded = fields.entries
        .map(
          (e) =>
              '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}',
        )
        .join('&');
    return send(
      method: 'POST',
      uri: uri,
      headers: <String, String>{
        HttpHeaders.acceptHeader: 'application/json',
        HttpHeaders.contentTypeHeader:
            'application/x-www-form-urlencoded; charset=utf-8',
        ...headers,
      },
      bodyBytes: Uint8List.fromList(utf8.encode(encoded)),
      cancelToken: cancelToken,
      timeout: timeout,
      maxResponseBytes: maxResponseBytes,
    );
  }

  /// Streams multipart/form-data files with an exact `Content-Length` so large
  /// original photos (up to 50 MB) are not buffered completely in RAM.
  Future<PlatformHttpResponse> postMultipart({
    required Uri uri,
    Map<String, String> headers = const <String, String>{},
    Map<String, String> fields = const <String, String>{},
    List<MultipartFilePart> files = const <MultipartFilePart>[],
    CancelToken? cancelToken,
    Duration timeout = defaultUploadTimeout,
    int maxResponseBytes = defaultMaxResponseBytes,
  }) async {
    final boundary = '----FinePostBoundary${randomHexToken(12)}';
    final fieldChunks = <Uint8List>[];
    var totalLength = 0;

    for (final entry in fields.entries) {
      final header =
          '--$boundary\r\n'
          'Content-Disposition: form-data; name="${_escapeMimeToken(entry.key)}"\r\n\r\n'
          '${entry.value}\r\n';
      final bytes = Uint8List.fromList(utf8.encode(header));
      fieldChunks.add(bytes);
      totalLength += bytes.length;
    }

    final fileSpecs = <(Uint8List headerBytes, File file, int length)>[];
    final crlf = Uint8List.fromList(const <int>[13, 10]);
    for (final part in files) {
      final file = File(part.filePath);
      final length = await file.length();
      final displayName = _escapeMimeToken(
        part.fileName ?? p.basename(part.filePath),
      );
      final header =
          '--$boundary\r\n'
          'Content-Disposition: form-data; name="${_escapeMimeToken(part.fieldName)}"; '
          'filename="$displayName"\r\n'
          'Content-Type: ${_escapeMimeToken(part.contentType)}\r\n\r\n';
      final headerBytes = Uint8List.fromList(utf8.encode(header));
      fileSpecs.add((headerBytes, file, length));
      totalLength += headerBytes.length + length + crlf.length;
    }

    final closingBytes = Uint8List.fromList(utf8.encode('--$boundary--\r\n'));
    totalLength += closingBytes.length;

    return _execute(
      uri: uri,
      cancelToken: cancelToken,
      timeout: timeout,
      maxResponseBytes: maxResponseBytes,
      writeRequest: (client) async {
        final request = await client.postUrl(uri);
        request.followRedirects = false;
        headers.forEach(request.headers.set);
        request.headers.set(
          HttpHeaders.contentTypeHeader,
          'multipart/form-data; boundary=$boundary',
        );
        request.contentLength = totalLength;
        for (final chunk in fieldChunks) {
          request.add(chunk);
        }
        for (final (headerBytes, file, _) in fileSpecs) {
          if (cancelToken?.isCancelled ?? false) {
            throw const PlatformHttpException(
              PlatformHttpErrorCode.cancelled,
              'Request cancelled',
            );
          }
          request.add(headerBytes);
          await request.addStream(file.openRead());
          request.add(crlf);
        }
        request.add(closingBytes);
        return request.close();
      },
    );
  }

  Future<PlatformHttpResponse> _execute({
    required Uri uri,
    required CancelToken? cancelToken,
    required Duration timeout,
    required int maxResponseBytes,
    required Future<HttpClientResponse> Function(HttpClient client)
    writeRequest,
  }) async {
    if (cancelToken?.isCancelled ?? false) {
      throw const PlatformHttpException(
        PlatformHttpErrorCode.cancelled,
        'Request cancelled',
      );
    }

    final connectTimeout = timeout < const Duration(seconds: 15)
        ? timeout
        : const Duration(seconds: 15);
    final client = _createClient(uri, connectTimeout);
    var closed = false;

    void abortClient() {
      if (!closed) {
        closed = true;
        client.close(force: true);
      }
    }

    final completer = Completer<PlatformHttpResponse>();
    void fail(Object error, StackTrace stack) {
      if (!completer.isCompleted) completer.completeError(error, stack);
    }

    if (cancelToken != null) {
      unawaited(
        cancelToken.onCancel.then((_) {
          abortClient();
          fail(
            const PlatformHttpException(
              PlatformHttpErrorCode.cancelled,
              'Request cancelled',
            ),
            StackTrace.current,
          );
        }),
      );
    }

    Future<PlatformHttpResponse> run() async {
      final response = await writeRequest(client);
      final responseHeaders = <String, String>{};
      response.headers.forEach((name, values) {
        if (values.isNotEmpty) {
          responseHeaders[name.toLowerCase()] = values.join(', ');
        }
      });

      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response) {
        if (cancelToken?.isCancelled ?? false) {
          throw const PlatformHttpException(
            PlatformHttpErrorCode.cancelled,
            'Request cancelled',
          );
        }
        if (bytes.length + chunk.length > maxResponseBytes) {
          throw const PlatformHttpException(
            PlatformHttpErrorCode.responseTooLarge,
            'Server response exceeded size limit',
          );
        }
        bytes.add(chunk);
      }

      return PlatformHttpResponse(
        statusCode: response.statusCode,
        headers: responseHeaders,
        bodyBytes: bytes.takeBytes(),
      );
    }

    unawaited(
      run()
          .timeout(timeout)
          .then(
            (value) {
              if (cancelToken?.isCancelled ?? false) {
                fail(
                  const PlatformHttpException(
                    PlatformHttpErrorCode.cancelled,
                    'Request cancelled',
                  ),
                  StackTrace.current,
                );
              } else if (!completer.isCompleted) {
                completer.complete(value);
              }
            },
            onError: (Object error, StackTrace stack) {
              if (cancelToken?.isCancelled ?? false) {
                fail(
                  const PlatformHttpException(
                    PlatformHttpErrorCode.cancelled,
                    'Request cancelled',
                  ),
                  stack,
                );
                return;
              }
              fail(_mapError(error), stack);
            },
          ),
    );

    try {
      return await completer.future;
    } finally {
      abortClient();
    }
  }

  static PlatformHttpException _mapError(Object error) => switch (error) {
    PlatformHttpException() => error,
    TimeoutException() => const PlatformHttpException(
      PlatformHttpErrorCode.timeout,
      'Request timed out',
    ),
    HandshakeException() => const PlatformHttpException(
      PlatformHttpErrorCode.tlsError,
      'TLS handshake failed',
    ),
    SocketException() => const PlatformHttpException(
      PlatformHttpErrorCode.unreachable,
      'Could not reach server',
    ),
    HttpException() => const PlatformHttpException(
      PlatformHttpErrorCode.unreachable,
      'Connection closed by server',
    ),
    FormatException() => const PlatformHttpException(
      PlatformHttpErrorCode.invalidResponse,
      'Invalid response from server',
    ),
    _ => const PlatformHttpException(
      PlatformHttpErrorCode.unreachable,
      'Network request failed',
    ),
  };
}

String _escapeMimeToken(String input) =>
    input.replaceAll(RegExp(r'[\r\n"\\]'), '_');

bool isLoopbackHost(String host) {
  final lower = host.trim().toLowerCase();
  if (lower == 'localhost' || lower == '::1' || lower == '[::1]') return true;
  final addr = InternetAddress.tryParse(lower);
  return addr != null && addr.isLoopback;
}

Uri? parseHttpBaseUri(String input, {bool httpsOnly = false}) {
  final uri = Uri.tryParse(input.trim());
  if (uri == null ||
      uri.host.isEmpty ||
      uri.host.contains('%') ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      uri.port > 65535) {
    return null;
  }
  if (httpsOnly) {
    if (uri.scheme != 'https') return null;
  } else if (uri.scheme != 'http' && uri.scheme != 'https') {
    return null;
  }
  return uri;
}

Uri appendUriSegments(
  Uri base,
  List<String> segments, [
  Map<String, String>? queryParameters,
]) => base.replace(
  pathSegments: <String>[
    ...base.pathSegments.where((s) => s.isNotEmpty),
    ...segments.where((s) => s.isNotEmpty),
  ],
  queryParameters: queryParameters,
);

String randomHexToken(int byteCount) {
  final random = Random.secure();
  final buffer = StringBuffer();
  for (var i = 0; i < byteCount; i++) {
    buffer.write(random.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}

String safeHttpStatusMessage(int statusCode) => switch (statusCode) {
  HttpStatus.unauthorized => 'HTTP 401 · Authentication failed',
  HttpStatus.forbidden => 'HTTP 403 · Access denied',
  HttpStatus.notFound => 'HTTP 404 · Resource not found',
  HttpStatus.tooManyRequests => 'HTTP 429 · Rate limit exceeded',
  _ => 'HTTP $statusCode',
};

Future<void> cancellableDelay(Duration duration, CancelToken cancelToken) {
  if (cancelToken.isCancelled || duration <= Duration.zero) {
    return Future<void>.value();
  }
  final completer = Completer<void>();
  final timer = Timer(duration, () {
    if (!completer.isCompleted) completer.complete();
  });
  unawaited(
    cancelToken.onCancel.then((_) {
      timer.cancel();
      if (!completer.isCompleted) completer.complete();
    }),
  );
  return completer.future;
}
