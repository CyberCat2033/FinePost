import 'dart:async';
import 'dart:io';

import 'package:finepost_app_update/finepost_app_update.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:test/test.dart';

import 'support.dart';

// In-memory transport. Every URL and redirect still goes through ReleaseHttp.
final class Server {
  List<int> body = 'test'.codeUnits;
  int status = 200;
  String? redirect;
  bool honourRange = true;
  bool wrongRange = false;
  int? declaredLength;
  final ranges = <String?>[];
}

final class Headers implements HttpHeaders {
  final values = <String, String>{};
  @override
  String? value(String name) => values[name];
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    values[name] = '$value';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class LocalClient implements HttpClient {
  LocalClient(this.server);
  final Server server;
  @override
  Future<HttpClientRequest> getUrl(Uri url) async => Request(server);
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

final class Request implements HttpClientRequest {
  Request(this.server);
  final Server server;
  @override
  final headers = Headers();
  @override
  bool followRedirects = true;
  @override
  Future<HttpClientResponse> close() async {
    expect(followRedirects, isFalse);
    final range = headers.value(HttpHeaders.rangeHeader);
    server.ranges.add(range);
    final reply = Response(server.body, server.status, server.declaredLength);
    if (server.redirect != null) {
      reply.statusCode = 302;
      reply.headers.set(HttpHeaders.locationHeader, server.redirect!);
    } else if (range != null && server.honourRange && server.status == 200) {
      final start = int.parse(range.substring(6, range.length - 1));
      reply.body = server.body.sublist(start);
      reply.statusCode = 206;
      reply.headers.set(
        HttpHeaders.contentRangeHeader,
        server.wrongRange
            ? 'bytes 0-3/4'
            : 'bytes $start-${server.body.length - 1}/${server.body.length}',
      );
    }
    return reply;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class Response extends Stream<List<int>> implements HttpClientResponse {
  Response(this.body, this.statusCode, this.declaredLength);
  final int? declaredLength;
  List<int> body;
  @override
  int statusCode;
  @override
  int get contentLength => declaredLength ?? body.length;
  @override
  final headers = Headers();
  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) =>
      Stream.fromIterable([
        body.sublist(0, body.length ~/ 2),
        body.sublist(body.length ~/ 2),
      ]).listen(
        onData,
        onError: onError,
        onDone: onDone,
        cancelOnError: cancelOnError,
      );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Server server;
  late Directory cache;
  late GithubArtifactDownloader downloader;

  final original = Directory.systemTemp;
  setUp(() async {
    server = Server();
    cache = await original.createTemp('finepost-update-test-');
    IOOverrides.global = TempOverride(cache);
    downloader = GithubArtifactDownloader(
      http: ReleaseHttp(client: () => LocalClient(server)),
      progressStep: 1,
    );
  });

  tearDown(() async {
    IOOverrides.global = null;
    await cache.delete(recursive: true);
  });

  AppUpdateArtifact local({int size = 4, String? sha}) {
    final base = artifact(AppUpdateKind.linuxTarball, 'x64', size: size);
    return AppUpdateArtifact(
      kind: base.kind,
      arch: base.arch,
      fileName: base.fileName,
      url: base.url,
      size: size,
      sha256: sha ?? base.sha256,
    );
  }

  Future<String> code(Future<Object?> work) async {
    try {
      await work;
    } on AppUpdateFailure catch (error) {
      return error.code;
    }
    return 'ok';
  }

  test('url policy allows only the repository and GitHub release CDN', () {
    bool allowed(String url, {bool redirected = false}) =>
        appUpdateUriAllowed(Uri.parse(url), redirected: redirected);
    expect(
      allowed(
        'https://github.com/CyberCat2033/FinePost/releases/download/v1.2.3/a',
      ),
      isTrue,
    );
    expect(
      allowed('http://github.com/CyberCat2033/FinePost/releases/x'),
      isFalse,
    );
    expect(allowed('https://github.com/Other/FinePost/releases/x'), isFalse);
    expect(
      allowed('https://u:p@github.com/CyberCat2033/FinePost/releases/x'),
      isFalse,
    );
    expect(
      allowed('https://github.com:8443/CyberCat2033/FinePost/releases/x'),
      isFalse,
    );
    expect(allowed('https://release-assets.githubusercontent.com/x'), isFalse);
    expect(
      allowed(
        'https://release-assets.githubusercontent.com/x',
        redirected: true,
      ),
      isTrue,
    );
    expect(
      allowed('https://objects.githubusercontent.com/x', redirected: true),
      isTrue,
    );
    expect(allowed('https://evil.example/x', redirected: true), isFalse);
  });

  test('downloads, verifies and reuses a cached artifact', () async {
    final progress = <int>[];
    final path = await downloader.download(
      local(),
      onProgress: (received, _) => progress.add(received),
      token: CancelToken(),
    );
    expect(await File(path).readAsString(), 'test');
    expect(path, startsWith(cache.path));
    expect(progress.last, 4);
    server.body = 'XXXX'.codeUnits; // the cache is re-hashed, not refetched
    final again = await downloader.download(
      local(),
      onProgress: (_, _) {},
      token: CancelToken(),
    );
    expect(await File(again).readAsString(), 'test');
    expect(server.ranges, hasLength(1));
  });

  test('a checksum mismatch leaves nothing behind', () async {
    server.body = 'tesT'.codeUnits;
    expect(
      await code(
        downloader.download(
          local(),
          onProgress: (_, _) {},
          token: CancelToken(),
        ),
      ),
      AppUpdateCode.checksum,
    );
    expect(Directory('${cache.path}/finepost-update').listSync(), isEmpty);
  });

  test('more bytes than the signed size are refused', () async {
    server.body = 'test-and-more'.codeUnits;
    expect(
      await code(
        downloader.download(
          local(),
          onProgress: (_, _) {},
          token: CancelToken(),
        ),
      ),
      AppUpdateCode.size,
    );
  });

  test('redirect syntax is checked before URI normalization', () async {
    for (final suffix in ['x\n', r'bad\path']) {
      server.redirect = 'https://objects.githubusercontent.com/$suffix';
      final feed = GithubUpdateFeed(
        http: ReleaseHttp(client: () => LocalClient(server)),
      );
      expect(
        await code(feed.fetch('stable', CancelToken())),
        AppUpdateCode.redirect,
      );
    }
    expect(server.ranges, hasLength(2));
  });

  test(
    'cancellation saves a resumable partial without publishing it',
    () async {
      final token = CancelToken();
      final a = local();
      final path = '${cache.path}/finepost-update/${a.fileName}';
      expect(
        await code(
          downloader.download(
            a,
            onProgress: (n, _) {
              if (n > 0) token.cancel();
            },
            token: token,
          ),
        ),
        AppUpdateCode.cancelled,
      );
      expect(File(path).existsSync(), isFalse);
      expect(File('$path.part').readAsStringSync(), 'te');
      await downloader.download(a, onProgress: (_, _) {}, token: CancelToken());
      expect(server.ranges.last, 'bytes=2-');
      expect(File(path).readAsStringSync(), 'test');
      expect(File('$path.part').existsSync(), isFalse);
    },
  );

  test(
    'a hard-linked cache prefix is never opened for writing',
    () async {
      final source = File('${cache.path}/other')..writeAsStringSync('te');
      final a = local();
      final dir = Directory('${cache.path}/finepost-update')..createSync();
      final result = await Process.run('/bin/ln', [
        source.path,
        '${dir.path}/${a.fileName}.part',
      ]).timeout(const Duration(seconds: 5));
      expect(result.exitCode, 0);
      await downloader.download(a, onProgress: (_, _) {}, token: CancelToken());
      expect(source.readAsStringSync(), 'te');
    },
    skip: Platform.isWindows,
  );

  test('a sixth redirect is refused', () async {
    server.redirect = 'https://objects.githubusercontent.com/again';
    expect(
      await code(
        GithubUpdateFeed(
          http: ReleaseHttp(client: () => LocalClient(server)),
        ).fetch('stable', CancelToken()),
      ),
      AppUpdateCode.redirect,
    );
    expect(server.ranges, hasLength(6));
  });

  test('a redirect to another host is refused', () async {
    server.redirect = 'https://evil.example/file';
    expect(
      await code(
        downloader.download(
          local(),
          onProgress: (_, _) {},
          token: CancelToken(),
        ),
      ),
      AppUpdateCode.redirect,
    );
  });

  test('HTTP errors are codes', () async {
    server.status = 404;
    expect(
      await code(
        downloader.download(
          local(),
          onProgress: (_, _) {},
          token: CancelToken(),
        ),
      ),
      AppUpdateCode.http,
    );
  });

  test('resumes a partial download with a range request', () async {
    final a = local();
    await Directory('${cache.path}/finepost-update').create();
    await File(
      '${cache.path}/finepost-update/${a.fileName}.part',
    ).writeAsString('te');
    final path = await downloader.download(
      a,
      onProgress: (_, _) {},
      token: CancelToken(),
    );
    expect(await File(path).readAsString(), 'test');
    expect(server.ranges.single, 'bytes=2-');
  });

  test(
    'refuses incorrect Content-Range and corrupt resumed prefixes',
    () async {
      final a = local();
      final part = File('${cache.path}/finepost-update/${a.fileName}.part');
      await part.create(recursive: true);
      await part.writeAsString('xx');
      Future<String> attempt() => code(
        downloader.download(a, onProgress: (_, _) {}, token: CancelToken()),
      );
      server.wrongRange = true;
      expect(await attempt(), AppUpdateCode.http);
      server.wrongRange = false;
      expect(await attempt(), AppUpdateCode.checksum);
      expect(part.existsSync(), isFalse);
    },
  );

  test('streamed sizes are enforced without Content-Length', () async {
    server.declaredLength = -1;
    for (final size in [3, 5]) {
      expect(
        await code(
          downloader.download(
            local(size: size),
            onProgress: (_, _) {},
            token: CancelToken(),
          ),
        ),
        AppUpdateCode.size,
      );
    }
  });

  test('a server ignoring the range restarts from zero', () async {
    final a = local();
    server.honourRange = false;
    await Directory('${cache.path}/finepost-update').create();
    await File(
      '${cache.path}/finepost-update/${a.fileName}.part',
    ).writeAsString('xx');
    final path = await downloader.download(
      a,
      onProgress: (_, _) {},
      token: CancelToken(),
    );
    expect(await File(path).readAsString(), 'test');
  });

  test('old release files are removed from the cache', () async {
    await Directory('${cache.path}/finepost-update').create();
    final stale = File(
      '${cache.path}/finepost-update/finepost-1.0.0-linux-x64.tar.gz',
    );
    await stale.writeAsString('old');
    final unrelated = File('${cache.path}/finepost-update/keep.txt');
    await unrelated.writeAsString('keep');
    await downloader.download(
      local(),
      onProgress: (_, _) {},
      token: CancelToken(),
    );
    expect(stale.existsSync(), isFalse);
    expect(unrelated.existsSync(), isTrue);
  });

  test('clearing removes release files and partial downloads only', () async {
    await downloader.download(
      local(),
      onProgress: (_, _) {},
      token: CancelToken(),
    );
    final updates = Directory('${cache.path}/finepost-update');
    final part = File('${updates.path}/finepost-1.0.1-linux-x64.tar.gz.part');
    await part.writeAsString('partial');
    final unrelated = File('${updates.path}/keep.txt');
    await unrelated.writeAsString('keep');
    await downloader.clear();
    expect(updates.listSync().map((e) => e.uri.pathSegments.last).toList(), [
      'keep.txt',
    ]);
    // Clearing twice leaves unrelated files alone.
    await downloader.clear();
  });

  test('the feed caps the manifest size', () async {
    server.body = List.filled(appUpdateManifestMaxBytes + 1, 0x20);
    final feed = GithubUpdateFeed(
      http: ReleaseHttp(client: () => LocalClient(server)),
    );
    expect(await code(feed.fetch('stable', CancelToken())), AppUpdateCode.size);
    server.declaredLength = -1;
    expect(await code(feed.fetch('stable', CancelToken())), AppUpdateCode.size);
    expect(
      await code(Future.sync(() => feed.fetch('nightly', CancelToken()))),
      AppUpdateCode.channelMismatch,
    );
  });
}
