import 'dart:convert';

import 'package:finepost_domain/finepost_domain.dart';

class MediaCoreException implements Exception {
  const MediaCoreException(this.message);
  final String message;

  @override
  String toString() => message;
}

final class _UnconfirmedWatermark extends MediaCoreException
    implements WatermarkUnavailableException {
  const _UnconfirmedWatermark()
    : super('Native media core did not confirm watermark application.');
}

final class MediaCoreUnavailableException extends MediaCoreException {
  const MediaCoreUnavailableException()
    : super('Native media core is unavailable.');
}

typedef Json = Map<String, Object?>;

Json responseData(String response) {
  final result = jsonDecode(response) as Json;
  if (result['ok'] != true) {
    throw MediaCoreException(
      result['error'] as String? ?? 'Media processing failed.',
    );
  }
  return result['data'] as Json;
}

String cropName(MediaExportCropMode mode) => switch (mode) {
  MediaExportCropMode.original => 'original',
  MediaExportCropMode.crop4x5 => 'crop_4_5',
  MediaExportCropMode.crop1x1 => 'crop_1_1',
  MediaExportCropMode.crop191x1 => 'crop_1_91_1',
  MediaExportCropMode.fitWhite => 'fit_white',
  MediaExportCropMode.fitBlur => 'fit_blur',
};

Json importJson(MediaImportRequest request, List<String> paths) => {
  'source_paths': paths,
  'thumbnail_cache_dir': request.thumbnailCacheDir,
  'thumbnail_max_edge': request.thumbnailMaxEdge,
  'siglip_model_path': request.siglipModelPath,
};

List<double>? embedding(Json data) => (data['embedding'] as List<Object?>?)
    ?.map((value) => (value as num).toDouble())
    .toList();

MediaProbeResult probeResult(Json item) {
  final exif = item['exif'] as Json?;
  final captured = item['captured_at_ms'] as int?;
  return MediaProbeResult(
    sourcePath: item['source_path'] as String,
    fileName: item['file_name'] as String,
    fileSizeBytes: item['file_size_bytes'] as int? ?? 0,
    width: item['width'] as int? ?? 0,
    height: item['height'] as int? ?? 0,
    capturedAt: captured == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(captured),
    exif: ExifSummary(
      cameraModel: exif?['camera_model'] as String?,
      lensModel: exif?['lens_model'] as String?,
      focalLengthMm: (exif?['focal_length_mm'] as num?)?.toDouble(),
      aperture: (exif?['aperture'] as num?)?.toDouble(),
      iso: exif?['iso'] as int?,
      hasGps: exif?['has_gps'] as bool? ?? false,
    ),
    sha256: item['sha256'] as String?,
    pHash: item['phash'] as String?,
    sharpnessScore: (item['sharpness_score'] as num?)?.toDouble(),
    thumbnailPath: item['thumbnail_path'] as String?,
    embedding: embedding(item),
    embeddingModel: item['embedding_model'] as String?,
    dominantColorHex: item['dominant_color_hex'] as String?,
    error: item['error'] as String?,
  );
}

Json exportJson(MediaExportRequest request) => {
  'source_path': request.sourcePath,
  'output_path': request.outputPath,
  'crop_mode': cropName(request.cropMode),
  'strip_gps': request.stripGps,
  'max_edge': request.maxEdge,
  'jpeg_quality': request.jpegQuality,
  if (request.watermark case final mark?)
    'watermark': {
      'mode': mark.mode.wireName,
      'text': mark.text,
      'logo_path': mark.logoPath,
      'anchor': mark.anchor.wireName,
      'opacity': mark.opacity,
      'scale': mark.scale,
      'margin_ratio': mark.marginRatio,
    },
};

MediaExportResult exportResult(
  Json data, {
  required MediaExportRequest request,
}) {
  if (request.watermark?.isEnabled == true &&
      data['watermark_applied'] != true) {
    throw const _UnconfirmedWatermark();
  }
  return MediaExportResult(
    outputPath: data['output_path'] as String,
    width: data['width'] as int,
    height: data['height'] as int,
    fileSizeBytes: data['file_size_bytes'] as int,
    gpsStripped: data['gps_stripped'] as bool,
  );
}

CropRect cropRect(Json data) => CropRect(
  x: data['x'] as int,
  y: data['y'] as int,
  width: data['width'] as int,
  height: data['height'] as int,
);
