import 'models.dart';

enum MediaKind {
  photo('photo'),
  video('video');

  const MediaKind(this.wireName);
  final String wireName;

  static MediaKind fromWireName(String? value) => switch (value) {
    'video' => video,
    'photo' || null => photo,
    _ => throw const FormatException('Unknown media kind'),
  };
}

enum VideoHardwareEncoder { cpu, nvenc, vaapi }

enum _Field { omitted }

T? _replace<T>(Object? value, T? current) =>
    identical(value, _Field.omitted) ? current : value as T?;

final class VideoMetadata {
  VideoMetadata({
    required int durationMs,
    this.fps,
    String? videoCodec,
    String? audioCodec,
    this.bitrateBps,
    int rotationDegrees = 0,
    this.hasAudio = false,
    int coverTimestampMs = 0,
    List<String> keyframePaths = const [],
    this.hasGpsMetadata = false,
  }) : durationMs = RangeError.checkNotNegative(durationMs, 'durationMs'),
       videoCodec = _codec(videoCodec),
       audioCodec = _codec(audioCodec),
       rotationDegrees = rotationDegrees % 90 == 0 ? rotationDegrees % 360 : 0,
       coverTimestampMs = coverTimestampMs.clamp(0, durationMs),
       keyframePaths = List.unmodifiable(keyframePaths);

  static String? _codec(String? value) {
    final name = value?.trim().toLowerCase();
    return name == '' ? null : name;
  }

  final int durationMs;
  final double? fps;
  final String? videoCodec;
  final String? audioCodec;
  final int? bitrateBps;
  final int rotationDegrees;
  final bool hasAudio;
  final int coverTimestampMs;
  final List<String> keyframePaths;
  final bool hasGpsMetadata;

  Duration get duration => Duration(milliseconds: durationMs);
  bool get _swapsAxes => rotationDegrees == 90 || rotationDegrees == 270;

  int effectiveWidth(int rawWidth, int rawHeight) =>
      _swapsAxes ? rawHeight : rawWidth;

  int effectiveHeight(int rawWidth, int rawHeight) =>
      _swapsAxes ? rawWidth : rawHeight;

  double? effectiveAspectRatio(int rawWidth, int rawHeight) {
    if (rawWidth <= 0 || rawHeight <= 0) return null;
    return effectiveWidth(rawWidth, rawHeight) /
        effectiveHeight(rawWidth, rawHeight);
  }

  bool isVertical9x16(int rawWidth, int rawHeight) =>
      effectiveAspectRatio(rawWidth, rawHeight) == 9 / 16;

  VideoMetadata copyWith({
    int? durationMs,
    Object? fps = _Field.omitted,
    Object? videoCodec = _Field.omitted,
    Object? audioCodec = _Field.omitted,
    Object? bitrateBps = _Field.omitted,
    int? rotationDegrees,
    bool? hasAudio,
    int? coverTimestampMs,
    List<String>? keyframePaths,
    bool? hasGpsMetadata,
  }) => VideoMetadata(
    durationMs: durationMs ?? this.durationMs,
    fps: _replace<num>(fps, this.fps)?.toDouble(),
    videoCodec: _replace(videoCodec, this.videoCodec),
    audioCodec: _replace(audioCodec, this.audioCodec),
    bitrateBps: _replace(bitrateBps, this.bitrateBps),
    rotationDegrees: rotationDegrees ?? this.rotationDegrees,
    hasAudio: hasAudio ?? this.hasAudio,
    coverTimestampMs: coverTimestampMs ?? this.coverTimestampMs,
    keyframePaths: keyframePaths ?? this.keyframePaths,
    hasGpsMetadata: hasGpsMetadata ?? this.hasGpsMetadata,
  );

  Map<String, Object?> toJson() => {
    'durationMs': durationMs,
    'fps': fps,
    'videoCodec': videoCodec,
    'audioCodec': audioCodec,
    'bitrateBps': bitrateBps,
    'rotationDegrees': rotationDegrees,
    'hasAudio': hasAudio,
    'coverTimestampMs': coverTimestampMs,
    'keyframePaths': keyframePaths,
    'hasGpsMetadata': hasGpsMetadata,
  };

  factory VideoMetadata.fromJson(Map<String, Object?> json) => VideoMetadata(
    durationMs: json['durationMs'] as int,
    fps: (json['fps'] as num?)?.toDouble(),
    videoCodec: json['videoCodec'] as String?,
    audioCodec: json['audioCodec'] as String?,
    bitrateBps: json['bitrateBps'] as int?,
    rotationDegrees: json['rotationDegrees'] as int? ?? 0,
    hasAudio: json['hasAudio'] as bool? ?? false,
    coverTimestampMs: json['coverTimestampMs'] as int? ?? 0,
    keyframePaths:
        (json['keyframePaths'] as List<Object?>?)?.cast<String>() ?? const [],
    hasGpsMetadata: json['hasGpsMetadata'] as bool? ?? false,
  );

  @override
  bool operator ==(Object other) =>
      other is VideoMetadata &&
      durationMs == other.durationMs &&
      fps == other.fps &&
      videoCodec == other.videoCodec &&
      audioCodec == other.audioCodec &&
      bitrateBps == other.bitrateBps &&
      rotationDegrees == other.rotationDegrees &&
      hasAudio == other.hasAudio &&
      coverTimestampMs == other.coverTimestampMs &&
      hasGpsMetadata == other.hasGpsMetadata &&
      keyframePaths.length == other.keyframePaths.length &&
      keyframePaths.indexed.every((e) => e.$2 == other.keyframePaths[e.$1]);

