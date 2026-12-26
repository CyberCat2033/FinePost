import 'dart:convert';

import 'package:finepost_domain/finepost_domain.dart';
import 'package:finepost_media_core/src/protocol.dart';
import 'package:test/test.dart';

void main() {
  test('sharpness accepts integer, fractional and absent probe scores', () {
    const item = {'source_path': 'a.png', 'file_name': 'a.png'};
    expect(probeResult(item).sharpnessScore, isNull);
    for (final score in [null, 0, 42.75]) {
      expect(
        probeResult({...item, 'sharpness_score': score}).sharpnessScore,
        score?.toDouble(),
      );
    }
  });

  test('exports native watermark fields without Telegram policy', () {
    for (final (mark, mode, anchor) in [
      (const WatermarkConfig.off(), 'off', 'bottom_right'),
      (
        const WatermarkConfig(
          mode: WatermarkMode.text,
          text: '© Свет',
          anchor: WatermarkAnchor.topCenter,
          opacity: .8,
          scale: .3,
          marginRatio: .1,
          applyToTelegramOriginals: true,
        ),
        'text',
        'top_center',
      ),
      (
        const WatermarkConfig(
          mode: WatermarkMode.png,
          logoPath: '/лого.png',
          anchor: WatermarkAnchor.centerLeft,
        ),
        'png',
        'center_left',
      ),
    ]) {
      final payload = exportJson(
        MediaExportRequest(sourcePath: 'a', outputPath: 'b', watermark: mark),
      );
      expect(payload['watermark'], {
        'mode': mode,
        'text': mark.text,
        'logo_path': mark.logoPath,
        'anchor': anchor,
        'opacity': mark.opacity,
        'scale': mark.scale,
        'margin_ratio': mark.marginRatio,
      });
    }
  });

  test('batch sends only selected paths and preserves Unicode and nulls', () {
    final request = MediaImportRequest(
      sourcePaths: ['a.png', '/путь/"1".jpg'],
      thumbnailCacheDir: '/cache',
    );
    final batch = importJson(request, request.sourcePaths.sublist(1));
    expect(jsonDecode(jsonEncode(batch)), {
      'source_paths': ['/путь/"1".jpg'],
      'thumbnail_cache_dir': '/cache',
      'thumbnail_max_edge': 480,
      'siglip_model_path': null,
    });
  });

  test('all export modes use the native spelling and preserve options', () {
    expect(MediaExportCropMode.values.map(cropName), [
      'original',
      'crop_4_5',
      'crop_1_1',
      'crop_1_91_1',
      'fit_white',
      'fit_blur',
    ]);
    const request = MediaExportRequest(
      sourcePath: 'a',
      outputPath: 'b',
      cropMode: MediaExportCropMode.crop191x1,
    );
    expect(exportJson(request), {
      'source_path': 'a',
      'output_path': 'b',
      'crop_mode': 'crop_1_91_1',
      'strip_gps': true,
      'max_edge': 1440,
      'jpeg_quality': 90,
    });
  });

  test(
    'decodes metadata, integer and floating-point values and per-file errors',
    () {
      final data = responseData('''{"ok":true,"data":{"items":[
      {"source_path":"/a.jpg","file_name":"a.jpg","file_size_bytes":123,
       "width":24,"height":16,"captured_at_ms":1700000000123,
       "exif":{"camera_model":"X","lens_model":"Y","focal_length_mm":35,
               "aperture":1.4,"iso":200,"has_gps":true},
       "sha256":"digest","phash":"0123456789abcdef","thumbnail_path":"t.jpg",
       "embedding":[1,0.25],"embedding_model":"siglip","dominant_color_hex":"#123456","error":null},
      {"source_path":"/b.png","file_name":"b.png","error":"unreadable"}]}}''');
      final items = (data['items'] as List<Object?>)
          .cast<Json>()
          .map(probeResult)
          .toList();
      final a = items.first;
      expect(a.ok, isTrue);
      expect(
        [a.sourcePath, a.fileName, a.fileSizeBytes, a.width, a.height],
        ['/a.jpg', 'a.jpg', 123, 24, 16],
      );
      expect(a.capturedAt?.millisecondsSinceEpoch, 1700000000123);
      expect(
        a.exif,
        const ExifSummary(
          cameraModel: 'X',
          lensModel: 'Y',
          focalLengthMm: 35,
          aperture: 1.4,
          iso: 200,
          hasGps: true,
        ),
      );
      expect(a.sha256, 'digest');
      expect(a.pHash, '0123456789abcdef');
      expect(a.thumbnailPath, 't.jpg');
      expect(a.embedding, [1.0, 0.25]);
      expect(a.embeddingModel, 'siglip');
      expect(a.dominantColorHex, '#123456');
      expect(items.last.ok, isFalse);
      expect(items.last.error, 'unreadable');
      expect(items.last.embedding, isNull);
      expect(items.last.capturedAt, isNull);
      expect(items.last.exif.hasGps, isFalse);
    },
  );

  test('enabled exports require explicit native watermark confirmation', () {
    final legacy = responseData('''{"ok":true,"data":{"output_path":"out.jpg",
      "width":10,"height":15,"file_size_bytes":120,"gps_stripped":true}}''');
    const request = MediaExportRequest(
      sourcePath: 'a',
      outputPath: 'out.jpg',
      watermark: WatermarkConfig(mode: WatermarkMode.text, text: 'FP'),
    );
    for (final data in [
      legacy,
      {...legacy, 'watermark_applied': false},
      {...legacy, 'watermark_applied': 'true'},
    ]) {
      expect(
        () => exportResult(data, request: request),
        throwsA(
          allOf(
            isA<MediaCoreException>(),
            isA<WatermarkUnavailableException>(),
          ),
        ),
      );
    }
    expect(
      exportResult({
        ...legacy,
        'watermark_applied': true,
      }, request: request).width,
      10,
    );
    expect(
      exportResult(
        legacy,
        request: const MediaExportRequest(
          sourcePath: 'a',
          outputPath: 'out.jpg',
          watermark: WatermarkConfig.off(),
        ),
      ).width,
      10,
    );
  });

  test('decodes crop, export and top-level failure', () {
    final rect = cropRect({'x': 5, 'y': 6, 'width': 7, 'height': 8});
    expect([rect.x, rect.y, rect.width, rect.height], [5, 6, 7, 8]);
    final result = exportResult(
      {
        'output_path': 'out.jpg',
        'width': 10,
        'height': 15,
        'file_size_bytes': 120,
        'gps_stripped': true,
      },
      request: const MediaExportRequest(sourcePath: 'a', outputPath: 'out.jpg'),
    );
    expect(
      [
        result.outputPath,
        result.width,
        result.height,
        result.fileSizeBytes,
        result.gpsStripped,
      ],
      ['out.jpg', 10, 15, 120, true],
    );
    expect(
      () => responseData('{"ok":false,"error":"decode failed"}'),
      throwsA(
        isA<MediaCoreException>().having(
          (e) => e.message,
          'message',
          'decode failed',
        ),
      ),
    );
  });
}
