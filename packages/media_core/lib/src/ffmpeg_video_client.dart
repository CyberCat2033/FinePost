import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:path/path.dart' as p;

import 'protocol.dart';

final class VideoInfo {
  const VideoInfo({
    required this.width,
    required this.height,
    required this.video,
    required this.visualDurationMs,
    required this.sizeBytes,
    required this.copyCompatible,
  });

  // Square-pixel display dimensions before applying the rotation matrix.
  final int width;
  final int height;
  final VideoMetadata video;
  final int visualDurationMs;
  final int? sizeBytes;
  final bool copyCompatible;

  int frameTime(int ms) {
    final frameMs = (1000 / (video.fps ?? 10)).ceil();
    return ms.clamp(0, math.max(0, visualDurationMs - frameMs));
  }

  bool canRemux(VideoTranscodeRequest request) =>
      request.stripMetadata &&
      copyCompatible &&
      p.extension(request.sourcePath).toLowerCase() == '.mp4' &&
      video.videoCodec == 'h264' &&
      (!video.hasAudio || (request.keepAudio && video.audioCodec == 'aac')) &&
      video.rotationDegrees == 0 &&
      width.isEven &&
      height.isEven &&
      width <= request.maxWidth &&
      height <= request.maxHeight &&
      (request.targetMaxBytes == null ||
          (sizeBytes != null && sizeBytes! <= request.targetMaxBytes!));
}

VideoInfo parseVideoInfo(Json data) {
  final streams = (data['streams'] as List).whereType<Json>();
  final track = streams.firstWhere(
    (s) =>
        s['codec_type'] == 'video' &&
        (s['disposition'] as Json?)?['attached_pic'] != 1,
  );
  final audio = streams.where((s) => s['codec_type'] == 'audio').firstOrNull;
  final format = data['format'] as Json? ?? {};
  double? number(Object? value) {
    final n = double.tryParse('$value');
    return n != null && n.isFinite ? n : null;
  }

  double? rate(Object? value, [String separator = '/']) {
    final parts = '$value'.split(separator);
    if (parts.length > 2) return null;
    final n = number(parts.first) ?? 0;
    final d = parts.length == 1 ? 1 : number(parts.last) ?? 0;
    return n > 0 && d > 0 && (n / d).isFinite ? n / d : null;
  }

  int? durationMs(Object? raw) {
    final seconds = number(raw);
    if (seconds == null || seconds <= 0) return null;
    return math.max(1, (seconds * 1000).round());
  }

  final streamMs = durationMs(track['duration']);
  final duration = durationMs(format['duration']) ?? streamMs;
  final sar = rate(track['sample_aspect_ratio'], ':') ?? 1.0;
  final width = ((track['width'] as int) * sar).round();
  final height = track['height'] as int;
  if (duration == null || width <= 0 || height <= 0) {
    throw const FormatException();
  }
  final side = (track['side_data_list'] as List? ?? []).whereType<Json>();
  final rotation =
      side.map((s) => number(s['rotation'])).nonNulls.firstOrNull ??
      number((track['tags'] as Json?)?['rotate']) ??
      0;
  final gps = [format, ...streams].any(
    (s) =>
        (s['tags'] as Json?)?.keys.any(
          (k) => RegExp(
            r'location|gps|latitude|longitude|iso6709|©xyz',
            caseSensitive: false,
          ).hasMatch(k),
        ) ??
        false,
  );
  return VideoInfo(
    width: width,
    height: height,
    // Audio can outlast the pictures. Keep the full playback duration for
    // publication limits and bitrate budgets, and seek only within the video.
    visualDurationMs: math.min(duration, streamMs ?? duration),
    sizeBytes: int.tryParse('${format['size']}'),
    copyCompatible:
        sar == 1 &&
        rotation == 0 &&
        track['pix_fmt'] == 'yuv420p' &&
        (format['format_name'] as String? ?? '').split(',').contains('mp4') &&
        (format['tags'] as Json?)?['major_brand'] != 'qt  ',
    video: VideoMetadata(
      durationMs: duration,
      videoCodec: track['codec_name'] as String?,
      hasAudio: audio != null,
      audioCodec: audio?['codec_name'] as String?,
      fps: rate(track['avg_frame_rate']) ?? rate(track['r_frame_rate']),
      bitrateBps: (number(format['bit_rate']) ?? number(track['bit_rate']))
          ?.round(),
      rotationDegrees: rotation.round(),
      hasGpsMetadata: gps,
    ),
  );
}

