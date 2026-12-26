import 'dart:async';
import 'dart:io';

import 'package:finepost_domain/finepost_domain.dart';
import 'package:finepost_media_core/finepost_media_core.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const _abcSha =
    'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';

void main() {
  late Directory dir;
  late HttpServer server;
  late File target;
  late File part;
  late String url;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('finepost-model-');
    addTearDown(() => dir.delete(recursive: true));
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    url = 'http://127.0.0.1:${server.port}/model';
    target = File(p.join(dir.path, 'siglip_base_patch16_224_q8.onnx'));
    part = File('${target.path}.part');
  });

  SiglipModelManager manager({String? sha}) => SiglipModelManager(
    cacheDir: dir.path,
    downloadUrl: url,
    expectedSha256: sha,
  );

  test(
    'defaults and offline status ignore partial files and verify cached weights',
    () async {
      final models = SiglipModelManager(cacheDir: dir.path);
      expect(models.modelId, 'siglip-base-patch16-224-q8');
      expect(
        models.downloadUrl,
        'https://huggingface.co/Xenova/siglip-base-patch16-224/resolve/main/onnx/vision_model_quantized.onnx',
      );
      await part.writeAsString('partial');
      expect((await models.status()).state, SiglipModelState.notDownloaded);
      await target.create();
      expect((await models.status()).state, SiglipModelState.error);
      await target.writeAsString('abc');
      expect(
        (await manager(sha: _abcSha).status()).state,
        SiglipModelState.ready,
      );
      await target.writeAsString('bad');
      expect(
        (await manager(sha: _abcSha).status()).state,
        SiglipModelState.error,
      );
    },
  );

  test(
    'redirect, progress, one active download and atomic replacement',
    () async {
      await target.writeAsString('old');
      final models = manager(sha: _abcSha.toUpperCase());
      final first = Completer<void>();
      final resume = Completer<void>();
      server.listen((request) async {
        final response = request.response;
        if (request.uri.path == '/model') {
          await response.redirect(Uri.parse('/redirected'));
          return;
        }
        response.bufferOutput = false;
        response.contentLength = 3;
        response.write('a');
        await response.flush();
        await resume.future;
        response.write('bc');
        await response.close();
      });
      final progress = <(int, int?)>[];
      final result = models.download(
        onProgress: (done, total) {
          progress.add((done, total));
          if (!first.isCompleted) first.complete();
        },
      );
      expect(models.download(), same(result));
      await first.future.timeout(const Duration(seconds: 5));
      final status = await models.status();
      expect(status.state, SiglipModelState.downloading);
      expect(status.progress, closeTo(1 / 3, 0.001));
      expect(await target.readAsString(), 'old');
      expect(await part.readAsString(), 'a');
      resume.complete();
      final ready = await result;
      expect(ready.state, SiglipModelState.ready);
      expect(ready.modelPath, target.path);
      expect(ready.progress, 1);
      expect(progress, [(1, 3), (3, 3)]);
      expect(await target.readAsString(), 'abc');
      expect(await part.exists(), isFalse);
      expect((await models.status()).state, SiglipModelState.ready);
    },
  );

  test(
    'stream cancellation aborts a stalled response and removes partial data',
    () async {
      final models = manager();
      final token = CancelToken();
      server.listen((request) async {
        request.response.bufferOutput = false;
        request.response.write('abc');
        await request.response.flush();
      });
      final status = await models
          .download(
            cancelToken: token,
            onProgress: (done, total) {
              expect(total, isNull);
              token.cancel();
            },
          )
          .timeout(const Duration(seconds: 5));
      expect(status.state, SiglipModelState.notDownloaded);
      expect(await target.exists(), isFalse);
      expect(await part.exists(), isFalse);
    },
  );

  test('cancel before request and while waiting for headers', () async {
    final models = manager();
    final token = CancelToken();
    final cancelled = await models.download(
      cancelToken: CancelToken()..cancel(),
    );
    expect(cancelled.state, SiglipModelState.notDownloaded);
    final immediate = CancelToken();
    final pending = models.download(cancelToken: immediate);
    immediate.cancel();
    expect((await pending).state, SiglipModelState.notDownloaded);
    server.listen((request) => token.cancel());
    final status = await models
        .download(cancelToken: token)
        .timeout(const Duration(seconds: 5));
    expect(status.state, SiglipModelState.notDownloaded);
    expect(await part.exists(), isFalse);
  });

  for (final (code, body, message) in [
    (404, 'private response', '404'),
    (200, '', 'Incomplete'),
    (200, 'wrong model', 'SHA-256'),
  ]) {
    test(
      '$message error preserves old model and cleans up before retry',
      () async {
        await target.writeAsString('abc');
        if (!Platform.isWindows && message == 'SHA-256') {
          await Link(part.path).create(target.path);
        }
        var retry = false;
        server.listen((request) async {
          request.response.statusCode = retry ? 200 : code;
          request.response.write(retry ? 'abc' : body);
          await request.response.close();
        });
        final models = manager(sha: _abcSha);
        final failed = await models.download();
        expect(failed.state, SiglipModelState.error);
        expect(failed.errorMessage, contains(message));
        expect(failed.errorMessage, isNot(contains('private response')));
        expect(await part.exists(), isFalse);
        expect(await target.readAsString(), 'abc');
        retry = true;
        expect((await models.download()).state, SiglipModelState.ready);
      },
    );
  }

  test('model operations remain usable without the native engine', () async {
    server.listen((request) async {
      request.response.write('abc');
      await request.response.close();
    });
    final client = NativeMediaCoreClient.open(
      libraryPath: p.join(dir.path, 'missing.so'),
      modelCacheDir: dir.path,
      siglipDownloadUrl: url,
      siglipModelId: 'custom',
      siglipExpectedSha256: _abcSha,
    );
    addTearDown(client.dispose);
    expect((await client.getSiglipStatus()).modelId, 'custom');
    expect((await client.downloadSiglipModel()).state, SiglipModelState.ready);
  });
}
