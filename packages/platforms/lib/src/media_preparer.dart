import 'dart:io';
import 'dart:math' as math;

import 'package:finepost_domain/finepost_domain.dart';
import 'package:path/path.dart' as p;

final class MediaPreparationException implements Exception {
  const MediaPreparationException(this.code, this.messageSafe);

  final String code;
  final String messageSafe;

  @override
  String toString() => 'MediaPreparationException($code: $messageSafe)';
}

final class PreparedMediaFile {
  const PreparedMediaFile({
    required this.media,
    required this.filePath,
    required this.fileName,
    required this.fileSizeBytes,
    required this.width,
    required this.height,
    required this.gpsStripped,
    required this.contentType,
    this.posterPath,
    this.durationMs,
  });

  final MediaItem media;
  final String filePath;
  final String fileName;
  final int fileSizeBytes;
  final int width;
  final int height;
  final bool gpsStripped;
  final String contentType;
  final String? posterPath;
  final int? durationMs;
}

final class PreparedMediaBatch {
  PreparedMediaBatch({
    required List<PreparedMediaFile> files,
    Directory? tempDir,
  }) : files = List.unmodifiable(files),
       _tempDir = tempDir;

  final List<PreparedMediaFile> files;
  final Directory? _tempDir;

  Future<void> dispose() => cleanup();

  Future<void> cleanup() async {
    final dir = _tempDir;
    if (dir == null) return;
    try {
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {
      // Best-effort cleanup of run-scoped temporary export files.
    }
  }
}

/// Prepares local photos for Telegram, Instagram, and Pinterest using the CPU
/// Rust `MediaCoreClient` while enforcing GPS-stripping privacy guarantees.
final class PublishMediaPreparer {
  const PublishMediaPreparer({
    this.mediaCore,
    this.videoMediaClient,
    this.videoExportSettingsProvider,
    this.demoAssetLoader,
  });

  final VideoMediaClient? videoMediaClient;
  final VideoExportSettings Function()? videoExportSettingsProvider;

  final MediaCoreClient? mediaCore;
  final Future<List<int>?> Function(String assetPath)? demoAssetLoader;

  static const _watermarkUnavailable = MediaPreparationException(
    'watermark_unavailable',
    'Native media core is required to apply a watermark',
  );

  Future<MediaExportResult> _export(
    MediaCoreClient core,
    MediaExportRequest request,
  ) async {
    try {
      return await core.exportForPlatform(request);
    } on WatermarkUnavailableException {
      throw _watermarkUnavailable;
    }
  }

  /// Also used before preparation of separate Telegram originals.
  Future<void> validateWatermark(WatermarkConfig? watermark) async {
    if (watermark == null || !watermark.isEnabled) return;
    if (watermark.validate() != null) {
      throw const MediaPreparationException(
        'watermark_invalid',
        'Check the watermark settings',
      );
    }
    if (watermark.mode == WatermarkMode.png &&
        !await File(watermark.logoPath!).exists()) {
      throw const MediaPreparationException(
        'watermark_invalid',
        'Watermark logo is missing or unreadable',
      );
    }
    if (mediaCore?.isNativeAvailable != true) {
      throw _watermarkUnavailable;
    }
  }

  Future<PreparedMediaBatch> prepareVideoForTelegram(
    MediaItem item, {
    required bool stripGps,
    required CancelToken cancelToken,
  }) => prepareForTelegramPhotos(
    [item],
    stripGps: stripGps,
    cancelToken: cancelToken,
  );

  Future<PreparedMediaBatch> prepareVideoForInstagramReels(
    MediaItem item, {
    required bool stripGps,
    required CancelToken cancelToken,
  }) => _singleVideo(item, PlatformKind.instagram, stripGps, cancelToken);

  Future<PreparedMediaBatch> prepareVideoForPinterest(
    MediaItem item, {
    required bool stripGps,
    required CancelToken cancelToken,
  }) => _singleVideo(item, PlatformKind.pinterest, stripGps, cancelToken);

