import 'dart:convert';

import 'package:finepost_domain/finepost_domain.dart';

import 'prompt_builder.dart';
import 'video_frames.dart';

abstract final class VlmResponseParser {
  // Short local placeholders often occur in ordinary words and model IDs.
  static String _safeContent(String text, Iterable<String> secrets) {
    var safe = SecretSanitizer.redact(
      text,
      knownSecrets: secrets.where((key) => key.length >= 8),
    );
    for (final key in secrets.where(
      (key) => key.isNotEmpty && key.length < 8,
    )) {
      final token = RegExp('(?<![\\w-])${RegExp.escape(key)}(?![\\w-])');
      safe = safe.replaceAll(token, '[REDACTED]');
    }
    return safe;
  }

  static const int maxInstagramHashtags = 15;
  static const int maxPinterestHashtags = 10;
  static const int maxCaptionChars = 4000;
  static const int maxTitleChars = 200;
  static const int maxHashtagChars = 64;
  static const int maxRawHashtagTokens = 64;

  static VlmGenerationResult parseChatCompletion(
    Map<String, Object?> payload,
    VlmGenerationRequest request, {
    String? fallbackModel,
    AiProviderPreset providerPreset = AiProviderPreset.local,
    int durationMs = 0,
    int localVisionTokens = 0,
    Iterable<String> knownSecrets = const [],
  }) {
    final json = extractJsonObject(_completionText(payload));
    String safe(String value) => _safeContent(value, knownSecrets);
    // Redact after decoding so JSON escapes cannot hide echoed credentials.
    final drafts = _buildDrafts({
      for (final entry in json.entries)
        entry.key: switch (entry.value) {
          final String text => safe(text),
          final List<Object?> items => [
            for (final item in items) item is String ? safe(item) : item,
          ],
          final other => other,
        },
    }, request);
    final model = payload['model'];
    final modelUsed = safe(
      model is String && model.trim().isNotEmpty
          ? model.trim()
          : fallbackModel ?? '',
    );
    final tokens = _tokens(payload);
    return VlmGenerationResult(
      drafts: drafts,
      modelUsed: modelUsed.isEmpty ? null : modelUsed,
      hybridSceneBrief: request.hybridSceneBrief,
      usage: AiUsageMetrics(
        promptTokens: tokens.prompt,
        completionTokens: tokens.completion,
        totalTokens: tokens.total,
        localVisionTokens: localVisionTokens,
        durationMs: durationMs,
        usedHybridPipeline: request.hybridSceneBrief != null,
        providerPreset: providerPreset,
        modelUsed: modelUsed,
      ),
    );
  }

  static ({int prompt, int completion, int total}) _tokens(
    Map<String, Object?> payload,
  ) {
    final usage = payload['usage'];
    int? count(String key) {
      final value = usage is Map<String, Object?> ? usage[key] : null;
      return value is int && value >= 0 && value <= 0x7fffffff ? value : null;
    }

    final prompt = count('prompt_tokens') ?? 0;
    final completion = count('completion_tokens') ?? 0;
    return (
      prompt: prompt,
      completion: completion,
      total: count('total_tokens') ?? prompt + completion,
    );
  }

  static ({String brief, int tokens}) parseSceneBrief(
    Map<String, Object?> payload, {
    required Iterable<String> knownSecrets,
  }) {
    final text = _stripReasoningBlocks(_completionText(payload)).trim();
    if (text.isEmpty) {
      throw const VlmException(
        VlmErrorCode.emptyResponse,
        'Local vision returned an empty scene description',
      );
    }
    final lower = text.toLowerCase();
    if (lower.contains('data:image/') || lower.contains('image_url')) {
      throw const VlmException(
        VlmErrorCode.invalidResponse,
        'Local vision returned image data instead of a description',
      );
    }
    final safe = _safeContent(text, knownSecrets);
    return (
      brief: String.fromCharCodes(safe.runes.take(1200)).trimRight(),
      tokens: _tokens(payload).total,
    );
  }