const _strip = [
  '-map_metadata',
  '-1',
  '-map_metadata:s',
  '-1',
  '-map_chapters',
  '-1',
];
const _cpu = ['-nostdin', '-v', 'error', '-y', '-hwaccel', 'none'];
const _encoders = {
  VideoHardwareEncoder.cpu: 'libx264',
  VideoHardwareEncoder.nvenc: 'h264_nvenc',
  VideoHardwareEncoder.vaapi: 'h264_vaapi',
};

List<String> _device(VideoHardwareEncoder encoder) => [
  if (encoder == VideoHardwareEncoder.vaapi) ...[
    '-init_hw_device',
    'vaapi=va',
    '-filter_hw_device',
    'va',
  ],
];

List<String> _encode(VideoHardwareEncoder encoder, String scale) => [
  '-vf',
  encoder == VideoHardwareEncoder.vaapi ? '$scale,format=nv12,hwupload' : scale,
  '-c:v',
  _encoders[encoder]!,
  if (encoder != VideoHardwareEncoder.vaapi) ...['-pix_fmt', 'yuv420p'],
];

List<String> frameArguments(
  String source,
  String output,
  int time,
  int edge,
) => [
  ..._cpu,
  '-protocol_whitelist',
  'file',
  '-ss',
  (time / 1000).toStringAsFixed(3),
  '-i',
  p.absolute(source),
  '-map',
  '0:V:0',
  '-frames:v',
  '1',
  '-an',
  ..._strip,
  '-vf',
  "scale='min($edge,iw)':'min($edge,ih)':force_original_aspect_ratio=decrease",
  '-q:v',
  '3',
  '-c:v',
  'mjpeg',
  '-f',
  'image2',
  '-update',
  '1',
  output,
];

List<String> transcodeArguments(
  VideoTranscodeRequest request,
  VideoInfo info,
  String output,
  VideoHardwareEncoder encoder,
) {
  final meta = info.video;
  final audio = request.keepAudio && meta.hasAudio;
  final input = [
    ..._cpu,
    '-protocol_whitelist',
    'file',
    '-i',
    p.absolute(request.sourcePath),
    '-map',
    '0:V:0',
    if (audio) ...['-map', '0:a:0'] else '-an',
    if (request.stripMetadata) ..._strip,
  ];
  final mp4 = ['-movflags', '+faststart', '-f', 'mp4', output];
  if (info.canRemux(request)) {
    return [...input, '-c', 'copy', ...mp4];
  }
  final w = meta.effectiveWidth(info.width, info.height);
  final h = meta.effectiveHeight(info.width, info.height);
  final factor = math.min(
    1.0,
    math.min(request.maxWidth / w, request.maxHeight / h),
  );
  final width = (w * factor).round().clamp(0, request.maxWidth) ~/ 2 * 2;
  final height = (h * factor).round().clamp(0, request.maxHeight) ~/ 2 * 2;
  if (width < 2 || height < 2) {
    throw const MediaCoreException('Invalid video dimensions');
  }
  final limit = request.targetMaxBytes;
  // Leave room for MP4 tables, audio padding and rate-control variance.
  final bitrate = limit == null
      ? null
      : ((limit - 8192) * 8 * 0.90 * 1000 / meta.durationMs).floor() -
            (audio ? 128000 : 0);
  if (bitrate != null && bitrate < 32000) {
    throw const MediaCoreException('Video size budget is too small');
  }
  return [
    ..._device(encoder),
    ...input,
    ..._encode(encoder, 'scale=$width:$height,setsar=1'),
    if (bitrate != null) ...[
      '-b:v',
      '$bitrate',
      '-maxrate',
      '$bitrate',
      '-bufsize',
      '${bitrate * 2}',
    ] else if (encoder == VideoHardwareEncoder.cpu) ...[
      '-crf',
      '22',
    ],
    if (audio) ...['-c:a', 'aac', '-b:a', '128k'],
    ...mp4,
  ];
}