  Future<PreparedMediaBatch> _singleVideo(
    MediaItem item,
    PlatformKind platform,
    bool stripGps,
    CancelToken token,
  ) async {
    Directory? dir;
    try {
      final file = await _video(
        item,
        platform,
        stripGps,
        token,
        0,
        () async => dir ??= await Directory.systemTemp.createTemp('fp_video_'),
      );
      return PreparedMediaBatch(files: [file], tempDir: dir);
    } catch (_) {
      await PreparedMediaBatch(files: const [], tempDir: dir).dispose();
      rethrow;
    }
  }

  static const _tooLarge = MediaPreparationException(
    'telegram_video_too_large',
    'Telegram videos must be 50 MiB or smaller',
  );

  static const invalidVideoMetadata = MediaPreparationException(
    'video_metadata_invalid',
    'Video metadata or duration is unavailable',
  );

  Future<PreparedMediaFile> _video(
    MediaItem item,
    PlatformKind platform,
    bool stripGps,
    CancelToken token,
    int index,
    Future<Directory> Function() temp,
  ) async {
    _checkCancelled(token);
    final meta = item.video;
    if (!item.isVideo || meta == null || meta.durationMs <= 0) {
      throw invalidVideoMetadata;
    }
    final settings =
        videoExportSettingsProvider?.call() ?? const VideoExportSettings();
    // Either privacy request is sufficient. Import-time tags may be stale.
    final stripMetadata = stripGps || settings.stripMetadata;
    final telegram = platform == PlatformKind.telegram;
    const limit = PlatformRules.telegramMaxFileBytes;
    final source = File(item.sourcePath);
    if (telegram &&
        item.fileSizeBytes > limit &&
        !settings.autoTranscodeTelegramOver50Mb) {
      throw _tooLarge;
    }
    if (!await source.exists()) {
      throw const MediaPreparationException(
        'source_missing',
        'Source video not found',
      );
    }
    var bytes = await source.length();
    final oversized = telegram && math.max(item.fileSizeBytes, bytes) > limit;
    if (oversized && !settings.autoTranscodeTelegramOver50Mb) throw _tooLarge;
    if (bytes == 0) {
      throw const MediaPreparationException(
        'invalid_video',
        'Empty video source',
      );
    }
    var width = meta.effectiveWidth(item.width, item.height);
    var height = meta.effectiveHeight(item.width, item.height);
    var duration = meta.durationMs;
    var path = source.path;
    var metadataStripped = false;
    final client = videoMediaClient;
    final convert =
        oversized ||
        stripMetadata ||
        meta.rotationDegrees != 0 ||
        !path.toLowerCase().endsWith('.mp4') ||
        meta.videoCodec != 'h264' ||
        (meta.hasAudio && meta.audioCodec != 'aac') ||
        width > settings.maxExportWidth ||
        height > settings.maxExportHeight ||
        width.isOdd ||
        height.isOdd;
    if (convert) {
      if (client == null) {
        throw const MediaPreparationException(
          'video_encoder_unavailable',
          'FFmpeg is required for video export',
        );
      }
      path = p.join((await temp()).path, 'video_$index.mp4');
      final result = await client.transcodeForPlatform(
        VideoTranscodeRequest(
          sourcePath: source.path,
          outputPath: path,
          targetPlatform: platform,
          maxWidth: settings.maxExportWidth,
          maxHeight: settings.maxExportHeight,
          stripMetadata: stripMetadata,
          allowHardwareEncoding: settings.enableHardwareEncoding,
          targetMaxBytes: telegram && settings.autoTranscodeTelegramOver50Mb
              ? limit
              : null,
        ),
        cancelToken: token,
      );
      _checkCancelled(token);
      if (stripMetadata && !result.metadataStripped) {
        throw const MediaPreparationException(
          'gps_strip_failed',
          'Could not verify video metadata removal',
        );
      }
      if (result.outputPath != path ||
          result.durationMs <= 0 ||
          result.videoCodec != 'h264' ||
          (meta.hasAudio && result.audioCodec != 'aac')) {
        throw const MediaPreparationException(
          'invalid_video_export',
          'Incompatible video export',
        );
      }
      width = result.width;
      height = result.height;
      duration = result.durationMs;
      metadataStripped = result.metadataStripped;
      bytes = await File(path).length();
      if (bytes == 0) {
        throw const MediaPreparationException(
          'invalid_video_export',
          'Empty video export',
        );
      }
    }
    if (telegram && bytes > limit) throw _tooLarge;
    // Reels and video Pins accept a timestamp directly. Telegram requires a
    // freshly uploaded JPEG. Generate a missing Pinterest cover when needed.
    String? poster;
    if (client != null &&
        (telegram ||
            (platform == PlatformKind.pinterest &&
                (item.thumbnailPath?.trim().isEmpty ?? true)))) {
      final output = p.join((await temp()).path, 'cover_$index.jpg');
      try {
        await client.extractPosterFrame(
          path,
          outputPath: output,
          timestampMs: meta.coverTimestampMs,
          maxEdge: telegram ? 320 : 768,
          cancelToken: token,
        );
        final length = await File(output).length();
        if (length > 0 && (!telegram || length < 200 * 1024)) poster = output;
      } catch (_) {
        _checkCancelled(token);
        if (!telegram) {
          throw const MediaPreparationException(
            'video_cover_failed',
            'Could not prepare video cover',
          );
        }
      }
    }
    _checkCancelled(token);
    return PreparedMediaFile(
      media: item,
      filePath: path,
      fileName: '${p.basenameWithoutExtension(item.fileName)}.mp4',
      fileSizeBytes: bytes,
      width: width,
      height: height,
      gpsStripped: metadataStripped,
      contentType: 'video/mp4',
      posterPath: poster,
      durationMs: duration,
    );
  }

