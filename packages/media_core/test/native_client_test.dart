import 'dart:convert';
import 'dart:io';

import 'package:finepost_domain/finepost_domain.dart';
import 'package:finepost_media_core/finepost_media_core.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test(
    'missing library is harmless until a native operation is requested',
    () async {
      final client = NativeMediaCoreClient.open(
        libraryPath: 'no-such-library.so',
      );
      addTearDown(client.dispose);
      expect(client.isNativeAvailable, isFalse);
      expect(client.engineVersion, 'unavailable');
      final unavailable = throwsA(isA<MediaCoreUnavailableException>());
      await expectLater(
        client.importBatch(
          MediaImportRequest(sourcePaths: [], thumbnailCacheDir: 'thumbs'),
        ),
        unavailable,
      );
      await expectLater(client.prepareVlmImage('a.jpg'), unavailable);
      await expectLater(client.computeEmbedding('a.jpg'), unavailable);
      await expectLater(
        client.computeCropRect(
          width: 2,
          height: 1,
          cropMode: MediaExportCropMode.original,
        ),
        unavailable,
      );
      await expectLater(
        client.exportForPlatform(
          const MediaExportRequest(sourcePath: 'a.jpg', outputPath: 'b.jpg'),
        ),
        unavailable,
      );
    },
  );

  final envLib = Platform.environment['FINEPOST_MEDIA_CORE_LIB'];
  final requireNative =
      Platform.environment['FINEPOST_REQUIRE_NATIVE_CORE'] == '1';
  final names = Platform.isWindows
      ? ['finepost_media_core.dll', 'libfinepost_media_core.dll']
      : [
          Platform.isMacOS
              ? 'libfinepost_media_core.dylib'
              : 'libfinepost_media_core.so',
        ];
  final built =
      (envLib != null && envLib.isNotEmpty && File(envLib).existsSync()) ||
      [
        for (final root in ['.', '../..'])
          for (final profile in ['release', 'debug'])
            for (final name in names)
              File(
                p.join(root, 'native', 'media_core', 'target', profile, name),
              ),
      ].any((file) => file.existsSync());

  group(
    'Rust FFI',
    () {
      late NativeMediaCoreClient client;
      late Directory dir;

      setUp(() async {
        client = NativeMediaCoreClient.open();
        addTearDown(client.dispose);
        expect(
          client.isNativeAvailable,
          isTrue,
          reason: 'Check the exported fp_* symbols',
        );
        expect(
          client.engineVersion,
          isNot(anyOf('unavailable', isEmpty, startsWith('{'))),
        );
        dir = await Directory.systemTemp.createTemp('finepost-native-');
        addTearDown(() => dir.delete(recursive: true));
      });

      test(
        'real PNG import, thumbnail, embedding, JPEG buffer, crop and export',
        () async {
          final source = File(p.join(dir.path, 'кадр.png'));
          await source.writeAsBytes(
            base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAABAAAAAMCAIAAADkharWAAAAFUlEQVR4nGP4r9BAEmIY1TCqATsCAOn3N1Cb3QITAAAAAElFTkSuQmCC',
            ),
          );
          final items = await client.importBatch(
            MediaImportRequest(
              sourcePaths: [source.path],
              thumbnailCacheDir: dir.path,
            ),
          );
          final item = items.single;
          expect(item.error, isNull);
          expect(item.fileName, 'кадр.png');
          expect([item.width, item.height], [16, 12]);
          expect(item.sha256, hasLength(64));
          expect(item.pHash, hasLength(16));
          expect(await File(item.thumbnailPath!).exists(), isTrue);
          expect(item.embedding, isNotEmpty);
          expect(await client.computeEmbedding(source.path), item.embedding);
          final jpeg = await client.prepareVlmImage(source.path);
          expect(jpeg.take(2), [0xff, 0xd8]);
          final rect = await client.computeCropRect(
            width: 16,
            height: 12,
            cropMode: MediaExportCropMode.crop1x1,
          );
          expect([rect.x, rect.y, rect.width, rect.height], [2, 0, 12, 12]);
          final output = File(p.join(dir.path, 'out.jpg'));
          final exported = await client.exportForPlatform(
            MediaExportRequest(
              sourcePath: source.path,
              outputPath: output.path,
              cropMode: MediaExportCropMode.crop1x1,
            ),
          );
          expect([exported.width, exported.height], [12, 12]);
          expect(exported.outputPath, output.path);
          expect(exported.fileSizeBytes, await output.length());
          final missing = p.join(dir.path, 'missing.png');
          await expectLater(
            client.prepareVlmImage(missing),
            throwsA(isA<MediaCoreException>()),
          );
          await expectLater(
            client.computeEmbedding(missing),
            throwsA(isA<MediaCoreException>()),
          );
        },
      );

      test('sharp PNG edges score higher than blurred edges', () async {
        // The same 96x64 black-to-white edge, abrupt vs a 32-pixel ramp.
        final sharp = File(p.join(dir.path, 'sharp.png'));
        final blurry = File(p.join(dir.path, 'blurry.png'));
        await sharp.writeAsBytes(base64Decode(_edgePng));
        await blurry.writeAsBytes(
          base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAGAAAABACAAAAADAXy3SAAAAfklEQVR4AWNAAARAACDgEJBQ0DCwcPAIiEjIKKho6JgwY8GKDTsOnLhw48GLDz/+IwACIMB/JgYEQAAEQAAEQAAEQAAEAINRC0YtGLVg1IJRC0YtGLVg1IJRC0YtGLVg1IJRC0YtGLVg1IJRC0YtGLVg1IJRC0YtGLWA2hYAAN/rL99O7+mAAAAAAElFTkSuQmCC',
          ),
        );
        final probes = await client.importBatch(
          MediaImportRequest(
            sourcePaths: [sharp.path, blurry.path],
            thumbnailCacheDir: dir.path,
          ),
        );
        expect(probes.map((p) => p.error), everyElement(isNull));
        expect(
          probes.first.sharpnessScore,
          greaterThan(probes.last.sharpnessScore!),
        );
      });

      test('text and PNG watermarks introduce edges on a flat JPEG', () async {
        final source = File(p.join(dir.path, 'gray.png'));
        final logo = File(p.join(dir.path, 'logo.png'));
        await source.writeAsBytes(
          base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAGAAAABACAAAAADAXy3SAAAAYElEQVR4AWNQQAAEQAAEQAAEQAAEQAAwYGJAAARAAARAAARAAARAADAYtWDUglELRi0YtWDUglELRi0YtWDUglELRi0YtWDUglELRi0YtWDUglELRi0YtWDUglELqG0BANs6DH/1wMizAAAAAElFTkSuQmCC',
          ),
        );
        await logo.writeAsBytes(base64Decode(_edgePng));
        final paths = <String>[];
        for (final mark in [
          const WatermarkConfig.off(),
          const WatermarkConfig(
            mode: WatermarkMode.text,
            text: 'FP',
            scale: .5,
          ),
          WatermarkConfig(
            mode: WatermarkMode.png,
            logoPath: logo.path,
            scale: .5,
          ),
        ]) {
          final result = await client.exportForPlatform(
            MediaExportRequest(
              sourcePath: source.path,
              outputPath: p.join(dir.path, '${mark.mode.name}.jpg'),
              watermark: mark,
            ),
          );
          paths.add(result.outputPath);
        }
        // Probe decoded pixels, so metadata-only changes cannot pass.
        final probes = await client.importBatch(
          MediaImportRequest(sourcePaths: paths, thumbnailCacheDir: dir.path),
        );
        expect(probes.map((p) => p.error), everyElement(isNull));
        expect(probes.first.sharpnessScore, 0);
        expect(
          probes.skip(1).map((p) => p.sharpnessScore),
          everyElement(greaterThan(0)),
        );
      });

      test(
        'ordered per-file errors, 8-item progress and cancellation between chunks',
        () async {
          final paths = List.generate(17, (i) => p.join(dir.path, '$i.png'));
          final request = MediaImportRequest(
            sourcePaths: paths,
            thumbnailCacheDir: dir.path,
          );
          final progress = <(int, int)>[];
          final items = await client.importBatch(
            request,
            onProgress: (done, total) => progress.add((done, total)),
          );
          expect(progress, [(8, 17), (16, 17), (17, 17)]);
          expect(items.map((item) => item.sourcePath), paths);
          expect(items.every((item) => !item.ok), isTrue);
          final token = CancelToken();
          final partial = await client.importBatch(
            request,
            cancelToken: token,
            onProgress: (_, _) => token.cancel(),
          );
          expect(partial, hasLength(8));
          expect(
            await client.importBatch(request, cancelToken: token),
            isEmpty,
          );
        },
      );
    },
    skip: (built || requireNative)
        ? false
        : 'Build native/media_core in debug or release to run native FFI tests.',
  );
}

const _edgePng =
    'iVBORw0KGgoAAAANSUhEUgAAAGAAAABACAAAAADAXy3SAAAAYElEQVR4AWNAAARAAASAgf8IgAAIgABQwMSAAAiAAAiAAAiAAAiAAGAwasGoBaMWjFowasGoBaMWjFowasGoBaMWjFowasGoBaMWjFowasGoBaMWjFowasGoBaMWUNsCAD0YME+gOmQvAAAAAElFTkSuQmCC';
