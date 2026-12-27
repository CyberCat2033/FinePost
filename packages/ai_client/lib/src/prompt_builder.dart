import 'dart:convert';

import 'package:finepost_domain/finepost_domain.dart';

import 'video_frames.dart';

enum ResponseFormatMode { jsonSchema, jsonObject, none }

abstract final class VlmPromptBuilder {
  static Map<String, Object?> buildSceneRequest({
    required String model,
    required List<List<int>> images,
  }) => {
    'model': model,
    'temperature': 0.1,
    'stream': false,
    'messages': [
      {
        'role': 'user',
        'content': _userContent(
          images,
          'Describe only what is visible in these frames in neutral English prose '
          '(maximum 1200 characters). Cover subjects, lighting, composition, mood, '
          'colors and visible action. Never invent locations or people, identify '
          'individuals or mention GPS. Return only the factual description.',
        ),
      },
    ],
  };

  static Object _userContent(List<List<int>> images, String text) {
    if (images.isEmpty) return text;
    // Keep instructions last under Ollama context pressure.
    return [
      for (final bytes in images)
        {
          'type': 'image_url',
          'image_url': {'url': _toDataUrl(bytes)},
        },
      {'type': 'text', 'text': text},
    ];
  }

  static Map<String, Object?> buildRequestBody({
    required String model,
    required VlmGenerationRequest request,
    required ResponseFormatMode responseFormatMode,
    double temperature = 0.4,
  }) {
    final schema = buildJsonSchema(request);
    final systemPrompt = _buildSystemPrompt(request, schema);
    final userText = _buildUserPrompt(request, request.mediaItems);

    final userContent = _userContent(request.images, userText);

    final body = <String, Object?>{
      'model': model,
      'temperature': temperature,
      'stream': false,
      'messages': <Map<String, Object?>>[
        <String, Object?>{'role': 'system', 'content': systemPrompt},
        <String, Object?>{'role': 'user', 'content': userContent},
      ],
    };

    switch (responseFormatMode) {
      case ResponseFormatMode.jsonSchema:
        body['response_format'] = <String, Object?>{
          'type': 'json_schema',
          'json_schema': <String, Object?>{
            'name': 'finepost_drafts',
            'strict': true,
            'schema': schema,
          },
        };
      case ResponseFormatMode.jsonObject:
        body['response_format'] = <String, Object?>{'type': 'json_object'};
      case ResponseFormatMode.none:
        break;
    }

    return body;
  }

  static bool hasVisualTargets(VlmGenerationRequest request) =>
      request.group.mediaIds.isNotEmpty ||
      request.images.isNotEmpty ||
      request.mediaItems.isNotEmpty ||
      request.hybridSceneBrief != null;

  static Map<String, Object?> buildJsonSchema(VlmGenerationRequest request) {
    final properties = <String, Object?>{};
    final required = <String>[];

    void addString(String key, String description) {
      properties[key] = <String, Object?>{
        'type': 'string',
        'description': description,
      };
      required.add(key);
    }

    void addStringList(String key, String description) {
      properties[key] = <String, Object?>{
        'type': 'array',
        'items': const <String, Object?>{'type': 'string'},
        'description': description,
      };
      required.add(key);
    }

    void addTelegram() {
      addString(
        'telegram_caption',
        'Natural Telegram channel post caption without hashtag clutter.',
      );
    }

    void addInstagram() {
      addString(
        'instagram_caption',
        'Engaging Instagram caption matching the visual mood.',
      );
      addStringList(
        'instagram_hashtags',
        '5 to 12 concise, relevant Instagram hashtags starting with #.',
      );
    }

    void addPinterest() {
      addString(
        'pinterest_title',
        'Search-friendly Pinterest pin title (under 100 characters).',
      );
      addString(
        'pinterest_description',
        'Descriptive SEO-friendly Pinterest pin description.',
      );
      addStringList(
        'pinterest_hashtags',
        '3 to 8 concise, relevant Pinterest hashtags starting with #.',
      );
      properties['suggested_board_id'] = const <String, Object?>{
        'type': <String>['string', 'null'],
        'description':
            'Exact board id from the provided Pinterest boards list, or null if none match.',
      };
      required.add('suggested_board_id');
    }

    switch (request.target) {
      case VlmGenerationTarget.allPlatforms:
        addTelegram();
        if (hasVisualTargets(request)) {
          addInstagram();
          addPinterest();
        }
      case VlmGenerationTarget.singlePlatform:
        switch (request.targetPlatform!) {
          case PlatformKind.telegram:
            addTelegram();
          case PlatformKind.instagram:
            addInstagram();
          case PlatformKind.pinterest:
            addPinterest();
        }
      case VlmGenerationTarget.hashtagsOnly:
        if (request.targetPlatform == PlatformKind.instagram) {
          addStringList(
            'instagram_hashtags',
            '5 to 12 concise, relevant Instagram hashtags starting with #.',
          );
        } else if (request.targetPlatform == PlatformKind.pinterest) {
          addStringList(
            'pinterest_hashtags',
            '3 to 8 concise, relevant Pinterest hashtags starting with #.',
          );
        } else {
          addStringList(
            'instagram_hashtags',
            '5 to 12 concise, relevant Instagram hashtags starting with #.',
          );
          addStringList(
            'pinterest_hashtags',
            '3 to 8 concise, relevant Pinterest hashtags starting with #.',
          );
        }
    }

    return <String, Object?>{
      'type': 'object',
      'additionalProperties': false,
      'properties': properties,
      'required': required,
    };
  }

