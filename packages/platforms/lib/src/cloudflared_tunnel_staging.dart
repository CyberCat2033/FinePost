import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:finepost_domain/finepost_domain.dart';

import 'cloudflare_r2_staging.dart' show StagingException;
import 'platform_http.dart';

final class CloudflaredConfig {
  const CloudflaredConfig({
    this.binaryPath = '',
    this.startupTimeout = const Duration(seconds: 20),
  });

  final String binaryPath;
  final Duration startupTimeout;
}

typedef CloudflaredProcessStarter =
    Future<Process> Function(String, List<String>);
typedef CloudflaredProcessRunner =
    Future<ProcessResult> Function(String, List<String>);

const _cancelled = StagingException('cancelled', 'Staging cancelled');
const _closed = StagingException('closed', 'Tunnel closed');

final class CloudflaredTunnelStaging implements MediaStagingProvider {
  CloudflaredTunnelStaging({
    CloudflaredConfig config = const CloudflaredConfig(),
    this.processStarter = Process.start,
    this.processRunner,
    Duration? startupTimeout,
    this.checkTimeout = const Duration(seconds: 5),
  }) : _executable = config.binaryPath.trim().isEmpty
           ? 'cloudflared'
           : config.binaryPath.trim(),
       startupTimeout = startupTimeout ?? config.startupTimeout;

  final String _executable;
  final CloudflaredProcessStarter processStarter;
  final CloudflaredProcessRunner? processRunner;
  final Duration startupTimeout;
  final Duration checkTimeout;
  _Tunnel? _tunnel;
  bool _disposed = false;

  @override
  StagingProviderKind get kind => StagingProviderKind.cloudflaredTunnel;

  Future<ConnectionCheckResult> testConnection() async {
    ConnectionCheckResult failure(String reason) =>
        ConnectionCheckResult(ok: false, messageSafe: 'cloudflared · $reason');
    try {
      final result = await _runVersion();
      if (result.exitCode != 0) {
        return failure('Version check failed (exit ${result.exitCode})');
      }
      final version = [result.stdout, result.stderr]
          .whereType<String>()
          .expand(const LineSplitter().convert)
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .firstOrNull;
      if (version == null) return failure('No version reported');
      final safe = SecretSanitizer.redact(version);
      return ConnectionCheckResult(
        ok: true,
        messageSafe: safe,
        metadata: {'version': safe},
      );
    } on TimeoutException {
      return failure('Connection timed out');
    } on ProcessException {
      return failure('Executable not found or could not be started');
    } catch (_) {
      return failure('Connection check failed');
    }
  }

  Future<ProcessResult> _runVersion() {
    const args = ['--version'];
    final runner = processRunner;
    if (runner != null) return runner(_executable, args).timeout(checkTimeout);

    // Keep the process handle so even a late start can be terminated.
    final start = processStarter(_executable, args);
    return start
        .then((child) async {
          final (code, out, err) = await (
            child.exitCode,
            child.stdout.transform(utf8.decoder).join(),
            child.stderr.transform(utf8.decoder).join(),
          ).wait;
          return ProcessResult(child.pid, code, out, err);
        })
        .timeout(
          checkTimeout,
          onTimeout: () {
            unawaited(start.then(_terminate, onError: (Object _) {}));
            throw TimeoutException('Version check timed out');
          },
        );
  }

  @override
  Future<StagedMediaHandle> stageFile(
    String path,
    CancelToken cancelToken,
  ) async {
    if (cancelToken.isCancelled) throw _cancelled;
    final file = File(path);
    if (!await file.exists()) {
      throw const StagingException('source_missing', 'Staged photo not found');
    }
    if (_disposed) throw _closed;
    if (cancelToken.isCancelled) throw _cancelled;
    if (_tunnel == null || _tunnel!.closed) {
      _tunnel = _Tunnel(_executable, processStarter, startupTimeout);
    }
    return _tunnel!.register(file, cancelToken);
  }

  @override
  Future<void> deleteStaged(StagedMediaHandle handle) async {
    _tunnel?.routes.remove(handle.cleanupKey);
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    await _tunnel?.close();
  }
}

final class _Tunnel {
  _Tunnel(
    String executable,
    CloudflaredProcessStarter starter,
    Duration timeout,
  ) {
    ready = _url.future.timeout(
      timeout,
      onTimeout: () {
        throw const StagingException('timeout', 'Tunnel startup timed out');
      },
    );
    ready.ignore();
    unawaited(_launch(executable, starter));
  }

  final routes = <String, _StagedRoute>{};
  final _url = Completer<Uri>();
  late final Future<Uri> ready;
  HttpServer? _server;
  Process? _process;
  Future<void>? _closing;
  int _waiting = 0;