  static String _completionText(Map<String, Object?> payload) {
    final choices = payload['choices'];
    if (choices is! List<Object?> || choices.isEmpty) {
      throw const VlmException(
        VlmErrorCode.invalidResponse,
        'AI response did not include any completion choices',
      );
    }
    final first = choices.first;
    if (first is! Map<String, Object?>) {
      throw const VlmException(
        VlmErrorCode.invalidResponse,
        'AI response choice had an unexpected format',
      );
    }
    if (first['finish_reason'] case final String reason
        when reason.toLowerCase() == 'length') {
      throw const VlmException(
        VlmErrorCode.invalidResponse,
        'AI response was truncated before completion',
      );
    }
    final message = first['message'];
    if (message is! Map<String, Object?>) {
      throw const VlmException(
        VlmErrorCode.invalidResponse,
        'AI response did not include a message object',
      );
    }
    final rawText = _extractContentText(message['content']);
    if (rawText.trim().isEmpty) {
      throw const VlmException(
        VlmErrorCode.emptyResponse,
        'AI returned an empty message',
      );
    }

    return rawText;
  }

  static Map<String, Object?> extractJsonObject(String rawText) {
    var cleaned = _stripReasoningBlocks(rawText).trim();
    cleaned = _stripOuterCodeFence(cleaned);

    final direct = _tryDecodeObject(cleaned);
    if (direct != null) return direct;

    // Some models surround the JSON object with short prose.
    final extracted = _sliceFirstBalancedObject(cleaned);
    if (extracted != null) {
      final decoded = _tryDecodeObject(extracted);
      if (decoded != null) return decoded;
    }

    throw const VlmException(
      VlmErrorCode.invalidResponse,
      'AI response did not contain a valid JSON object',
    );
  }

  static List<String> normalizeHashtags(Object? raw, {required int maxCount}) {
    final tokens = <String>[];
    if (raw is List<Object?>) {
      for (final entry in raw) {
        if (tokens.length >= maxRawHashtagTokens) break;
        if (entry is String) {
          _collectTagTokens(entry, tokens);
        }
      }
    } else if (raw is String) {
      _collectTagTokens(raw, tokens);
    }

    final seen = <String>{};
    final result = <String>[];
    for (final rawToken in tokens) {
      final cleaned = _cleanSingleTag(rawToken);
      if (cleaned == null) continue;
      final tag = '#$cleaned';
      if (seen.add(tag.toLowerCase())) {
        result.add(tag);
        if (result.length >= maxCount) break;
      }
    }
    return result;
  }