  Future<PreparedMediaBatch> prepareForInstagram(
    List<MediaItem> items, {
    WatermarkConfig? watermark,
    required InstagramCropMode cropMode,
    required bool stripGps,
    required CancelToken cancelToken,
  }) => _exportBatch(
    items,
    cropMode: MediaExportCropMode.fromInstagramCropMode(cropMode),
    watermark: watermark,
    stripGps: stripGps,
    maxEdge: 1440,
    jpegQuality: 90,
    cancelToken: cancelToken,
    requireExportWhenCropChanges: cropMode != InstagramCropMode.original,
    requireJpeg: true,
  );

  Future<PreparedMediaBatch> prepareForTelegramPhotos(
    List<MediaItem> items, {
    WatermarkConfig? watermark,
    required bool stripGps,
    required CancelToken cancelToken,
  }) => _exportBatch(
    items,
    cropMode: MediaExportCropMode.original,
    stripGps: stripGps,
    telegram: true,
    maxEdge: 2560,
    watermark: watermark,
    jpegQuality: 90,
    cancelToken: cancelToken,
    requireExportWhenCropChanges: false,
    requireJpeg: false,
  );

  Future<PreparedMediaBatch> prepareForPinterest(
    List<MediaItem> items, {
    WatermarkConfig? watermark,
    required bool stripGps,
    required CancelToken cancelToken,
  }) => _exportBatch(
    items,
    cropMode: MediaExportCropMode.original,
    stripGps: stripGps,
    maxEdge: 2048,
    watermark: watermark,
    jpegQuality: 90,
    cancelToken: cancelToken,
    requireExportWhenCropChanges: false,
    requireJpeg: true,
  );

