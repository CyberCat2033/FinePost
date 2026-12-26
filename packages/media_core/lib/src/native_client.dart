import 'dart:io';
import 'dart:math';

import 'package:finepost_domain/finepost_domain.dart';
import 'package:path/path.dart' as p;

import 'bindings.dart';
import 'protocol.dart';
import 'siglip_model_manager.dart';

Iterable<String> _libraries(String? explicit) sync* {
  if (explicit != null) {
    yield explicit;
    return;
  }
  final override = Platform.environment['FINEPOST_MEDIA_CORE_LIB'];
  if (override != null && override.isNotEmpty) yield override;
  final names = Platform.isWindows
      ? ['finepost_media_core.dll', 'libfinepost_media_core.dll']
      : [
          Platform.isMacOS
              ? 'libfinepost_media_core.dylib'
              : 'libfinepost_media_core.so',
        ];
  final bin = p.dirname(Platform.resolvedExecutable);
  for (final name in names) {
    if (Platform.isMacOS) {
      yield p.normalize(p.join(bin, '..', 'Frameworks', name));
    }
    yield p.join(bin, 'lib', name);
    yield p.join(bin, name);
    var dir = Directory.current;
    while (true) {
      for (final profile in ['release', 'debug']) {
        yield p.join(dir.path, 'native', 'media_core', 'target', profile, name);
      }
      if (dir.parent.path == dir.path) break;
      dir = dir.parent;
    }
  }
}

final class NativeMediaCoreClient implements MediaCoreClient {
  NativeMediaCoreClient._(this._path, this.engineVersion, this._models);

  factory NativeMediaCoreClient.open({
    String? libraryPath,
    String? modelCacheDir,
    String? siglipDownloadUrl,
    String? siglipModelId,
    String? siglipExpectedSha256,
  }) {
    final models = SiglipModelManager(
      cacheDir: modelCacheDir,
      downloadUrl: siglipDownloadUrl,
      modelId: siglipModelId,
      expectedSha256: siglipExpectedSha256,
    );
    for (final candidate in _libraries(libraryPath)) {
      final path = p.absolute(candidate);
      if (!File(path).existsSync()) continue;
      try {
        return NativeMediaCoreClient._(path, openLibrary(path), models);
      } on ArgumentError {
        continue; // Missing symbol or incompatible library.
      } on MediaCoreException {
        continue;
      }
    }
    return NativeMediaCoreClient._(null, 'unavailable', models);
  }

  final String? _path;
  final SiglipModelManager _models;
  @override
  final String engineVersion;
  @override
  bool get isNativeAvailable => _path != null;
  String get _library => _path ?? (throw const MediaCoreUnavailableException());

  @override
  Future<List<MediaProbeResult>> importBatch(
    MediaImportRequest request, {
    CancelToken? cancelToken,
    void Function(int done, int total)? onProgress,
  }) async {
    final path = _library;
    final paths = request.sourcePaths;
    final results = <MediaProbeResult>[];
    for (var start = 0; start < paths.length; start += 8) {
      if (cancelToken?.isCancelled ?? false) break;
      final end = min(start + 8, paths.length);
      final data = await callJson(
        path,
        'fp_probe_and_import_batch',
        importJson(request, paths.sublist(start, end)),
      );
      final items = data['items'] as List<Object?>;
      results.addAll(items.cast<Json>().map(probeResult));
      onProgress?.call(end, paths.length);
    }
    return results;
  }

  @override
  Future<List<double>?> computeEmbedding(
    String sourcePath, {
    String? siglipModelPath,
  }) async => embedding(
    await callJson(_library, 'fp_compute_embedding', {
      'source_path': sourcePath,
      'siglip_model_path': siglipModelPath,
    }),
  );

  @override
  Future<List<int>> prepareVlmImage(
    String sourcePath, {
    int maxEdge = 768,
    int jpegQuality = 82,
  }) async => prepareImage(_library, {
    'source_path': sourcePath,
    'max_edge': min(maxEdge, 768),
    'jpeg_quality': jpegQuality,
  });

  @override
  Future<MediaExportResult> exportForPlatform(
    MediaExportRequest request,
  ) async => exportResult(
    await callJson(_library, 'fp_export_for_platform', exportJson(request)),
    request: request,
  );

  Future<CropRect> computeCropRect({
    required int width,
    required int height,
    required MediaExportCropMode cropMode,
  }) async => cropRect(
    await callJson(_library, 'fp_compute_crop_rect', {
      'width': width,
      'height': height,
      'crop_mode': cropName(cropMode),
    }),
  );

  @override
  Future<SiglipModelStatus> getSiglipStatus() => _models.status();

  @override
  Future<SiglipModelStatus> downloadSiglipModel({
    CancelToken? cancelToken,
    void Function(int downloaded, int? total)? onProgress,
  }) => _models.download(cancelToken: cancelToken, onProgress: onProgress);

  @override
  void dispose() => _models.dispose();
}