  static Map<PlatformKind, PlatformDraft> _buildDrafts(
    Map<String, Object?> json,
    VlmGenerationRequest request,
  ) {
    final group = request.group;
    final drafts = <PlatformKind, PlatformDraft>{};

    PlatformDraft existing(PlatformKind platform) =>
        group.drafts[platform] ??
        PlatformDraft(
          platform: platform,
          enabled: PlatformRules.isPlatformEligible(
            platform,
            hasMedia: group.mediaIds.isNotEmpty,
          ),
          boardId:
              platform == PlatformKind.pinterest && request.boards.isNotEmpty
              ? request.boards.first.id
              : null,
        );

    void validateBilingual(PlatformKind platform, String? value, String field) {
      final config = request.platformLanguages[platform];
      if (config == null || !config.isBilingual) return;
      final separator = config.bilingualSeparator;
      final parts = separator.isEmpty ? null : value?.split(separator);
      if (parts == null ||
          parts.length != 2 ||
          parts.any((part) => part.trim().isEmpty)) {
        throw VlmException(
          VlmErrorCode.invalidResponse,
          'AI response must contain two non-empty parts for "$field"',
        );
      }
    }

    void applyTelegram({required bool allowShortKeys}) {
      final prev = existing(PlatformKind.telegram);
      final caption = _readStrictString(json, <String>[
        'telegram_caption',
        if (allowShortKeys) 'caption',
      ], maxChars: maxCaptionChars);
      validateBilingual(PlatformKind.telegram, caption, 'telegram_caption');
      if (caption == null) {
        throw const VlmException(
          VlmErrorCode.emptyResponse,
          'AI response did not include a Telegram caption',
        );
      }
      drafts[PlatformKind.telegram] = prev.copyWith(caption: caption);
    }

    void applyInstagram({
      required bool allowShortKeys,
      required bool hashtagsOnly,
    }) {
      final prev = existing(PlatformKind.instagram);
      final caption = hashtagsOnly
          ? null
          : _readStrictString(json, <String>[
              'instagram_caption',
              if (allowShortKeys) 'caption',
            ], maxChars: maxCaptionChars);
      final tags = _readStrictHashtags(json, <String>[
        'instagram_hashtags',
        if (allowShortKeys) 'hashtags',
      ], maxCount: maxInstagramHashtags);
      if (hashtagsOnly) {
        if (tags == null || tags.isEmpty) {
          throw const VlmException(
            VlmErrorCode.emptyResponse,
            'AI response did not include usable Instagram hashtags',
          );
        }
        drafts[PlatformKind.instagram] = prev.copyWith(hashtags: tags);
        return;
      }
      validateBilingual(PlatformKind.instagram, caption, 'instagram_caption');
      if (caption == null) {
        throw const VlmException(
          VlmErrorCode.emptyResponse,
          'AI response did not include an Instagram caption',
        );
      }
      drafts[PlatformKind.instagram] = prev.copyWith(
        caption: caption,
        hashtags: tags ?? prev.hashtags,
      );
    }

    void applyPinterest({
      required bool allowShortKeys,
      required bool hashtagsOnly,
    }) {
      final prev = existing(PlatformKind.pinterest);
      final title = hashtagsOnly
          ? null
          : _readStrictString(json, <String>[
              'pinterest_title',
              if (allowShortKeys) 'title',
            ], maxChars: maxTitleChars);
      final description = hashtagsOnly
          ? null
          : _readStrictString(json, <String>[
              'pinterest_description',
              if (allowShortKeys) 'description',
              if (allowShortKeys) 'caption',
            ], maxChars: maxCaptionChars);
      final tags = _readStrictHashtags(json, <String>[
        'pinterest_hashtags',
        if (allowShortKeys) 'hashtags',
      ], maxCount: maxPinterestHashtags);
      final boardId = hashtagsOnly
          ? null
          : _readStrictBoardId(json, <String>[
              'suggested_board_id',
              if (allowShortKeys) 'board_id',
            ], request.boards);

      if (hashtagsOnly) {
        if (tags == null || tags.isEmpty) {
          throw const VlmException(
            VlmErrorCode.emptyResponse,
            'AI response did not include usable Pinterest hashtags',
          );
        }
        drafts[PlatformKind.pinterest] = prev.copyWith(hashtags: tags);
        return;
      }
      validateBilingual(PlatformKind.pinterest, title, 'pinterest_title');
      validateBilingual(
        PlatformKind.pinterest,
        description,
        'pinterest_description',
      );
      if (title == null && description == null) {
        throw const VlmException(
          VlmErrorCode.emptyResponse,
          'AI response did not include Pinterest copy',
        );
      }
      drafts[PlatformKind.pinterest] = prev.copyWith(
        title: title ?? prev.title,
        caption: description ?? prev.caption,
        hashtags: tags ?? prev.hashtags,
        boardId: boardId ?? prev.boardId,
      );
    }

    switch (request.target) {
      case VlmGenerationTarget.allPlatforms:
        applyTelegram(allowShortKeys: false);
        if (VlmPromptBuilder.hasVisualTargets(request)) {
          applyInstagram(allowShortKeys: false, hashtagsOnly: false);
          applyPinterest(allowShortKeys: false, hashtagsOnly: false);
        }
      case VlmGenerationTarget.singlePlatform:
        switch (request.targetPlatform!) {
          case PlatformKind.telegram:
            applyTelegram(allowShortKeys: true);
          case PlatformKind.instagram:
            applyInstagram(allowShortKeys: true, hashtagsOnly: false);
          case PlatformKind.pinterest:
            applyPinterest(allowShortKeys: true, hashtagsOnly: false);
        }
      case VlmGenerationTarget.hashtagsOnly:
        if (request.targetPlatform == PlatformKind.instagram) {
          applyInstagram(allowShortKeys: true, hashtagsOnly: true);
        } else if (request.targetPlatform == PlatformKind.pinterest) {
          applyPinterest(allowShortKeys: true, hashtagsOnly: true);
        } else {
          applyInstagram(allowShortKeys: false, hashtagsOnly: true);
          applyPinterest(allowShortKeys: false, hashtagsOnly: true);
        }
    }

    if (drafts.isEmpty) {
      throw const VlmException(
        VlmErrorCode.emptyResponse,
        'AI response did not contain usable draft fields',
      );
    }

    return drafts;
  }

