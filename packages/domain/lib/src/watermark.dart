enum WatermarkMode {
  off('off'),
  text('text'),
  png('png');

  const WatermarkMode(this.wireName);
  final String wireName;
}

enum WatermarkAnchor {
  topLeft('top_left'),
  topCenter('top_center'),
  topRight('top_right'),
  centerLeft('center_left'),
  center('center'),
  centerRight('center_right'),
  bottomLeft('bottom_left'),
  bottomCenter('bottom_center'),
  bottomRight('bottom_right');

  const WatermarkAnchor(this.wireName);
  final String wireName;
}

final class WatermarkConfig {
  const WatermarkConfig({
    this.mode = WatermarkMode.off,
    this.text = '',
    this.logoPath,
    this.anchor = WatermarkAnchor.bottomRight,
    this.opacity = 0.65,
    this.scale = 0.16,
    this.marginRatio = 0.04,
    this.applyToTelegramOriginals = false,
  });

  const WatermarkConfig.off() : this();

  /// Keep a damaged draft override enabled and invalid until explicitly repaired.
  const WatermarkConfig.invalid() : this(mode: WatermarkMode.text);

  final WatermarkMode mode;
  final String text;
  final String? logoPath;
  final WatermarkAnchor anchor;
  final double opacity;
  final double scale;
  final double marginRatio;
  final bool applyToTelegramOriginals;

  bool get isEnabled => mode != WatermarkMode.off;

  WatermarkConfig copyWith({
    WatermarkMode? mode,
    String? text,
    Object? logoPath = _omitted,
    WatermarkAnchor? anchor,
    double? opacity,
    double? scale,
    double? marginRatio,
    bool? applyToTelegramOriginals,
  }) => WatermarkConfig(
    mode: mode ?? this.mode,
    text: text ?? this.text,
    logoPath: identical(logoPath, _omitted)
        ? this.logoPath
        : logoPath as String?,
    anchor: anchor ?? this.anchor,
    opacity: opacity ?? this.opacity,
    scale: scale ?? this.scale,
    marginRatio: marginRatio ?? this.marginRatio,
    applyToTelegramOriginals:
        applyToTelegramOriginals ?? this.applyToTelegramOriginals,
  );

  /// Matches the embedded native glyphs. Report each unsupported scalar once.
  static List<String> unsupportedTextCharacters(String text) => [
    for (final rune in text.runes.toSet())
      if (!(rune >= 0x20 && rune <= 0x7e) &&
          !(rune >= 0x410 && rune <= 0x44f) &&
          rune != 0x401 &&
          rune != 0x451 &&
          rune != 0xa9)
        String.fromCharCode(rune),
  ];

  String? validate() {
    if (!opacity.isFinite || opacity < 0.05 || opacity > 1) return 'opacity';
    if (!scale.isFinite || scale < 0.04 || scale > 0.60) return 'scale';
    if (!marginRatio.isFinite || marginRatio < 0 || marginRatio > 0.20) {
      return 'marginRatio';
    }
    if (mode == WatermarkMode.text) {
      if (unsupportedTextCharacters(text).isNotEmpty) {
        return 'Unsupported watermark characters. Use printable ASCII, А–Я, а–я, Ё, ё or ©.';
      }
      if (text.trim().isEmpty) return 'text';
    }
    if (mode == WatermarkMode.png && (logoPath?.trim().isEmpty ?? true)) {
      return 'logoPath';
    }
    return null;
  }

  Map<String, Object?> toJson() => {
    'mode': mode.wireName,
    'text': text,
    'logoPath': logoPath,
    'anchor': anchor.wireName,
    'opacity': opacity,
    'scale': scale,
    'marginRatio': marginRatio,
    'applyToTelegramOriginals': applyToTelegramOriginals,
  };

  /// Stored overrides and frozen snapshots must explicitly identify their mode.
  /// A missing override is handled by the caller before entering this decoder.
  static WatermarkConfig? tryDecodeStored(Object? value) {
    if (value is! Map<String, Object?> || value['mode'] is! String) return null;
    for (final key in const [
      'anchor',
      'text',
      'opacity',
      'scale',
      'marginRatio',
      'applyToTelegramOriginals',
    ]) {
      if (value.containsKey(key) && value[key] == null) return null;
    }
    try {
      return WatermarkConfig.fromJson(value);
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  factory WatermarkConfig.fromJson(Map<String, Object?> json) {
    const defaults = WatermarkConfig.off();
    final mode = json['mode'] ?? defaults.mode.wireName;
    final anchor = json['anchor'] ?? defaults.anchor.wireName;
    final config = WatermarkConfig(
      mode: WatermarkMode.values.firstWhere(
        (m) => m.wireName == mode,
        orElse: () => throw const FormatException('Unknown watermark mode'),
      ),
      anchor: WatermarkAnchor.values.firstWhere(
        (a) => a.wireName == anchor,
        orElse: () => throw const FormatException('Unknown watermark anchor'),
      ),
      text: json['text'] as String? ?? '',
      logoPath: json['logoPath'] as String?,
      opacity: (json['opacity'] as num?)?.toDouble() ?? defaults.opacity,
      scale: (json['scale'] as num?)?.toDouble() ?? defaults.scale,
      marginRatio:
          (json['marginRatio'] as num?)?.toDouble() ?? defaults.marginRatio,
      applyToTelegramOriginals:
          json['applyToTelegramOriginals'] as bool? ?? false,
    );
    final invalid = config.validate();
    if (invalid != null) throw FormatException('Invalid watermark $invalid');
    return config;
  }

  @override
  bool operator ==(Object other) =>
      other is WatermarkConfig &&
      mode == other.mode &&
      text == other.text &&
      logoPath == other.logoPath &&
      anchor == other.anchor &&
      opacity == other.opacity &&
      scale == other.scale &&
      marginRatio == other.marginRatio &&
      applyToTelegramOriginals == other.applyToTelegramOriginals;

  @override
  int get hashCode => Object.hash(
    mode,
    text,
    logoPath,
    anchor,
    opacity,
    scale,
    marginRatio,
    applyToTelegramOriginals,
  );
}

const _omitted = Object();
