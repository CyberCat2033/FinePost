import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:finepost_platforms/src/aws_sigv4.dart';
import 'package:finepost_platforms/src/cloudflare_r2_staging.dart';
import 'package:finepost_platforms/src/cloudflared_tunnel_staging.dart';
import 'package:finepost_platforms/src/platform_http.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final _jpeg = Uint8List.fromList([0xff, 0xd8, 1, 2, 0xff, 0xd9]);
final _now = DateTime.utc(2026, 12, 12, 10, 11, 12);
const _limit = Duration(seconds: 3);
const _short = Duration(milliseconds: 100);

CloudflareR2Config _config({
  String account = 'test-account',
  String bucket = 'test-bucket',
  String url = 'https://photos.invalid/prefix/',
  String key = 'example-id',
  String secret = 'example-secret',
}) => CloudflareR2Config(
  accountId: account,
  bucketName: bucket,
  publicBaseUrl: url,
  accessKeyId: key,
  secretAccessKey: secret,
);

Matcher _failure(String code) =>
    throwsA(isA<StagingException>().having((e) => e.code, 'code', code));

void main() {
  late File photo;
  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('finepost_staging_');
    addTearDown(() => dir.delete(recursive: true));
    photo = await File(p.join(dir.path, 'private.jpg')).writeAsBytes(_jpeg);
  });

  group('R2', () {
    late HttpServer server;
    late CloudflareR2Staging r2;
    late CloudflareR2Config config;
    late List<HttpRequest> requests;
    late List<List<int>> bodies;
    late int status;
    late Completer<void> received;
    late bool stall;

    Uri endpoint(String account, String bucket, String? key) => Uri.http(
      '127.0.0.1:${server.port}',
      '/$account/$bucket${key == null ? '' : '/$key'}',
    );

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      requests = [];
      bodies = [];
      status = 200;
      stall = false;
      received = Completer<void>();
      server.listen((request) async {
        requests.add(request);
        bodies.add(await request.expand((bytes) => bytes).toList());
        if (!received.isCompleted) received.complete();
        if (stall) return;
        final response = request.response..statusCode = status;
        if (status >= 400) {
          final sensitive =
              '${config.accessKeyId} ${config.secretAccessKey} Signature=private';
          response.reasonPhrase = sensitive;
          if (request.method != 'HEAD') response.write(sensitive);
        }
        await response.close();
      });
      config = _config();
      r2 = CloudflareR2Staging.dynamic(
        configProvider: () async => config,
        endpointBuilder: endpoint,
        clock: () => _now,
        timeout: _limit,
      );
      addTearDown(r2.dispose);
    });

    void verifyRequest(
      int index,
      String method, {
      String? key,
      Uint8List? bytes,
    }) {
      final request = requests[index];
      expect(request.method, method);
      final uri = endpoint('test-account', 'test-bucket', key);
      expect(request.uri.toString(), uri.path);
      expect(bodies[index], bytes ?? <int>[]);
      final headers = request.headers;
      expect(
        headers.value('content-type'),
        bytes == null ? null : 'image/jpeg',
      );
      expect(
        headers.value('cache-control'),
        method == 'PUT' ? 'no-store' : null,
      );
      expect(
        headers.value('x-amz-content-sha256'),
        sha256.convert(bytes ?? <int>[]).toString(),
      );
      expect(headers.value('x-amz-date'), '20261212T101112Z');
      final signed = AwsSigV4Signer.signS3Request(
        method: method,
        uri: uri,
        accessKeyId: config.accessKeyId,
        secretAccessKey: config.secretAccessKey,
        payloadBytes: bytes,
        contentType: bytes == null ? null : 'image/jpeg',
        cacheControl: method == 'PUT' ? 'no-store' : null,
        now: _now,
      );
      expect(
        headers.value('authorization') == signed['authorization'],
        isTrue,
        reason: 'Unexpected $method SigV4 authorization',
      );
    }

    test(
      'read-only HEAD signs the bucket with the current credentials',
      () async {
        expect(r2.kind, StagingProviderKind.cloudflareR2);
        expect((await r2.testConnection()).ok, isTrue);
        verifyRequest(0, 'HEAD');
        config = _config(key: 'test-bucket', secret: 'rotated');
        final result = await r2.testConnection();
        expect(result.ok, isTrue);
        expect(result.messageSafe, isNot(contains(config.accessKeyId)));
        verifyRequest(1, 'HEAD');
        expect(requests, hasLength(2));
      },
    );

    test(
      'rejects invalid config before resolving an endpoint or uploading',
      () async {
        var called = false;
        for (final invalid in [
          _config(account: ''),
          _config(bucket: ' '),
          _config(url: ''),
          _config(key: ' '),
          _config(secret: ''),
          _config(account: 'a.b'),
          _config(bucket: 'a/b'),
          _config(url: 'http://example.invalid'),
          _config(url: 'https://'),
          _config(url: 'https://user@a.invalid'),
          _config(url: 'https://a.invalid/?q'),
          _config(url: 'https://a.invalid/#f'),
        ]) {
          final provider = CloudflareR2Staging(
            config: invalid,
            endpointBuilder: (a, b, k) {
              called = true;
              return endpoint(a, b, k);
            },
          );
          expect((await provider.testConnection()).ok, isFalse);
          await expectLater(
            provider.stageFile(photo.path, CancelToken()),
            _failure('invalid_config'),
          );
        }
        expect(called, isFalse);
        expect(requests, isEmpty);
      },
    );

    test(
      'PUT signs the JPEG and DELETE accepts only 200, 204 or 404',
      () async {
        status = 201;
        final handle = await r2.stageFile(photo.path, CancelToken());
        expect(handle.cleanupKey, matches(r'^staging/[0-9a-f]{32}\.jpg$'));
        expect(
          handle.publicUrl.toString(),
          'https://photos.invalid/prefix/${handle.cleanupKey}',
        );
        verifyRequest(0, 'PUT', key: handle.cleanupKey, bytes: _jpeg);
        for (final code in [200, 204, 404]) {
          status = code;
          await r2.deleteStaged(handle);
          verifyRequest(requests.length - 1, 'DELETE', key: handle.cleanupKey);
        }
        expect(requests, hasLength(4));
        status = 202;
        await expectLater(r2.deleteStaged(handle), _failure('r2_http'));
      },
    );

    test(
      'rejects invalid cleanup keys, missing and empty files and pre-cancellation',
      () async {
        for (final key in [
          'other/file',
          'staging/../x',
          'staging/%2E%2E/x',
          'staging/',
          'staging/a..b',
        ]) {
          final handle = StagedMediaHandle(publicUrl: Uri(), cleanupKey: key);
          await expectLater(r2.deleteStaged(handle), _failure('invalid_key'));
        }
        await expectLater(
          r2.stageFile(photo.path, CancelToken()..cancel()),
          _failure('cancelled'),
        );
        await photo.writeAsBytes([]);
        await expectLater(
          r2.stageFile(photo.path, CancelToken()),
          _failure('source_empty'),
        );
        await photo.delete();
        await expectLater(
          r2.stageFile(photo.path, CancelToken()),
          _failure('source_missing'),
        );
        expect(requests, isEmpty);
      },
    );

    test('streams an MP4 with signed content type and deletes it', () async {
      final clip = await File(
        p.join(photo.parent.path, 'private.MP4'),
      ).writeAsString('video');
      final handle = await r2.stageFile(clip.path, CancelToken());
      expect(handle.publicUrl.path, endsWith('.mp4'));
      expect(requests.single.headers.contentType?.mimeType, 'video/mp4');
      expect(bodies.single, utf8.encode('video'));
      expect(
        requests.single.headers.value('x-amz-content-sha256'),
        sha256.convert(bodies.single).toString(),
      );
      await r2.deleteStaged(handle);
      expect(requests.last.method, 'DELETE');
      expect(requests.last.uri, requests.first.uri);
    });

    test('cancels a PUT while waiting for the server', () async {
      stall = true;
      final token = CancelToken();
      final result = r2.stageFile(photo.path, token);
      await received.future.timeout(_limit);
      token.cancel();
      await expectLater(
        result.timeout(const Duration(seconds: 1)),
        _failure('cancelled'),
      );
    });

    test(
      'bounds a stalled HEAD and hides exceptions from endpoint construction',
      () async {
        stall = true;
        final provider = CloudflareR2Staging(
          config: config,
          endpointBuilder: endpoint,
          timeout: _short,
        );
        expect(
          (await provider.testConnection()).messageSafe,
          contains('timed out'),
        );
        final broken = CloudflareR2Staging(
          config: config,
          endpointBuilder: (_, _, _) => throw HttpException(
            'Signature=private ${config.secretAccessKey}',
          ),
        );
        final failure = await broken.testConnection();
        expect(failure.ok, isFalse);
        expect(failure.messageSafe, isNot(contains('private')));
        expect(failure.messageSafe, isNot(contains(config.secretAccessKey)));
      },
    );

    test(
      'HEAD, PUT and DELETE never echo sensitive reasons or bodies',
      () async {
        final handle = await r2.stageFile(photo.path, CancelToken());
        for (final code in [403, 500]) {
          status = code;
          final safe = allOf(
            contains('$code'),
            isNot(contains(config.accessKeyId)),
            isNot(contains(config.secretAccessKey)),
            isNot(contains('Signature')),
          );
          final failure = throwsA(
            isA<StagingException>().having(
              (e) => e.toString(),
              'safe message',
              safe,
            ),
          );
          final check = await r2.testConnection();
          expect(check.ok, isFalse);
          expect(check.messageSafe, safe);
          await expectLater(r2.stageFile(photo.path, CancelToken()), failure);
          await expectLater(r2.deleteStaged(handle), failure);
        }
      },
    );
  });

  group('cloudflared --version', () {
    test(
      'reads the first safe line on either stream and honors the binary path',
      () async {
        for (final custom in [false, true]) {
          const version = 'cloudflared version 1.2.3';
          final tunnel = CloudflaredTunnelStaging(
            config: CloudflaredConfig(
              binaryPath: custom ? ' /custom path/tool ' : ' ',
            ),
            processRunner: (binary, args) async {
              expect(binary, custom ? '/custom path/tool' : 'cloudflared');
              expect(args, ['--version']);
              return ProcessResult(
                1,
                0,
                custom ? '' : '\n $version\nnext',
                '$version\nmore',
              );
            },
          );
          final result = await tunnel.testConnection();
          expect(result.ok, isTrue);
          expect(result.messageSafe, version);
          expect(result.metadata['version'], version);
        }
      },
    );

    test('terminates a hung version process', () async {
      final child = _FakeProcess();
      final tunnel = CloudflaredTunnelStaging(
        processStarter: (_, args) async {
          expect(args, ['--version']);
          return child;
        },
        checkTimeout: _short,
      );
      final result = await tunnel.testConnection();
      expect(result.ok, isFalse);
      expect(result.messageSafe, contains('timed out'));
      await child.exitCode.timeout(_limit);
      expect(child.signals, [ProcessSignal.sigterm]);
    });

    test(
      'redacts metadata and reports missing, failed, empty or stalled probes safely',
      () async {
        Future<ConnectionCheckResult> check(CloudflaredProcessRunner runner) =>
            CloudflaredTunnelStaging(
              config: const CloudflaredConfig(binaryPath: '/private/bin'),
              processRunner: runner,
              checkTimeout: _short,
            ).testConnection();

        final safe = await check(
          (_, _) async => ProcessResult(1, 0, 'version Bearer private', ''),
        );
        expect(safe.metadata['version'], 'version [REDACTED]');
        expect(safe.messageSafe, safe.metadata['version']);
        for (final result in [
          await check(
            (exe, args) async => throw ProcessException(exe, args, 'private'),
          ),
          await check(
            (_, _) async => ProcessResult(1, 1, 'private', 'private'),
          ),
          await check((_, _) async => ProcessResult(1, 0, ' ', '')),
          await check((_, _) => Completer<ProcessResult>().future),
        ]) {
          expect(result.ok, isFalse);
          expect(result.messageSafe, isNot(contains('private')));
        }
      },
    );
  });

  group('quick tunnel', () {
    late CloudflaredTunnelStaging tunnel;
    late _FakeProcess child;
    late Completer<Uri> started;
    late int launches;

    setUp(() {
      child = _FakeProcess();
      started = Completer<Uri>();
      launches = 0;
      tunnel = CloudflaredTunnelStaging(
        config: const CloudflaredConfig(
          binaryPath: ' custom ',
          startupTimeout: _limit,
        ),
        processStarter: (binary, args) async {
          launches++;
          expect(binary, 'custom');
          expect(args.take(3), ['tunnel', '--no-autoupdate', '--url']);
          expect(args, hasLength(4));
          final base = Uri.parse(args.last);
          expect(base.host, '127.0.0.1');
          expect(base.scheme, 'http');
          expect(base.port, greaterThan(0));
          started.complete(base);
          return child;
        },
      );
      addTearDown(() => tunnel.dispose());
    });

    Future<void> expectClosed(Uri base) async {
      await expectLater(
        Socket.connect(base.host, base.port, timeout: _limit),
        throwsA(isA<SocketException>()),
      );
    }

    test(
      'serves only exact JPEG routes, revokes one and closes the shared server',
      () async {
        expect(tunnel.kind, StagingProviderKind.cloudflaredTunnel);
        final first = tunnel.stageFile(photo.path, CancelToken());
        final base = await started.future.timeout(_limit);
        child.err.add(
          utf8.encode('ignore https://bad.trycloudflare.com.invalid\n'),
        );
        child.err.add(utf8.encode('| https://test-'));
        child.err.add(utf8.encode('host.trycloudflare.com |\n'));
        final handle = await first;
        final second = await tunnel.stageFile(photo.path, CancelToken());
        expect(launches, 1);
        expect(
          handle.cleanupKey,
          matches(r'^/s/[a-f0-9]{32}/[a-f0-9]{16}\.jpg$'),
        );
        expect(
          handle.publicUrl.toString(),
          'https://test-host.trycloudflare.com${handle.cleanupKey}',
        );
        expect(second.cleanupKey, isNot(handle.cleanupKey));
        Future<PlatformHttpResponse> request(
          String path, [
          String method = 'GET',
        ]) => const PlatformHttpClient().send(
          method: method,
          uri: base.resolve(path),
          timeout: _limit,
        );
        for (final method in ['GET', 'HEAD']) {
          final response = await request(handle.cleanupKey, method);
          expect(response.statusCode, 200);
          expect(response.headers['content-type'], 'image/jpeg');
          expect(response.headers['cache-control'], 'no-store');
          expect(response.headers['content-length'], '${_jpeg.length}');
          expect(response.bodyBytes, method == 'GET' ? _jpeg : <int>[]);
        }
        for (final path in [
          '/',
          '/private.jpg',
          '${handle.cleanupKey}/extra',
          '${handle.cleanupKey}?query',
        ]) {
          expect((await request(path)).statusCode, 404);
        }
        expect((await request(handle.cleanupKey, 'POST')).statusCode, 404);
        await tunnel.deleteStaged(handle);
        expect((await request(handle.cleanupKey)).statusCode, 404);
        expect((await request(second.cleanupKey)).bodyBytes, _jpeg);
        await tunnel.dispose();
        await tunnel.dispose();
        expect(child.signals, [ProcessSignal.sigterm]);
        await expectClosed(base);
        await expectLater(
          tunnel.stageFile(photo.path, CancelToken()),
          _failure('closed'),
        );
      },
    );

    test('serves video/mp4 only on the randomized video path', () async {
      final clip = await File(
        p.join(photo.parent.path, 'private.mp4'),
      ).writeAsString('video');
      final future = tunnel.stageFile(clip.path, CancelToken());
      final base = await started.future.timeout(_limit);
      child.err.add(utf8.encode('https://test-host.trycloudflare.com\n'));
      final handle = await future;
      expect(handle.publicUrl.path, endsWith('.mp4'));
      final response = await const PlatformHttpClient().send(
        method: 'GET',
        uri: base.resolve(handle.cleanupKey),
        timeout: _limit,
      );
      expect(response.headers['content-type'], 'video/mp4');
      expect(response.bodyText, 'video');
      await tunnel.deleteStaged(handle);
    });

    test('missing file and pre-cancellation do not start a child', () async {
      await expectLater(
        tunnel.stageFile(photo.path, CancelToken()..cancel()),
        _failure('cancelled'),
      );
      await photo.delete();
      await expectLater(
        tunnel.stageFile(photo.path, CancelToken()),
        _failure('source_missing'),
      );
      expect(launches, 0);
    });

    test('a failed spawn hides process details and closes the port', () async {
      tunnel = CloudflaredTunnelStaging(
        processStarter: (binary, args) async {
          started.complete(Uri.parse(args.last));
          throw ProcessException(binary, args, 'private');
        },
      );
      await expectLater(
        tunnel.stageFile(photo.path, CancelToken()),
        throwsA(
          isA<StagingException>()
              .having((e) => e.code, 'code', 'tunnel_failed')
              .having(
                (e) => e.messageSafe,
                'safe message',
                isNot(contains('private')),
              ),
        ),
      );
      await expectClosed(await started.future.timeout(_limit));
    });

    test('early exit fails immediately and closes the port', () async {
      final result = tunnel.stageFile(photo.path, CancelToken());
      final base = await started.future.timeout(_limit);
      child.finish(1);
      await expectLater(
        result.timeout(const Duration(seconds: 1)),
        _failure('tunnel_failed'),
      );
      await expectClosed(base);
    });

    test(
      'startup timeout terminates the child and closes the server',
      () async {
        tunnel = CloudflaredTunnelStaging(
          processStarter: tunnel.processStarter,
          startupTimeout: _short,
          config: const CloudflaredConfig(binaryPath: 'custom'),
        );
        await expectLater(
          tunnel.stageFile(photo.path, CancelToken()),
          _failure('timeout'),
        );
        expect(child.signals, [ProcessSignal.sigterm]);
        await expectClosed(await started.future.timeout(_limit));
      },
    );

    test(
      'startup cancellation closes the port and escalates an ignored SIGTERM',
      () async {
        child.ignoreTerm = true;
        final token = CancelToken();
        final result = tunnel.stageFile(photo.path, token);
        final base = await started.future.timeout(_limit);
        token.cancel();
        await expectLater(result, _failure('cancelled'));
        expect(child.signals, [ProcessSignal.sigterm, ProcessSignal.sigkill]);
        await expectClosed(base);
      },
    );

    test('dispose during Process.start still kills a late child', () async {
      final pending = Completer<Process>();
      tunnel = CloudflaredTunnelStaging(
        processStarter: (_, args) {
          started.complete(Uri.parse(args.last));
          return pending.future;
        },
      );
      final result = expectLater(
        tunnel.stageFile(photo.path, CancelToken()),
        _failure('closed'),
      );
      final base = await started.future.timeout(_limit);
      await tunnel.dispose();
      await result;
      await expectClosed(base);
      pending.complete(child);
      await child.exitCode.timeout(_limit);
      expect(child.signals, [ProcessSignal.sigterm]);
    });

    test(
      'concurrent callers share startup, cancelling one preserves the other',
      () async {
        final keep = _ObservedCancelToken();
        final token = _ObservedCancelToken();
        final first = tunnel.stageFile(photo.path, keep);
        final second = tunnel.stageFile(photo.path, token);
        // File.exists can complete in either order. Wait for both registrations.
        await Future.wait([
          keep.listening.future,
          token.listening.future,
        ]).timeout(_limit);
        final base = await started.future.timeout(_limit);
        token.cancel();
        await expectLater(second, _failure('cancelled'));
        expect(child.signals, isEmpty);
        child.out.add(utf8.encode('https://ready.trycloudflare.com\n'));
        expect((await first).publicUrl.host, 'ready.trycloudflare.com');
        expect(launches, 1);
        child.finish(0);
        await Future<void>.delayed(Duration.zero);
        await expectClosed(base);
      },
    );
  });
}

final class _ObservedCancelToken implements CancelToken {
  final _token = CancelToken();
  final listening = Completer<void>();

  @override
  Future<void> get onCancel {
    if (!listening.isCompleted) listening.complete();
    return _token.onCancel;
  }

  @override
  bool get isCancelled => _token.isCancelled;

  @override
  void cancel() => _token.cancel();
}

final class _FakeProcess implements Process {
  final out = StreamController<List<int>>();
  final err = StreamController<List<int>>();
  final _exit = Completer<int>();
  final signals = <ProcessSignal>[];
  bool ignoreTerm = false;

  @override
  Stream<List<int>> get stdout => out.stream;
  @override
  Stream<List<int>> get stderr => err.stream;
  @override
  Future<int> get exitCode => _exit.future;
  @override
  int get pid => 1;
  @override
  IOSink get stdin => throw UnsupportedError('stdin');

  void finish(int code) {
    if (_exit.isCompleted) return;
    _exit.complete(code);
    unawaited(out.close());
    unawaited(err.close());
  }

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    signals.add(signal);
    if (!ignoreTerm || signal == ProcessSignal.sigkill) finish(-1);
    return true;
  }
}