  /// Linear-time removal of Qwen/DeepSeek `<think>...</think>` and Gemma 4
  /// `<|channel>thought...<channel|>` reasoning spans. Any unclosed reasoning
  /// tag fails immediately so internal reasoning JSON is never accepted.
  static String _stripReasoningBlocks(String input) {
    final lower = input.toLowerCase();
    final out = StringBuffer();
    var cursor = 0;

    while (cursor < input.length) {
      final thinkIdx = lower.indexOf('<think>', cursor);
      final gemmaIdx = lower.indexOf('<|channel>thought', cursor);

      final int nextStart;
      final String closeTag;
      final int openLen;

      if (thinkIdx == -1 && gemmaIdx == -1) {
        out.write(input.substring(cursor));
        break;
      } else if (thinkIdx != -1 && (gemmaIdx == -1 || thinkIdx < gemmaIdx)) {
        nextStart = thinkIdx;
        closeTag = '</think>';
        openLen = '<think>'.length;
      } else {
        nextStart = gemmaIdx;
        closeTag = '<channel|>';
        openLen = '<|channel>thought'.length;
      }

      out.write(input.substring(cursor, nextStart));
      final closeIdx = lower.indexOf(closeTag, nextStart + openLen);
      if (closeIdx == -1) {
        throw const VlmException(
          VlmErrorCode.invalidResponse,
          'AI response was truncated inside a reasoning block',
        );
      }
      cursor = closeIdx + closeTag.length;
    }

    return out.toString();
  }

  static String _stripOuterCodeFence(String input) {
    if (!input.startsWith('```')) return input;
    final firstNewline = input.indexOf('\n');
    if (firstNewline == -1) return input;
    final closing = input.lastIndexOf('```');
    if (closing <= firstNewline) return input;
    return input.substring(firstNewline + 1, closing).trim();
  }

  static String? _readStrictString(
    Map<String, Object?> map,
    List<String> keys, {
    required int maxChars,
  }) {
    for (final key in keys) {
      if (!map.containsKey(key) || map[key] == null) continue;
      final value = map[key];
      if (value is! String) {
        throw VlmException(
          VlmErrorCode.invalidResponse,
          'AI returned a non-text value for "$key"',
        );
      }
      final trimmed = value.trim();
      if (trimmed.isEmpty) return null;
      return trimmed.length <= maxChars
          ? trimmed
          : trimmed.substring(0, maxChars).trimRight();
    }
    return null;
  }

  static List<String>? _readStrictHashtags(
    Map<String, Object?> map,
    List<String> keys, {
    required int maxCount,
  }) {
    for (final key in keys) {
      if (!map.containsKey(key) || map[key] == null) continue;
      final value = map[key];
      if (value is String) {
        return normalizeHashtags(value, maxCount: maxCount);
      }
      if (value is List<Object?>) {
        for (final entry in value) {
          if (entry is! String) {
            throw VlmException(
              VlmErrorCode.invalidResponse,
              'AI returned an invalid hashtag entry for "$key"',
            );
          }
        }
        return normalizeHashtags(value, maxCount: maxCount);
      }
      throw VlmException(
        VlmErrorCode.invalidResponse,
        'AI returned an invalid hashtag list for "$key"',
      );
    }
    return null;
  }

