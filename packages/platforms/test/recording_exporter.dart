import 'dart:io';

import 'package:finepost_domain/finepost_domain.dart';

final class RecordingExporter implements MediaCoreClient {
  RecordingExporter({this.failure});

  final Exception? failure;
  final requests = <MediaExportRequest>[];

  @override
  bool get isNativeAvailable => true;

  @override
  Future<MediaExportResult> exportForPlatform(
    MediaExportRequest request,
  ) async {
    requests.add(request);
    if (failure case final error?) throw error;
    final file = await File(
      request.outputPath,
    ).writeAsString('export-${request.maxEdge}');
    return MediaExportResult(
      outputPath: file.path,
      fileSizeBytes: await file.length(),
      width: 10,
      height: 10,
      gpsStripped: request.stripGps,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class RecordingVideoExporter implements VideoMediaClient {
  final requests = <VideoTranscodeRequest>[];
  final posters = <String>[];
  bool failSize = false;
  bool failStrip = false;

  @override
  Future<VideoTranscodeResult> transcodeForPlatform(
    VideoTranscodeRequest request, {
    CancelToken? cancelToken,
  }) async {
    requests.add(request);
    final file = await File(request.outputPath).writeAsString('converted');
    if (failSize) {
      final handle = await file.open(mode: FileMode.write);
      await handle.truncate(PlatformRules.telegramMaxFileBytes + 1);
      await handle.close();
    }
    return VideoTranscodeResult(
      outputPath: file.path,
      width: 640,
      height: 360,
      durationMs: 4000,
      fileSizeBytes: 9,
      videoCodec: 'h264',
      audioCodec: 'aac',
      metadataStripped: request.stripMetadata && !failStrip,
    );
  }

  @override
  Future<String> extractPosterFrame(
    String sourcePath, {
    required String outputPath,
    required int timestampMs,
    int maxEdge = 1080,
    CancelToken? cancelToken,
  }) async {
    posters.add(outputPath);
    await File(outputPath).writeAsString('poster-$timestampMs-$maxEdge');
    return outputPath;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