  /// Prepares original files for Telegram discussion-group comments.
  ///
  /// Preserve source bytes unless GPS removal or an explicit watermark on
  /// originals requires a full-resolution export.
  Future<PreparedMediaBatch> prepareForTelegramOriginals(
    List<MediaItem> items, {
    WatermarkConfig? watermark,
    required bool stripGps,
    required CancelToken cancelToken,
  }) async {
    final active = activeMediaItems(items);
    final mark =
        watermark != null &&
            watermark.isEnabled &&
            watermark.applyToTelegramOriginals
        ? watermark
        : null;
    await validateWatermark(mark);
    Directory? tempDir;
    final prepared = <PreparedMediaFile>[];
    try {
      for (final (i, item) in active.indexed) {
        _checkCancelled(cancelToken);
        final resolved = await _resolveSourceFile(
          item,
          ensureTempDir: () async =>
              tempDir ??= await Directory.systemTemp.createTemp('fp_tg_orig_'),
          index: i,
        );
        // When GPS stripping is enabled, never trust stale import-time EXIF
        // metadata — always re-export through the native core to guarantee
        // outgoing bytes have zero GPS/XMP location tags.
        if (!stripGps && mark == null) {
          final size = await File(resolved).length();
          prepared.add(
            PreparedMediaFile(
              media: item,
              filePath: resolved,
              fileName: item.fileName,
              fileSizeBytes: size,
              width: item.width,
              height: item.height,
              gpsStripped: false,
              contentType: _mimeTypeForPath(item.fileName),
            ),
          );
          continue;
        }

        final core = mediaCore;
        if (core == null || !core.isNativeAvailable) {
          if (mark != null) throw _watermarkUnavailable;
          throw const MediaPreparationException(
            'gps_strip_unavailable',
            'Native media core is required to strip GPS from originals',
          );
        }
        final dir = tempDir ??= await Directory.systemTemp.createTemp(
          'fp_tg_orig_',
        );
        final stem = p.basenameWithoutExtension(item.fileName);
        final outName = stripGps
            ? '${stem}_nogps.jpg'
            : '${stem}_watermarked.jpg';
        final outPath = p.join(dir.path, '${i}_$outName');
        final maxEdge = math.max(math.max(item.width, item.height), 4096);
        final exported = await _export(
          core,
          MediaExportRequest(
            sourcePath: resolved,
            outputPath: outPath,
            cropMode: MediaExportCropMode.original,
            stripGps: stripGps,
            watermark: mark,
            maxEdge: maxEdge,
            jpegQuality: 95,
          ),
        );
        if (stripGps && !exported.gpsStripped) {
          throw const MediaPreparationException(
            'gps_strip_failed',
            'Could not verify GPS metadata removal',
          );
        }
        prepared.add(
          PreparedMediaFile(
            media: item,
            filePath: exported.outputPath,
            fileName: outName,
            fileSizeBytes: exported.fileSizeBytes,
            width: exported.width,
            height: exported.height,
            gpsStripped: exported.gpsStripped,
            contentType: 'image/jpeg',
          ),
        );
      }
      return PreparedMediaBatch(files: prepared, tempDir: tempDir);
    } catch (_) {
      await PreparedMediaBatch(files: const [], tempDir: tempDir).cleanup();
      rethrow;
    }
  }