  static String _buildSystemPrompt(
    VlmGenerationRequest request,
    Map<String, Object?> schema,
  ) {
    final fields = schema['required'] as List<String>;
    final keys = fields.join(', ');
    return '''
You are FinePost, an editorial copywriter for photographers publishing to Telegram, Instagram, and Pinterest.
Reply ONLY with a valid JSON object containing these exact keys: $keys.
Do not wrap the JSON in markdown fences or add extra commentary.
${_languageRules(request, fields)}
Rules:
- Ground every detail in the provided visuals and photographer context; never invent locations, people, or camera gear not provided.
- Never mention GPS coordinates or private metadata.
- Keep hashtags specific, lowercase or camelCase without spaces, each prefixed with #, and never repeat the same tag.
- If suggested_board_id is requested, choose strictly one exact id from the provided Pinterest boards list, or null when no board fits.
'''
        .trim();
  }

  static String _buildUserPrompt(
    VlmGenerationRequest request,
    List<MediaItem> mediaItems,
  ) {
    final group = request.group;
    final buf = StringBuffer()
      ..writeln('Task: ${_taskDescription(request)}')
      ..writeln('Style preset: ${_styleInstruction(group.stylePreset)}');

    final title = group.title.trim();
    if (title.isNotEmpty) {
      buf.writeln('Working title: $title');
    }

    final totalMedia = request.totalMediaCount ?? group.mediaIds.length;
    final videos = mediaItems.where((item) => item.isVideo);
    if (videos.isNotEmpty) {
      buf.writeln(
        'Media: video keyframes. Write for the requested Telegram video, Instagram Reels or Pinterest video Pin. Describe only visible action. Do not infer speech or music.',
      );
      for (final item in videos) {
        final meta = item.video;
        if (meta == null) continue;
        final ratio = meta.effectiveAspectRatio(item.width, item.height);
        final format = meta.isVertical9x16(item.width, item.height)
            ? 'vertical 9:16'
            : switch (ratio) {
                null => 'unknown orientation',
                > 1 => 'landscape',
                1 => 'square',
                _ => 'vertical',
              };
        buf.writeln(
          'Video: ${meta.durationMs / 1000} seconds, $format, ${meta.hasAudio ? 'audio present' : 'no audio'}.',
        );
      }
    } else if (request.hybridSceneBrief != null) {
      if (totalMedia > 0) buf.writeln('Media: $totalMedia photos.');
    } else if (totalMedia > 0) {
      if (request.images.isNotEmpty && request.images.length < totalMedia) {
        buf.writeln(
          'Media: photo series of $totalMedia frames '
          '(showing ${request.images.length} representative frames, cover first).',
        );
      } else if (request.images.length == 1) {
        buf.writeln('Media: single photo.');
      } else if (request.images.isNotEmpty) {
        buf.writeln(
          'Media: photo series of ${request.images.length} frames (cover first).',
        );
      } else {
        buf.writeln('Media: $totalMedia photos (no image frames attached).');
      }
    } else {
      buf.writeln('Media: text-only post (no photos).');
    }

    if (request.hybridSceneBrief case final brief?) {
      buf.writeln(
        'Visual scene description (generated offline locally): ${jsonEncode(brief)}',
      );
    }

    final hint = group.contextHint.trim();
    if (hint.isNotEmpty) {
      buf.writeln('Photographer context hint: $hint');
    }

    if (group.tgAttachOriginals && totalMedia > 0 && videos.isEmpty) {
      final includesTelegram =
          request.target == VlmGenerationTarget.allPlatforms ||
          (request.target == VlmGenerationTarget.singlePlatform &&
              request.targetPlatform == PlatformKind.telegram);
      if (includesTelegram) {
        buf.writeln(
          'Telegram note: full-resolution originals will be attached in comments; '
          'you may mention this briefly only if natural.',
        );
      }
    }

    if (request.exif.isNotEmpty) {
      final formatted = _formatExifLines(request.exif);
      if (formatted.isNotEmpty) {
        buf.writeln('Optional camera EXIF (no GPS): $formatted');
      }
    }

    if (request.target == VlmGenerationTarget.hashtagsOnly) {
      _appendExistingDraftContext(buf, request);
    } else if (request.images.isEmpty && request.hybridSceneBrief == null) {
      final existing = StringBuffer();
      _appendExistingDraftContext(existing, request);
      if (existing.isNotEmpty) {
        buf.writeln(
          'Rewrite, refine or translate the following drafts into the requested platform languages. Preserve the facts.',
        );
        buf.write(existing);
      }
    }

    final includesPinterest =
        request.target == VlmGenerationTarget.allPlatforms &&
            hasVisualTargets(request) ||
        (request.target == VlmGenerationTarget.singlePlatform &&
            request.targetPlatform == PlatformKind.pinterest);
    if (includesPinterest && request.boards.isNotEmpty) {
      const maxBoards = 30;
      buf.writeln(
        'Available Pinterest boards (pick suggested_board_id from id):',
      );
      for (final board in request.boards.take(maxBoards)) {
        final name = _clipSingleLine(board.name, 60);
        final desc = _clipSingleLine(board.description, 100);
        buf.writeln(
          desc.isEmpty
              ? '- id: "${board.id}", name: "$name"'
              : '- id: "${board.id}", name: "$name", description: "$desc"',
        );
      }
    }

    return buf.toString().trim();
  }

