import 'dart:io';

import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';

/// Renders a [MediaItem] from local disk (thumbnail or full-res) with asset and
/// icon fallbacks so broken/missing files never crash Flutter.
class MediaThumbnailImage extends StatelessWidget {
  const MediaThumbnailImage({
    super.key,
    required this.media,
    required this.fit,
    this.preferFullRes = false,
    this.cacheWidth,
  });

  final MediaItem media;
  final BoxFit fit;
  final bool preferFullRes;
  final int? cacheWidth;

  @override
  Widget build(BuildContext context) {
    final resolvedFile = _resolveExistingFile();
    if (resolvedFile != null) {
      return Image.file(
        resolvedFile.file,
        fit: fit,
        cacheWidth: cacheWidth ?? resolvedFile.defaultCacheWidth,
        gaplessPlayback: true,
        errorBuilder: (context, _, _) => _placeholder(context),
      );
    }

    final assetPath = media.artAssetPath;
    if (assetPath != null && assetPath.isNotEmpty) {
      return Image.asset(
        assetPath,
        fit: fit,
        gaplessPlayback: true,
        errorBuilder: (context, _, _) => _placeholder(context),
      );
    }

    return _placeholder(context);
  }

  ({File file, int defaultCacheWidth})? _resolveExistingFile() {
    if (media.isVideo) {
      final poster = _existingFile(media.thumbnailPath);
      return poster == null ? null : (file: poster, defaultCacheWidth: 720);
    }
    final primary = preferFullRes ? media.sourcePath : media.thumbnailPath;
    final secondary = preferFullRes ? media.thumbnailPath : media.sourcePath;
    final primaryWidth = preferFullRes ? 1440 : 320;
    final secondaryWidth = preferFullRes ? 640 : 320;

    final first = _existingFile(primary);
    if (first != null) {
      return (file: first, defaultCacheWidth: primaryWidth);
    }
    final second = _existingFile(secondary);
    if (second != null) {
      return (file: second, defaultCacheWidth: secondaryWidth);
    }
    return null;
  }

  File? _existingFile(String? path) {
    if (path == null || path.isEmpty) return null;
    final file = File(path);
    return file.existsSync() ? file : null;
  }

  Widget _placeholder(BuildContext context) {
    return ColoredBox(
      color: context.colorScheme.surfaceContainerHigh,
      child: Center(
        child: Icon(
          media.isVideo ? Icons.videocam_outlined : Icons.photo_outlined,
          color: context.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