void _check(CancelToken? token) {
  if (token?.isCancelled == true) {
    throw const MediaCoreException('Video processing cancelled');
  }
}

Future<T> _safe<T>(Future<T> Function() work) async {
  try {
    return await work();
  } on MediaCoreException catch (e) {
    throw MediaCoreException(SecretSanitizer.redact(e.message));
  } catch (_) {
    throw MediaCoreException(SecretSanitizer.redact('Video processing failed'));
  }
}

typedef VideoCommand = Future<String> Function(List<String> arguments);

Future<List<VideoHardwareEncoder>> _hardware(
  VideoCommand run, [
  CancelToken? token,
]) async {
  final result = <VideoHardwareEncoder>[];
  try {
    final available = await run(['-hide_banner', '-encoders']);
    for (final encoder in [
      VideoHardwareEncoder.nvenc,
      VideoHardwareEncoder.vaapi,
    ]) {
      if (!available.contains(_encoders[encoder]!)) continue;
      try {
        await run([
          ..._device(encoder),
          ..._cpu,
          '-f',
          'lavfi',
          '-i',
          'color=size=256x256:rate=1',
          '-frames:v',
          '1',
          ..._encode(encoder, 'null'),
          '-f',
          'null',
          '-',
        ]);
        result.add(encoder);
      } catch (_) {
        _check(token);
      }
    }
  } catch (_) {
    _check(token);
  }
  return result;
}

Future<VideoToolStatus> detectVideoTools({
  required VideoCommand ffmpeg,
  required VideoCommand ffprobe,
  required bool probeHardware,
}) async {
  Future<String?> version(String name, VideoCommand run) async {
    try {
      final line = (await run(['-version'])).split('\n').first.trim();
      return line.startsWith('$name version ')
          ? SecretSanitizer.redact(line)
          : null;
    } catch (_) {
      return null;
    }
  }

  final encoder = await version('ffmpeg', ffmpeg);
  final probe = await version('ffprobe', ffprobe);
  return VideoToolStatus(
    ffmpegAvailable: encoder != null,
    ffmpegVersion: encoder,
    ffprobeAvailable: probe != null,
    ffprobeVersion: probe,
    availableHardwareEncoders: probeHardware && encoder != null
        ? await _hardware(ffmpeg)
        : const [],
    error: encoder == null || probe == null
        ? SecretSanitizer.redact('Video tools unavailable')
        : null,
  );
}

final class FfmpegVideoMediaClient implements VideoMediaClient {
  FfmpegVideoMediaClient({
    String? Function()? ffmpegPathProvider,
    String? Function()? ffprobePathProvider,
    String? ffmpegPath,
    String? ffprobePath,
    this.commandTimeout = const Duration(minutes: 5),
  }) : _ffmpeg = (() => ffmpegPathProvider?.call() ?? ffmpegPath),
       _ffprobe = (() => ffprobePathProvider?.call() ?? ffprobePath);

  final String? Function() _ffmpeg;
  final String? Function() _ffprobe;
  final Duration commandTimeout;

  String _tool(String name, String? path) {
    if (path == null || path.trim().isEmpty || path == name) return name;
    if (!p.isAbsolute(path) ||
        RegExp(r'[\x00-\x1f]').hasMatch(path) ||
        (Platform.isWindows && !path.toLowerCase().endsWith('.exe')) ||
        !File(path).existsSync()) {
      throw const MediaCoreException('Invalid video tool path');
    }
    return path;
  }

  Future<String> _run(
    String tool,
    List<String> args, [
    CancelToken? token,
  ]) async {
    _check(token);
    final process = await Process.start(tool, args, runInShell: false);
    var active = true;
    void stop() {
      if (active) process.kill(ProcessSignal.sigkill);
    }

    if (token != null) unawaited(token.onCancel.then((_) => stop()));
    final stdout = process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .join();
    final stderr = process.stderr.drain<void>();
    try {
      final code = await process.exitCode.timeout(
        commandTimeout,
        onTimeout: () {
          stop();
          throw const MediaCoreException('Video command timed out');
        },
      );
      _check(token);
      await stderr;
      final data = await stdout;
      if (code != 0) {
        throw MediaCoreException('Video command failed (exit $code)');
      }
      return data;
    } finally {
      active = false;
      await process.exitCode.timeout(
        const Duration(seconds: 2),
        onTimeout: () => -1,
      );
    }
  }