  static void _appendExistingDraftContext(
    StringBuffer buf,
    VlmGenerationRequest request,
  ) {
    final target = request.targetPlatform;
    if (request.target != VlmGenerationTarget.hashtagsOnly &&
        (target == null || target == PlatformKind.telegram)) {
      final caption =
          request.group.drafts[PlatformKind.telegram]?.caption.trim() ?? '';
      if (caption.isNotEmpty) {
        buf.writeln('Existing Telegram caption: $caption');
      }
    }
    if (target == null && !hasVisualTargets(request)) return;
    if (target == null || target == PlatformKind.instagram) {
      final ig = request.group.drafts[PlatformKind.instagram];
      if (ig != null && ig.caption.trim().isNotEmpty) {
        buf.writeln('Existing Instagram caption: ${ig.caption.trim()}');
      }
    }
    if (target == null || target == PlatformKind.pinterest) {
      final pin = request.group.drafts[PlatformKind.pinterest];
      if (pin != null) {
        if (pin.title.trim().isNotEmpty) {
          buf.writeln('Existing Pinterest title: ${pin.title.trim()}');
        }
        if (pin.caption.trim().isNotEmpty) {
          buf.writeln('Existing Pinterest description: ${pin.caption.trim()}');
        }
      }
    }
  }

  static String _taskDescription(
    VlmGenerationRequest request,
  ) => switch (request.target) {
    VlmGenerationTarget.allPlatforms =>
      hasVisualTargets(request)
          ? 'Generate tailored drafts for Telegram, Instagram, and Pinterest.'
          : 'Generate a Telegram caption for this text-only post.',
    VlmGenerationTarget.singlePlatform => switch (request.targetPlatform!) {
      PlatformKind.telegram => 'Regenerate ONLY the Telegram channel caption.',
      PlatformKind.instagram =>
        'Regenerate ONLY the Instagram caption and Instagram hashtags.',
      PlatformKind.pinterest =>
        'Regenerate ONLY the Pinterest title, SEO description, hashtags, and suggested board id.',
    },
    VlmGenerationTarget.hashtagsOnly => switch (request.targetPlatform) {
      PlatformKind.instagram =>
        'Regenerate ONLY fresh Instagram hashtags matching the visuals and caption.',
      PlatformKind.pinterest =>
        'Regenerate ONLY fresh Pinterest hashtags matching the visuals, title, and description.',
      _ =>
        'Regenerate ONLY fresh Instagram and Pinterest hashtags matching the visuals and captions.',
    },
  };