  static String? _readStrictBoardId(
    Map<String, Object?> map,
    List<String> keys,
    List<PinterestBoard> boards,
  ) {
    for (final key in keys) {
      if (!map.containsKey(key) || map[key] == null) continue;
      final value = map[key];
      if (value is! String) {
        throw VlmException(
          VlmErrorCode.invalidResponse,
          'AI returned an invalid board value for "$key"',
        );
      }
      return _resolveBoardId(value, boards);
    }
    return null;
  }

  static String? _resolveBoardId(
    String candidateRaw,
    List<PinterestBoard> boards,
  ) {
    if (boards.isEmpty) return null;
    final candidate = candidateRaw.trim();
    if (candidate.isEmpty) return null;
    final lower = candidate.toLowerCase();
    if (lower == 'null' || lower == 'none' || lower == 'board_id_or_null') {
      return null;
    }
    for (final board in boards) {
      if (board.id == candidate) return board.id;
    }
    for (final board in boards) {
      if (board.name.trim().toLowerCase() == lower) return board.id;
    }
    return null;
  }

  static String _extractContentText(Object? content) {
    if (content is String) return content;
    if (content is List<Object?>) {
      final buf = StringBuffer();
      for (final part in content) {
        if (part is Map<String, Object?>) {
          final text = part['text'];
          if (text is String) buf.write(text);
        } else if (part is String) {
          buf.write(part);
        }
      }
      return buf.toString();
    }
    return '';
  }

  static void _collectTagTokens(String input, List<String> out) {
    var start = -1;
    for (var i = 0; i <= input.length; i++) {
      final isDelim = i == input.length || _isTagDelimiter(input.codeUnitAt(i));
      if (isDelim) {
        if (start != -1) {
          out.add(input.substring(start, i));
          if (out.length >= maxRawHashtagTokens) return;
          start = -1;
        }
      } else {
        start = start == -1 ? i : start;
      }
    }
  }

  static bool _isTagDelimiter(int code) =>
      code <= 0x20 || code == 0x2C /* , */ || code == 0x3B /* ; */;

  static String? _cleanSingleTag(String raw) {
    var start = 0;
    var end = raw.length;
    while (start < end && _isEdgePunctOrHash(raw.codeUnitAt(start))) {
      start++;
    }
    while (end > start && _isEdgePunct(raw.codeUnitAt(end - 1))) {
      end--;
    }
    if (start >= end) return null;
    final slice = raw.substring(start, end);
    if (slice.length > maxHashtagChars) {
      return slice.substring(0, maxHashtagChars);
    }
    return slice;
  }

  static bool _isEdgePunct(int code) => switch (code) {
    0x20 ||
    0x09 ||
    0x0A ||
    0x0D ||
    0x2C || // ,
    0x2E || // .
    0x3B || // ;
    0x3A || // :
    0x21 || // !
    0x3F || // ?
    0x28 || // (
    0x29 || // )
    0x5B || // [
    0x5D || // ]
    0x22 || // "
    0x27 => true, // '
    _ => false,
  };

  static bool _isEdgePunctOrHash(int code) =>
      code == 0x23 || _isEdgePunct(code);

  static Map<String, Object?>? _tryDecodeObject(String source) {
    try {
      final decoded = jsonDecode(source);
      if (decoded is Map<String, Object?>) return decoded;
    } on FormatException {
      return null;
    }
    return null;
  }

  static String? _sliceFirstBalancedObject(String input) {
    var start = -1;
    var depth = 0;
    var inString = false;
    var escaped = false;
    for (var i = 0; i < input.length; i++) {
      final code = input.codeUnitAt(i);
      if (inString) {
        if (escaped) {
          escaped = false;
        } else if (code == 0x5C /* \ */ ) {
          escaped = true;
        } else if (code == 0x22 /* " */ ) {
          inString = false;
        }
        continue;
      }
      if (code == 0x22 /* " */ ) {
        inString = true;
      } else if (code == 0x7B /* { */ ) {
        if (depth == 0) start = i;
        depth++;
      } else if (code == 0x7D /* } */ && depth > 0) {
        depth--;
        if (depth == 0 && start != -1) {
          return input.substring(start, i + 1);
        }
      }
    }
    return null;
  }
}