  @override
  Future<VideoToolStatus> detectTools({
    String? ffmpegPath,
    String? ffprobePath,
    bool probeHardware = false,
  }) {
    late final ffmpeg = _tool('ffmpeg', ffmpegPath ?? _ffmpeg());
    late final ffprobe = _tool('ffprobe', ffprobePath ?? _ffprobe());
    return detectVideoTools(
      ffmpeg: (args) => _run(ffmpeg, args),
      ffprobe: (args) => _run(ffprobe, args),
      probeHardware: probeHardware,
    );
  }

  // ffprobe reads stream headers in software. -hwaccel is an ffmpeg input option.
  Future<VideoInfo> _info(String source, CancelToken? token) async {
    final json = await _run(_tool('ffprobe', _ffprobe()), [
      '-v',
      'error',
      '-print_format',
      'json',
      '-show_format',
      '-show_streams',
      '-protocol_whitelist',
      'file',
      p.absolute(source),
    ], token);
    return parseVideoInfo(jsonDecode(json) as Json);
  }

  Future<String> _hash(String source, CancelToken? token) async {
    _check(token);
    final bytes = File(source).openRead().map((chunk) {
      _check(token);
      return chunk;
    });
    return (await sha256.bind(bytes).first).toString();
  }

  @override
  Future<MediaProbeResult> probeVideo(
    String sourcePath, {
    required String thumbnailCacheDir,
    int coverTimestampMs = 0,
    int maxKeyframeEdge = 768,
    int keyframeCount = 4,
    CancelToken? cancelToken,
  }) => _safe(() async {
    final info = await _info(sourcePath, cancelToken);
    final hash = await _hash(sourcePath, cancelToken);
    final cover = info.frameTime(coverTimestampMs);
    final poster = await _cachedFrame(
      sourcePath,
      thumbnailCacheDir,
      hash,
      cover,
      768,
      cancelToken,
    );
    final frames = await _frames(
      sourcePath,
      thumbnailCacheDir,
      hash,
      info,
      keyframeCount,
      maxKeyframeEdge,
      cancelToken,
    );
    return MediaProbeResult(
      sourcePath: sourcePath,
      fileName: p.basename(sourcePath),
      kind: MediaKind.video,
      video: info.video.copyWith(
        coverTimestampMs: cover,
        keyframePaths: frames,
      ),
      width: info.width,
      height: info.height,
      sha256: hash,
      fileSizeBytes: await File(sourcePath).length(),
      thumbnailPath: poster,
    );
  });

  Future<String> _cachedFrame(
    String source,
    String dir,
    String hash,
    int time,
    int edge,
    CancelToken? token,
  ) async {
    _check(token);
    final file = File(p.join(dir, '$hash-$time-$edge.jpg'));
    if (await file.exists() && await file.length() > 0) return file.path;
    return _extractFrame(source, file.path, time, edge, token);
  }

  Future<List<String>> _frames(
    String source,
    String dir,
    String hash,
    VideoInfo info,
    int count,
    int edge,
    CancelToken? token,
  ) async {
    final times = {
      for (var i = 0; i < count; i++)
        info.frameTime(((i + 0.5) * info.visualDurationMs / count).round()),
    };
    return [
      for (final time in times)
        await _cachedFrame(source, dir, hash, time, math.min(edge, 768), token),
    ];
  }

  @override
  Future<List<String>> extractKeyframes(
    String sourcePath, {
    required String outputDir,
    int maxFrames = 4,
    int maxEdge = 768,
    CancelToken? cancelToken,
  }) => _safe(() async {
    if (maxFrames <= 0) return <String>[];
    final info = await _info(sourcePath, cancelToken);
    return _frames(
      sourcePath,
      outputDir,
      await _hash(sourcePath, cancelToken),
      info,
      maxFrames,
      maxEdge,
      cancelToken,
    );
  });

