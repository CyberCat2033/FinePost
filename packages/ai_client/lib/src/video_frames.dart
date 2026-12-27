import 'dart:io';

import 'package:finepost_domain/finepost_domain.dart';

/// Adapter-local context for calls through the plain VlmClient interface.
/// The weak association has the lifetime of the immutable request copy.
extension VlmVideoContext on VlmGenerationRequest {
  static final _context = Expando<({List<MediaItem> items, String? brief})>();

  List<MediaItem> get mediaItems => _context[this]?.items ?? const [];
  String? get hybridSceneBrief => _context[this]?.brief;

  VlmGenerationRequest withSceneBrief(String brief) =>
      _copyWithFrames(const [], mediaItems, brief: brief);

  VlmGenerationRequest withMediaItems(List<MediaItem> items) =>
      _copyWithFrames(images, items);

  VlmGenerationRequest _copyWithFrames(
    List<List<int>> frames,
    List<MediaItem> items, {
    String? brief,
  }) {
    final copy = VlmGenerationRequest(
      group: group,
      images: frames,
      localeCode: localeCode,
      platformLanguages: platformLanguages,
      exif: exif,
      boards: boards,
      target: target,
      targetPlatform: targetPlatform,
      totalMediaCount: totalMediaCount,
    );
    _context[copy] = (
      items: List<MediaItem>.unmodifiable(activeMediaItems(items)),
      brief: brief ?? hybridSceneBrief,
    );
    return copy;
  }
}

/// The cache contains CPU-generated JPEGs. Verify the size before attaching
/// cached bytes, including older, full-size thumbnails.
bool _fits(List<int> bytes) {
  if (bytes.length < 4 || bytes[0] != 255 || bytes[1] != 216) return false;
  int word(int i) => bytes[i] * 256 + bytes[i + 1];
  var i = 2;
  while (i + 9 < bytes.length && bytes[i] == 255) {
    final marker = bytes[i + 1];
    final length = word(i + 2);
    if (length < 2 || i + 2 + length > bytes.length) return false;
    if (marker == 0xc0 || marker == 0xc1 || marker == 0xc2) {
      final height = word(i + 5), width = word(i + 7);
      return length >= 8 &&
          width > 0 &&
          width <= 768 &&
          height > 0 &&
          height <= 768;
    }
    i += length + 2;
  }
  return false;
}

Future<VlmGenerationRequest> attachVideoFrames(
  VlmGenerationRequest request,
  List<MediaItem> videos,
  MediaCoreClient? core,
  bool Function() cancelled,
) async {
  if (videos.isEmpty) return request;
  void check() {
    if (cancelled()) {
      throw const VlmException(VlmErrorCode.cancelled, 'Generation cancelled');
    }
  }

  const cap = VlmFrameSelector.defaultMaxFrames;
  final paths = <String>[];
  for (final video in videos) {
    final frames = video.video?.keyframePaths ?? const <String>[];
    if (frames.isNotEmpty) {
      paths.addAll(frames);
    } else if (video.thumbnailPath case final poster?) {
      paths.add(poster);
    }
  }
  final images = <List<int>>[...request.images.take(cap - 1)];
  final count = (cap - images.length).clamp(0, paths.length);
  for (var i = 0; i < count; i++) {
    check();
    final index = count == 1
        ? paths.length ~/ 2
        : (i * (paths.length - 1) / (count - 1)).round();
    final path = paths[index];
    try {
      final file = File(path);
      var bytes = await file.length() <= 4 * 1024 * 1024
          ? await file.readAsBytes()
          : <int>[];
      if (!_fits(bytes) && core != null) {
        check();
        bytes = await core.prepareVlmImage(path, maxEdge: 768);
      }
      if (!_fits(bytes)) throw const FormatException();
      images.add(bytes);
    } catch (_) {
      check();
      throw VlmException(
        VlmErrorCode.imagePrepFailed,
        SecretSanitizer.redact('Could not prepare video frames'),
      );
    }
  }
  check();
  return request._copyWithFrames(images, videos);
}
