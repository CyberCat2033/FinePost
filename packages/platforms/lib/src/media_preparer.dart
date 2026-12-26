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
  });

  final MediaItem media;
  final String filePath;
  final String fileName;
  final int fileSizeBytes;
  final int width;
  final int height;
  final bool gpsStripped;
  final String contentType;
}

final class PreparedMediaBatch {
  PreparedMediaBatch({
    required List<PreparedMediaFile> files,
    Directory? tempDir,
  }) : files = List.unmodifiable(files),
       _tempDir = tempDir;

  final List<PreparedMediaFile> files;
  final Directory? _tempDir;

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
  const PublishMediaPreparer({this.mediaCore, this.demoAssetLoader});

  final MediaCoreClient? mediaCore;
  final Future<List<int>?> Function(String assetPath)? demoAssetLoader;

  Future<PreparedMediaBatch> prepareForInstagram(
    List<MediaItem> items, {
    required InstagramCropMode cropMode,
    required bool stripGps,
    required CancelToken cancelToken,
  }) => _exportBatch(
    items,
    cropMode: MediaExportCropMode.fromInstagramCropMode(cropMode),
    stripGps: stripGps,
    maxEdge: 1440,
    jpegQuality: 90,
    cancelToken: cancelToken,
    requireExportWhenCropChanges: cropMode != InstagramCropMode.original,
    requireJpeg: true,
  );

  Future<PreparedMediaBatch> prepareForTelegramPhotos(
    List<MediaItem> items, {
    required bool stripGps,
    required CancelToken cancelToken,
  }) => _exportBatch(
    items,
    cropMode: MediaExportCropMode.original,
    stripGps: stripGps,
    maxEdge: 2560,
    jpegQuality: 90,
    cancelToken: cancelToken,
    requireExportWhenCropChanges: false,
    requireJpeg: false,
  );

  Future<PreparedMediaBatch> prepareForPinterest(
    List<MediaItem> items, {
    required bool stripGps,
    required CancelToken cancelToken,
  }) => _exportBatch(
    items,
    cropMode: MediaExportCropMode.original,
    stripGps: stripGps,
    maxEdge: 2048,
    jpegQuality: 90,
    cancelToken: cancelToken,
    requireExportWhenCropChanges: false,
    requireJpeg: true,
  );

  /// Prepares original files for Telegram discussion-group comments.
  ///
  /// When [stripGps] is false, or the probed photo has no GPS tags, the raw
  /// source file is sent without recompression. When [stripGps] is true and the
  /// photo contains GPS metadata, a full-resolution GPS-stripped JPEG is
  /// exported through `mediaCore` so GPS coordinates are never leaked.
  Future<PreparedMediaBatch> prepareForTelegramOriginals(
    List<MediaItem> items, {
    required bool stripGps,
    required CancelToken cancelToken,
  }) async {
    Directory? tempDir;
    final prepared = <PreparedMediaFile>[];
    try {
      for (var i = 0; i < items.length; i++) {
        _checkCancelled(cancelToken);
        final item = items[i];
        final resolved = await _resolveSourceFile(
          item,
          ensureTempDir: () async =>
              tempDir ??= await Directory.systemTemp.createTemp('fp_tg_orig_'),
          index: i,
        );
        // When GPS stripping is enabled, never trust stale import-time EXIF
        // metadata — always re-export through the native core to guarantee
        // outgoing bytes have zero GPS/XMP location tags.
        if (!stripGps) {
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
          throw const MediaPreparationException(
            'gps_strip_unavailable',
            'Native media core is required to strip GPS from originals',
          );
        }
        final dir = tempDir ??= await Directory.systemTemp.createTemp(
          'fp_tg_orig_',
        );
        final stem = p.basenameWithoutExtension(item.fileName);
        final outName = '${stem}_nogps.jpg';
        final outPath = p.join(dir.path, '${i}_$outName');
        final maxEdge = math.max(math.max(item.width, item.height), 4096);
        final exported = await core.exportForPlatform(
          MediaExportRequest(
            sourcePath: resolved,
            outputPath: outPath,
            cropMode: MediaExportCropMode.original,
            stripGps: true,
            maxEdge: maxEdge,
            jpegQuality: 95,
          ),
        );
        if (!exported.gpsStripped) {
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
    required MediaExportCropMode cropMode,
    required bool stripGps,
    required int maxEdge,
    required int jpegQuality,
    required CancelToken cancelToken,
    required bool requireExportWhenCropChanges,
    required bool requireJpeg,
  }) async {
    Directory? tempDir;
    final prepared = <PreparedMediaFile>[];
    final core = mediaCore;
    try {
      for (var i = 0; i < items.length; i++) {
        _checkCancelled(cancelToken);
        final item = items[i];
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
          final exported = await core.exportForPlatform(
            MediaExportRequest(
              sourcePath: sourcePath,
              outputPath: outPath,
              cropMode: cropMode,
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