  Future<T> _write<T>(
    String source,
    String output,
    CancelToken? token,
    Future<T> Function(File file) encode,
  ) async {
    _check(token);
    if (p.equals(p.absolute(source), p.absolute(output))) {
      throw const MediaCoreException('Video output must differ from input');
    }
    final target = File(output).absolute;
    await target.parent.create(recursive: true);
    final temp = File(
      '${target.path}.${math.Random.secure().nextInt(1 << 32)}.part',
    );
    try {
      final result = await encode(temp);
      _check(token);
      if (!await temp.exists() || await temp.length() == 0) {
        throw const MediaCoreException('Video command produced no output');
      }
      await temp.rename(target.path);
      return result;
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }

  @override
  Future<String> extractPosterFrame(
    String sourcePath, {
    required String outputPath,
    required int timestampMs,
    int maxEdge = 1080,
    CancelToken? cancelToken,
  }) => _safe(() async {
    final time = timestampMs <= 0
        ? 0
        : (await _info(sourcePath, cancelToken)).frameTime(timestampMs);
    return _extractFrame(sourcePath, outputPath, time, maxEdge, cancelToken);
  });

  Future<String> _extractFrame(
    String sourcePath,
    String outputPath,
    int time,
    int maxEdge,
    CancelToken? cancelToken,
  ) => _write(sourcePath, outputPath, cancelToken, (file) async {
    if (maxEdge < 1) {
      throw const MediaCoreException('Invalid poster dimensions');
    }
    final tool = _tool('ffmpeg', _ffmpeg());
    Future<String> seek(int ms) => _run(
      tool,
      frameArguments(sourcePath, file.path, ms, maxEdge),
      cancelToken,
    );
    await seek(time);
    // Variable frame rates or an inaccurate duration can still leave a
    // gap at the tail. A second seek must not repeat the empty timestamp.
    if (time > 0 && (!await file.exists() || await file.length() == 0)) {
      await seek(0);
    }
    return outputPath;
  });

  @override
  Future<VideoTranscodeResult> transcodeForPlatform(
    VideoTranscodeRequest request, {
    CancelToken? cancelToken,
  }) => _safe(() async {
    final tool = _tool('ffmpeg', _ffmpeg());
    final info = await _info(request.sourcePath, cancelToken);
    final hardware = request.allowHardwareEncoding && !info.canRemux(request)
        ? await _hardware((args) => _run(tool, args, cancelToken), cancelToken)
        : const <VideoHardwareEncoder>[];
    for (final encoder in [...hardware, VideoHardwareEncoder.cpu]) {
      try {
        return await _write(
          request.sourcePath,
          request.outputPath,
          cancelToken,
          (file) async {
            await _run(
              tool,
              transcodeArguments(request, info, file.path, encoder),
              cancelToken,
            );
            final size = await file.length();
            if (request.targetMaxBytes != null &&
                size > request.targetMaxBytes!) {
              throw const MediaCoreException(
                'Encoded video exceeds size limit',
              );
            }
            final result = await _info(file.path, cancelToken);
            final meta = result.video;
            if (meta.videoCodec != 'h264' ||
                (request.keepAudio &&
                    info.video.hasAudio &&
                    meta.audioCodec != 'aac') ||
                meta.rotationDegrees != 0 ||
                (request.stripMetadata && meta.hasGpsMetadata)) {
              throw const MediaCoreException(
                'Video export verification failed',
              );
            }
            return VideoTranscodeResult(
              outputPath: request.outputPath,
              width: result.width,
              height: result.height,
              durationMs: meta.durationMs,
              fileSizeBytes: size,
              videoCodec: meta.videoCodec!,
              audioCodec: meta.audioCodec,
              metadataStripped: request.stripMetadata,
              usedEncoder: encoder,
            );
          },
        );
      } catch (_) {
        _check(cancelToken);
        if (encoder == VideoHardwareEncoder.cpu) rethrow;
      }
    }
    throw const MediaCoreException('Video encoding failed');
  });
}