  Future<PreparedMediaBatch> _exportBatch(
    List<MediaItem> items, {
    required WatermarkConfig? watermark,
    required MediaExportCropMode cropMode,
    required bool stripGps,
    required int maxEdge,
    required int jpegQuality,
    required CancelToken cancelToken,
    required bool requireExportWhenCropChanges,
    required bool requireJpeg,
    bool telegram = false,
  }) async {
    final active = activeMediaItems(items);
    final mark = watermark?.isEnabled == true ? watermark : null;
    if (active.any((item) => !item.isVideo)) await validateWatermark(mark);
    Directory? tempDir;
    final prepared = <PreparedMediaFile>[];
    final core = mediaCore;
    try {
      for (final (i, item) in active.indexed) {
        _checkCancelled(cancelToken);
        if (telegram && item.isVideo) {
          prepared.add(
            await _video(
              item,
              PlatformKind.telegram,
              stripGps,
              cancelToken,
              i,
              () async =>
                  tempDir ??= await Directory.systemTemp.createTemp('fp_pub_'),
            ),
          );
          continue;
        }
        final sourcePath = await _resolveSourceFile(
          item,
          ensureTempDir: () async =>
              tempDir ??= await Directory.systemTemp.createTemp('fp_pub_'),
          index: i,
        );

        if (core != null && core.isNativeAvailable) {
          final dir = tempDir ??= await Directory.systemTemp.createTemp(
            'fp_pub_',
          );
          final outName = '${p.basenameWithoutExtension(item.fileName)}.jpg';
          final outPath = p.join(dir.path, '${i}_$outName');
          final exported = await _export(
            core,
            MediaExportRequest(
              sourcePath: sourcePath,
              outputPath: outPath,
              cropMode: cropMode,
              watermark: mark,
              stripGps: stripGps,
              maxEdge: maxEdge,
              jpegQuality: jpegQuality,
            ),
          );
          if (stripGps && !exported.gpsStripped) {
            throw const MediaPreparationException(
              'gps_strip_failed',
              'Could not verify GPS metadata removal',
            );
          }
          prepared.add(
            PreparedMediaFile(
              media: item,
              filePath: exported.outputPath,
              fileName: outName,
              fileSizeBytes: exported.fileSizeBytes,
              width: exported.width,
              height: exported.height,
              gpsStripped: exported.gpsStripped,
              contentType: 'image/jpeg',
            ),
          );
          continue;
        }

        if (mark != null) throw _watermarkUnavailable;
        if (stripGps) {
          throw const MediaPreparationException(
            'gps_strip_unavailable',
            'Native media core is required to strip GPS metadata safely',
          );
        }
        if (requireExportWhenCropChanges) {
          throw const MediaPreparationException(
            'media_core_unavailable',
            'Native media core is required to apply Instagram crop or framing',
          );
        }
        final file = File(sourcePath);
        if (requireJpeg && !await _hasJpegMagicBytes(file)) {
          throw const MediaPreparationException(
            'media_core_unavailable',
            'Native media core is required to convert non-JPEG images',
          );
        }
        final size = await file.length();
        prepared.add(
          PreparedMediaFile(
            media: item,
            filePath: sourcePath,
            fileName: item.fileName,
            fileSizeBytes: size,
            width: item.width,
            height: item.height,
            gpsStripped: false,
            contentType: _mimeTypeForPath(item.fileName),
          ),
        );
      }
      return PreparedMediaBatch(files: prepared, tempDir: tempDir);
    } catch (_) {
      await PreparedMediaBatch(files: const [], tempDir: tempDir).cleanup();
      rethrow;
    }
  }

  Future<String> _resolveSourceFile(
    MediaItem item, {
    required Future<Directory> Function() ensureTempDir,
    required int index,
  }) async {
    final direct = File(item.sourcePath);
    if (await direct.exists()) return direct.path;

    final assetPath = item.artAssetPath;
    final loader = demoAssetLoader;
    if (assetPath != null && loader != null) {
      final bytes = await loader(assetPath);
      if (bytes != null && bytes.isNotEmpty) {
        final dir = await ensureTempDir();
        final tempFile = File(
          p.join(dir.path, 'src_${index}_${p.basename(assetPath)}'),
        );
        await tempFile.writeAsBytes(bytes, flush: true);
        return tempFile.path;
      }
    }

    throw const MediaPreparationException(
      'source_missing',
      'A source photo could not be found on disk',
    );
  }

  static Future<bool> _hasJpegMagicBytes(File file) async {
    final raf = await file.open();
    try {
      final header = await raf.read(3);
      return header.length >= 2 && header[0] == 0xFF && header[1] == 0xD8;
    } finally {
      await raf.close();
    }
  }

  static void _checkCancelled(CancelToken cancelToken) {
    if (cancelToken.isCancelled) {
      throw const MediaPreparationException('cancelled', 'Publish cancelled');
    }
  }

  static String _mimeTypeForPath(String fileName) =>
      switch (p.extension(fileName).toLowerCase()) {
        '.jpg' || '.jpeg' => 'image/jpeg',
        '.png' => 'image/png',
        '.webp' => 'image/webp',
        _ => 'application/octet-stream',
      };
}