  bool get closed => _closing != null;

  Future<StagedMediaHandle> register(File file, CancelToken token) async {
    _waiting++;
    try {
      final base = await Future.any<Uri?>([
        ready,
        token.onCancel.then((_) => null),
      ]);
      if (base == null || token.isCancelled) throw _cancelled;
      if (closed) throw _closed;
      final ext = file.path.toLowerCase().endsWith('.mp4') ? 'mp4' : 'jpg';
      final path = '/s/${randomHexToken(16)}/${randomHexToken(8)}.$ext';
      routes[path] = _StagedRoute(
        file: file,
        expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 10)),
      );
      return StagedMediaHandle(
        publicUrl: base.replace(path: path),
        cleanupKey: path,
      );
    } finally {
      // A cancelled caller must not tear down another pending upload.
      if (--_waiting == 0 && routes.isEmpty) await close();
    }
  }

  Future<void> _launch(
    String executable,
    CloudflaredProcessStarter starter,
  ) async {
    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      if (closed) {
        await server.close(force: true);
        return;
      }
      _server = server;
      server.idleTimeout = PlatformHttpClient.defaultTimeout;
      server.listen(_serve, onError: (Object _) => close());
      final process = await starter(executable, [
        'tunnel',
        '--no-autoupdate',
        '--url',
        'http://127.0.0.1:${server.port}',
      ]);
      _process = process;
      unawaited(
        process.exitCode.then((_) {
          _process = null;
          _fail('Tunnel process exited');
        }, onError: (Object _) => _fail('Tunnel process failed')),
      );
      for (final stream in [process.stdout, process.stderr]) {
        stream
            .transform(const Utf8Decoder(allowMalformed: true))
            .transform(const LineSplitter())
            .listen(
              _readLine,
              onError: (Object _) => _fail('Tunnel output failed'),
            );
      }
      // Cancellation can win before Process.start returns a handle.
      if (closed) await _terminate(process);
    } catch (_) {
      _fail('Could not start cloudflared');
    }
  }

  static final _address = RegExp(
    r'https://[a-zA-Z0-9-]+\.trycloudflare\.com(?=[\s|/]|$)',
  );

  void _readLine(String line) {
    if (_url.isCompleted) return;
    final match = _address.firstMatch(line);
    if (match != null) _url.complete(Uri.parse(match[0]!));
  }

  void _fail(String reason) {
    if (!_url.isCompleted) {
      _url.completeError(StagingException('tunnel_failed', reason));
    }
    unawaited(close());
  }

  Future<void> _serve(HttpRequest request) async {
    final response = request.response;
    final routeKey = request.uri.toString();
    final route = routes[routeKey];
    try {
      if (route == null ||
          route.isExpired ||
          (request.method != 'GET' && request.method != 'HEAD') ||
          !await route.file.exists()) {
        if (route != null && route.isExpired) routes.remove(routeKey);
        response.statusCode = HttpStatus.notFound;
      } else {
        if (request.method == 'GET') {
          route.remainingGets--;
          if (route.remainingGets <= 0) routes.remove(routeKey);
        }
        response.headers
          ..contentType = routeKey.endsWith('.mp4')
              ? ContentType('video', 'mp4')
              : ContentType('image', 'jpeg')
          ..set(HttpHeaders.cacheControlHeader, 'no-store');
        response.contentLength = await route.file.length();
        if (request.method == 'GET') {
          await response
              .addStream(route.file.openRead())
              .timeout(PlatformHttpClient.defaultUploadTimeout);
        }
      }
      await response.close();
    } catch (_) {
      // A revoked file or disconnected client must not expose a local path.
      response.close().ignore();
    }
  }

  Future<void> close() => _closing ??= _stop();

  Future<void> _stop() async {
    routes.clear();
    if (!_url.isCompleted) _url.completeError(_closed);
    final child = _process;
    await Future.wait([
      if (_server != null) _server!.close(force: true),
      if (child != null) _terminate(child),
    ]);
  }
}

Future<void> _terminate(Process child) async {
  const grace = Duration(milliseconds: 500);
  child.kill();
  try {
    await child.exitCode.timeout(grace);
  } on TimeoutException {
    child.kill(ProcessSignal.sigkill);
    await child.exitCode.timeout(grace, onTimeout: () => -1);
  }
}

final class _StagedRoute {
  _StagedRoute({required this.file, required this.expiresAt});

  final File file;
  final DateTime expiresAt;
  // Allow bounded retries by Meta's media crawler before expiring the route.
  int remainingGets = 3;

  bool get isExpired => DateTime.now().toUtc().isAfter(expiresAt);
}
