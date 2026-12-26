import 'package:finepost_platforms/finepost_platforms.dart';
import 'package:test/test.dart';

import 'recording_exporter.dart';

final class _LegacyExportFailure implements WatermarkUnavailableException {}

void main() {
  const mark = WatermarkConfig(
    mode: WatermarkMode.text,
    text: 'FP',
    applyToTelegramOriginals: true,
  );
  final keep = MediaItem(
    id: 'keep',
    sourcePath: 'missing/keep.jpg',
    fileName: 'keep.jpg',
    artAssetPath: 'keep.jpg',
  );
  final items = [
    keep.copyWith(
      id: 'skip',
      sourcePath: 'missing/skip.jpg',
      artAssetPath: 'skip.jpg',
      isCulled: true,
    ),
    keep,
  ];

  for (final (name, prepare)
      in <(String, Future<PreparedMediaBatch> Function(PublishMediaPreparer))>[
        (
          'Instagram',
          (p) => p.prepareForInstagram(
            items,
            cropMode: InstagramCropMode.original,
            stripGps: false,
            watermark: mark,
            cancelToken: CancelToken(),
          ),
        ),
        (
          'Pinterest',
          (p) => p.prepareForPinterest(
            items,
            stripGps: false,
            watermark: mark,
            cancelToken: CancelToken(),
          ),
        ),
        (
          'Telegram photos',
          (p) => p.prepareForTelegramPhotos(
            items,
            stripGps: false,
            watermark: mark,
            cancelToken: CancelToken(),
          ),
        ),
        (
          'Telegram originals',
          (p) => p.prepareForTelegramOriginals(
            items,
            stripGps: false,
            watermark: mark,
            cancelToken: CancelToken(),
          ),
        ),
      ]) {
    test('$name excludes culled sources before reading or exporting', () async {
      final core = RecordingExporter();
      final loaded = <String>[];
      final batch = await prepare(
        PublishMediaPreparer(
          mediaCore: core,
          demoAssetLoader: (path) async {
            loaded.add(path);
            return [0xff, 0xd8, 0xff];
          },
        ),
      );
      addTearDown(batch.cleanup);
      expect(loaded, ['keep.jpg']);
      expect(batch.files.single.media, keep);
      expect(core.requests.single.watermark, mark);
      expect(batch.files.single.filePath, core.requests.single.outputPath);
    });

    test(
      '$name maps missing native confirmation to watermark_unavailable',
      () async {
        final core = RecordingExporter(failure: _LegacyExportFailure());
        await expectLater(
          prepare(
            PublishMediaPreparer(
              mediaCore: core,
              demoAssetLoader: (_) async => [0xff, 0xd8, 0xff],
            ),
          ),
          throwsA(
            isA<MediaPreparationException>().having(
              (e) => e.code,
              'code',
              'watermark_unavailable',
            ),
          ),
        );
        expect(core.requests, hasLength(1));
      },
    );

    test('$name refuses raw JPEG fallback without watermark support', () async {
      final preparer = PublishMediaPreparer(
        demoAssetLoader: (_) async => [0xff, 0xd8, 0xff],
      );
      await expectLater(
        prepare(preparer),
        throwsA(
          isA<MediaPreparationException>().having(
            (e) => e.code,
            'code',
            'watermark_unavailable',
          ),
        ),
      );
    });
  }
}
