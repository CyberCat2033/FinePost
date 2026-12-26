final class CaptionLanguageOption {
  const CaptionLanguageOption(this.code, this.name);

  final String code;
  final String name;
}

const defaultCaptionLanguages = [
  CaptionLanguageOption('en', 'English'),
  CaptionLanguageOption('ru', 'Русский'),
  CaptionLanguageOption('es', 'Español'),
  CaptionLanguageOption('de', 'Deutsch'),
  CaptionLanguageOption('fr', 'Français'),
  CaptionLanguageOption('it', 'Italiano'),
  CaptionLanguageOption('pt', 'Português'),
  CaptionLanguageOption('uk', 'Українська'),
  CaptionLanguageOption('ja', '日本語'),
  CaptionLanguageOption('zh', '中文'),
];

// Language, optional script and region, then optional BCP-47 variants.
// Preserve regional distinctions, e.g. pt-BR and pt-PT have separate drafts.
final _languageTag = RegExp(
  r'^[a-z]{2,3}(?:-[a-z]{4})?(?:-[a-z]{2}|-[0-9]{3})?'
  r'(?:-[a-z0-9]{5,8}|-[0-9][a-z0-9]{3})*$',
);

String? normalizeCaptionLanguageCode(String? code) {
  final tag = code?.trim().toLowerCase().replaceAll('_', '-');
  return tag != null && _languageTag.hasMatch(tag) ? tag : null;
}

bool isValidCaptionLanguageCode(String code) =>
    normalizeCaptionLanguageCode(code) != null;

String _requireLanguage(String code) =>
    normalizeCaptionLanguageCode(code) ??
    (throw const FormatException('Invalid caption language'));

const _omitted = Object();

final class PlatformLanguageConfig {
  factory PlatformLanguageConfig({
    String primaryLanguage = 'en',
    String? secondaryLanguage,
    String bilingualSeparator = '\n\n',
  }) {
    final primary = _requireLanguage(primaryLanguage);
    final secondary =
        secondaryLanguage == null || secondaryLanguage.trim().isEmpty
        ? null
        : _requireLanguage(secondaryLanguage);
    return PlatformLanguageConfig._(
      primary,
      secondary == primary ? null : secondary,
      bilingualSeparator,
    );
  }

  const PlatformLanguageConfig._(
    this.primaryLanguage,
    this.secondaryLanguage,
    this.bilingualSeparator,
  );

  final String primaryLanguage;
  final String? secondaryLanguage;
  final String bilingualSeparator;

  bool get isBilingual => secondaryLanguage != null;
  String get storageKey =>
      isBilingual ? '$primaryLanguage+$secondaryLanguage' : primaryLanguage;
  String get displayTag => storageKey.toUpperCase();

  static bool isStorageKey(String key) {
    final parts = key.split('+');
    return parts.length <= 2 &&
        parts.first != parts.elementAtOrNull(1) &&
        parts.every((code) => normalizeCaptionLanguageCode(code) == code);
  }

  PlatformLanguageConfig copyWith({
    String? primaryLanguage,
    Object? secondaryLanguage = _omitted,
    String? bilingualSeparator,
  }) => PlatformLanguageConfig(
    primaryLanguage: primaryLanguage ?? this.primaryLanguage,
    secondaryLanguage: identical(secondaryLanguage, _omitted)
        ? this.secondaryLanguage
        : secondaryLanguage as String?,
    bilingualSeparator: bilingualSeparator ?? this.bilingualSeparator,
  );

  Map<String, Object?> toJson() => {
    'primaryLanguage': primaryLanguage,
    'secondaryLanguage': secondaryLanguage,
    'bilingualSeparator': bilingualSeparator,
  };

  factory PlatformLanguageConfig.fromJson(Map<String, Object?> json) =>
      PlatformLanguageConfig(
        primaryLanguage: json['primaryLanguage'] as String,
        secondaryLanguage: json['secondaryLanguage'] as String?,
        bilingualSeparator: json['bilingualSeparator'] as String? ?? '\n\n',
      );

  @override
  bool operator ==(Object other) =>
      other is PlatformLanguageConfig &&
      primaryLanguage == other.primaryLanguage &&
      secondaryLanguage == other.secondaryLanguage &&
      bilingualSeparator == other.bilingualSeparator;

  @override
  int get hashCode =>
      Object.hash(primaryLanguage, secondaryLanguage, bilingualSeparator);
}

final class CaptionVariant {
  CaptionVariant({
    this.caption = '',
    this.title,
    List<String> hashtags = const [],
  }) : hashtags = List.unmodifiable(hashtags);

  final String caption;
  final String? title;
  final List<String> hashtags;

  CaptionVariant copyWith({
    String? caption,
    Object? title = _omitted,
    List<String>? hashtags,
  }) => CaptionVariant(
    caption: caption ?? this.caption,
    title: identical(title, _omitted) ? this.title : title as String?,
    hashtags: hashtags ?? this.hashtags,
  );

  Map<String, Object?> toJson() => {
    'caption': caption,
    'title': title,
    'hashtags': hashtags,
  };

  factory CaptionVariant.fromJson(Map<String, Object?> json) => CaptionVariant(
    caption: json['caption'] as String,
    title: json['title'] as String?,
    hashtags: (json['hashtags'] as List<Object?>?)?.cast<String>() ?? const [],
  );

  @override
  bool operator ==(Object other) =>
      other is CaptionVariant &&
      caption == other.caption &&
      title == other.title &&
      hashtags.length == other.hashtags.length &&
      hashtags.indexed.every((entry) => entry.$2 == other.hashtags[entry.$1]);

  @override
  int get hashCode => Object.hash(caption, title, Object.hashAll(hashtags));
}