  @override
  int get hashCode => Object.hash(
    durationMs,
    fps,
    videoCodec,
    audioCodec,
    bitrateBps,
    rotationDegrees,
    hasAudio,
    coverTimestampMs,
    hasGpsMetadata,
    Object.hashAll(keyframePaths),
  );
}

final class VideoExportSettings {
  const VideoExportSettings({
    this.ffmpegPath,
    this.ffprobePath,
    this.stripMetadata = true,
    this.enableHardwareEncoding = false,
    this.autoTranscodeTelegramOver50Mb = false,
    this.maxExportWidth = 1080,
    this.maxExportHeight = 1920,
  });

  /// Null paths use the corresponding executable on PATH.
  final String? ffmpegPath;
  final String? ffprobePath;
  final bool stripMetadata;
  final bool enableHardwareEncoding;
  final bool autoTranscodeTelegramOver50Mb;
  final int maxExportWidth;
  final int maxExportHeight;

  VideoExportSettings copyWith({
    Object? ffmpegPath = _Field.omitted,
    Object? ffprobePath = _Field.omitted,
    bool? stripMetadata,
    bool? enableHardwareEncoding,
    bool? autoTranscodeTelegramOver50Mb,
    int? maxExportWidth,
    int? maxExportHeight,
  }) => VideoExportSettings(
    ffmpegPath: _replace(ffmpegPath, this.ffmpegPath),
    ffprobePath: _replace(ffprobePath, this.ffprobePath),
    stripMetadata: stripMetadata ?? this.stripMetadata,
    enableHardwareEncoding:
        enableHardwareEncoding ?? this.enableHardwareEncoding,
    autoTranscodeTelegramOver50Mb:
        autoTranscodeTelegramOver50Mb ?? this.autoTranscodeTelegramOver50Mb,
    maxExportWidth: maxExportWidth ?? this.maxExportWidth,
    maxExportHeight: maxExportHeight ?? this.maxExportHeight,
  );

  Map<String, Object?> toJson() => {
    'ffmpegPath': ffmpegPath,
    'ffprobePath': ffprobePath,
    'stripMetadata': stripMetadata,
    'enableHardwareEncoding': enableHardwareEncoding,
    'autoTranscodeTelegramOver50Mb': autoTranscodeTelegramOver50Mb,
    'maxExportWidth': maxExportWidth,
    'maxExportHeight': maxExportHeight,
  };

  factory VideoExportSettings.fromJson(Map<String, Object?> json) {
    const defaults = VideoExportSettings();
    final width = json['maxExportWidth'] as int? ?? defaults.maxExportWidth;
    final height = json['maxExportHeight'] as int? ?? defaults.maxExportHeight;
    if (width <= 0 || height <= 0) {
      throw const FormatException('Invalid video export dimensions');
    }
    return VideoExportSettings(
      ffmpegPath: json['ffmpegPath'] as String?,
      ffprobePath: json['ffprobePath'] as String?,
      stripMetadata: json['stripMetadata'] as bool? ?? defaults.stripMetadata,
      enableHardwareEncoding: json['enableHardwareEncoding'] as bool? ?? false,
      autoTranscodeTelegramOver50Mb:
          json['autoTranscodeTelegramOver50Mb'] as bool? ?? false,
      maxExportWidth: width,
      maxExportHeight: height,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is VideoExportSettings &&
      ffmpegPath == other.ffmpegPath &&
      ffprobePath == other.ffprobePath &&
      stripMetadata == other.stripMetadata &&
      enableHardwareEncoding == other.enableHardwareEncoding &&
      autoTranscodeTelegramOver50Mb == other.autoTranscodeTelegramOver50Mb &&
      maxExportWidth == other.maxExportWidth &&
      maxExportHeight == other.maxExportHeight;

  @override
  int get hashCode => Object.hash(
    ffmpegPath,
    ffprobePath,
    stripMetadata,
    enableHardwareEncoding,
    autoTranscodeTelegramOver50Mb,
    maxExportWidth,
    maxExportHeight,
  );
}

final class VideoToolStatus {
  const VideoToolStatus({
    required this.ffmpegAvailable,
    required this.ffprobeAvailable,
    this.ffmpegVersion,
    this.ffprobeVersion,
    this.availableHardwareEncoders = const [],
    this.error,
  });

  final bool ffmpegAvailable;
  final bool ffprobeAvailable;
  final String? ffmpegVersion;
  final String? ffprobeVersion;

  /// Empty unless the caller explicitly requested hardware probing.
  final List<VideoHardwareEncoder> availableHardwareEncoders;
  final String? error;
}

final class VideoTranscodeRequest {
  const VideoTranscodeRequest({
    required this.sourcePath,
    required this.outputPath,
    required this.targetPlatform,
    this.stripMetadata = true,
    this.allowHardwareEncoding = false,
    this.targetMaxBytes,
    this.maxWidth = 1080,
    this.maxHeight = 1920,
    this.keepAudio = true,
  });

  final String sourcePath;
  final String outputPath;
  final PlatformKind targetPlatform;
  final bool stripMetadata;
  final bool allowHardwareEncoding;
  final int? targetMaxBytes;
  final int maxWidth;
  final int maxHeight;
  final bool keepAudio;
}

final class VideoTranscodeResult {
  const VideoTranscodeResult({
    required this.outputPath,
    required this.width,
    required this.height,
    required this.durationMs,
    required this.fileSizeBytes,
    required this.videoCodec,
    this.audioCodec,
    required this.metadataStripped,
    this.usedEncoder = VideoHardwareEncoder.cpu,
  });

  final String outputPath;
  final int width;
  final int height;
  final int durationMs;
  final int fileSizeBytes;
  final String videoCodec;
  final String? audioCodec;
  final bool metadataStripped;
  final VideoHardwareEncoder usedEncoder;
}