  static String _styleInstruction(
    CaptionStylePreset preset,
  ) => switch (preset) {
    CaptionStylePreset.editorial =>
      'Editorial — refined magazine tone, observant and grounded, no hype or emoji clutter.',
    CaptionStylePreset.minimal =>
      'Minimal — crisp, sparse 1-2 short sentences with restrained punctuation.',
    CaptionStylePreset.storytelling =>
      'Storytelling — warm first-person mood, sensory details, natural narrative flow.',
    CaptionStylePreset.photojournalism =>
      'Photojournalism — factual, documentary, objective description of scene and light.',
    CaptionStylePreset.custom =>
      'Custom — follow the photographer context hint closely in a clean, natural voice.',
  };

  static String _languageRules(
    VlmGenerationRequest request,
    List<String> fields,
  ) {
    final locale = normalizeCaptionLanguageCode(request.localeCode) ?? 'en';
    if (request.platformLanguages.isEmpty) {
      return 'Language: ${_languageInstruction(locale)}.';
    }

    final rules = <String>[];
    for (final platform in PlatformKind.values) {
      final keys = fields.where((key) => key.startsWith('${platform.name}_'));
      if (keys.isEmpty) continue;
      final config =
          request.platformLanguages[platform] ??
          PlatformLanguageConfig(primaryLanguage: locale);
      final primary = _targetLanguage(config.primaryLanguage);
      if (!config.isBilingual) {
        rules.add('- ${keys.join(', ')}: use $primary only.');
        continue;
      }

      final secondary = _targetLanguage(config.secondaryLanguage!);
      for (final key in keys) {
        if (key.endsWith('_hashtags')) {
          rules.add(
            '- $key: include relevant hashtags in both $primary and $secondary.',
          );
        } else {
          final limit = key == 'pinterest_title'
              ? ' Keep the entire bilingual title under 100 characters.'
              : '';
          rules.add(
            '- $key: write $primary first, then $secondary in the same string, '
            'separated by exactly ${jsonEncode(config.bilingualSeparator)} (JSON notation).$limit',
          );
        }
      }
    }
    return rules.join('\n');
  }

  static String _targetLanguage(String code) {
    final base = code.split('-').first;
    final name = base == 'ru'
        ? 'Russian (Русский)'
        : defaultCaptionLanguages
              .where((option) => option.code == base)
              .firstOrNull
              ?.name;
    return name == null ? 'locale "$code"' : '$name [$code]';
  }

  static String _languageInstruction(String localeCode) =>
      switch (localeCode.toLowerCase().split(RegExp('[-_]')).first) {
        'ru' => 'Russian (Русский)',
        'en' || '' => 'English',
        final other => 'Locale "$other"',
      };

  static String _formatExifLines(List<ExifSummary> items) {
    final unique = <String>{};
    for (final exif in items) {
      final parts = <String>[];
      final camera = exif.cameraModel?.trim();
      if (camera != null && camera.isNotEmpty) parts.add(camera);
      final lens = exif.lensModel?.trim();
      if (lens != null && lens.isNotEmpty) parts.add(lens);
      final focal = exif.focalLengthMm;
      if (focal != null && focal > 0) {
        parts.add(
          focal == focal.roundToDouble()
              ? '${focal.round()}mm'
              : '${focal.toStringAsFixed(1)}mm',
        );
      }
      final aperture = exif.aperture;
      if (aperture != null && aperture > 0) {
        parts.add(
          aperture == aperture.roundToDouble()
              ? 'f/${aperture.round()}'
              : 'f/${aperture.toStringAsFixed(1)}',
        );
      }
      final iso = exif.iso;
      if (iso != null && iso > 0) parts.add('ISO $iso');
      if (parts.isNotEmpty) unique.add(parts.join(' · '));
    }
    return unique.join('; ');
  }

  static String _clipSingleLine(String input, int maxChars) {
    final compact = input.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (compact.length <= maxChars) return compact;
    return '${compact.substring(0, maxChars - 1)}…';
  }

  static String _toDataUrl(List<int> bytes) {
    final mime = _detectMime(bytes);
    return 'data:$mime;base64,${base64Encode(bytes)}';
  }

  static String _detectMime(List<int> bytes) {
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }
    return 'image/jpeg';
  }
}
