import 'dart:convert';

import 'package:finepost_domain/finepost_domain.dart';
import 'package:test/test.dart';

void main() {
  final en = PlatformLanguageConfig();
  final ru = PlatformLanguageConfig(primaryLanguage: ' RU ');
  final both = en.copyWith(secondaryLanguage: 'Ru');

  test('catalog and normalized BCP-47 tags preserve scripts and regions', () {
    expect(defaultCaptionLanguages.map((o) => o.code), [
      'en',
      'ru',
      'es',
      'de',
      'fr',
      'it',
      'pt',
      'uk',
      'ja',
      'zh',
    ]);
    expect(normalizeCaptionLanguageCode(' PT_br '), 'pt-br');
    expect(normalizeCaptionLanguageCode('zh-Hant-TW'), 'zh-hant-tw');
    expect(normalizeCaptionLanguageCode('es-419'), 'es-419');
    expect(isValidCaptionLanguageCode('nl'), isTrue);
    for (final tag in ['', 'e', 'english', '12', 'en+ru', 'ru--ru', 'en/GB']) {
      expect(isValidCaptionLanguageCode(tag), isFalse);
      expect(
        () => PlatformLanguageConfig(primaryLanguage: tag),
        throwsFormatException,
      );
    }
    expect(PlatformLanguageConfig.isStorageKey('en+en'), isFalse);
    expect(PlatformLanguageConfig.isStorageKey('en+ru+ja'), isFalse);
    expect(PlatformLanguageConfig.isStorageKey('zh-hant+en'), isTrue);
  });

  test('bilingual keys, display tags, separator and normalized equality', () {
    expect(ru.primaryLanguage, 'ru');
    expect(ru.storageKey, 'ru');
    expect(ru.displayTag, 'RU');
    expect(ru.isBilingual, isFalse);
    expect(ru.copyWith(secondaryLanguage: 'RU'), ru);
    expect(both.storageKey, 'en+ru');
    expect(both.displayTag, 'EN+RU');
    expect(both.isBilingual, isTrue);
    expect(both.bilingualSeparator, '\n\n');
    expect(both.copyWith(secondaryLanguage: null), en);
    final config = both.copyWith(bilingualSeparator: ' / ');
    expect(config, isNot(both));
    final loaded = PlatformLanguageConfig.fromJson(
      jsonDecode(jsonEncode(config)) as Map<String, Object?>,
    );
    expect(loaded, config);
    expect(loaded.hashCode, config.hashCode);
  });

  test(
    'caption variants are immutable, comparable, and round-trip nullable titles',
    () {
      final tags = ['#景色'];
      final variant = CaptionVariant(caption: '朝', title: '山', hashtags: tags);
      tags.clear();
      expect(variant.hashtags, ['#景色']);
      expect(() => variant.hashtags.clear(), throwsUnsupportedError);
      final loaded = CaptionVariant.fromJson(
        jsonDecode(jsonEncode(variant)) as Map<String, Object?>,
      );
      expect(loaded, variant);
      expect(loaded.hashCode, variant.hashCode);
      expect(loaded.copyWith(title: null).title, isNull);
      expect(loaded.copyWith(caption: '夕方').title, '山');
    },
  );

  test('switching from an inherited language preserves edits and routing', () {
    final draft = PlatformDraft(
      platform: PlatformKind.pinterest,
      accountId: 'pin',
      boardId: 'land',
      caption: 'Утро',
      title: 'Горы',
      hashtags: ['#лес'],
      enabled: true,
    );
    expect(draft.languageConfig, isNull);
    expect(draft.languageVariants, isEmpty);
    final empty = draft.switchLanguage(both, currentEffective: ru);
    expect(empty.languageVariants.keys, ['ru']);
    expect(empty.caption, isEmpty);
    expect(empty.title, isEmpty);
    expect(empty.hashtags, isEmpty);
    final edited = empty.copyWith(
      caption: 'Morning / Утро',
      title: 'Mountains',
      hashtags: ['#forest'],
    );
    final restored = edited.switchLanguage(ru);
    expect(restored.caption, draft.caption);
    expect(restored.title, draft.title);
    expect(restored.hashtags, draft.hashtags);
    expect(restored.boardId, draft.boardId);
    expect(restored.accountId, draft.accountId);
    expect(restored.enabled, isTrue);
    expect(restored.languageVariants['en+ru']!.caption, edited.caption);
    expect(restored.switchLanguage(both).hashtags, edited.hashtags);
    expect(restored.copyWith(languageConfig: null).languageConfig, isNull);
    expect(() => restored.languageVariants.clear(), throwsUnsupportedError);
    final reordered = restored.copyWith(
      languageVariants: Map.fromEntries(
        restored.languageVariants.entries.toList().reversed,
      ),
    );
    expect(reordered, restored);
    expect(reordered.hashCode, restored.hashCode);
  });

  test('fallback English and same-key changes never reload stale edits', () {
    final draft = PlatformDraft(
      platform: PlatformKind.telegram,
      caption: 'latest',
      languageVariants: {'en': CaptionVariant(caption: 'old')},
    );
    expect(draft.switchLanguage(en).caption, 'latest');
    expect(draft.switchLanguage(ru).switchLanguage(en).caption, 'latest');
  });

  test(
    'caption request keeps explicit platform languages independent of locale',
    () {
      final group = PostGroup(id: 'g');
      final languages = {
        PlatformKind.telegram: ru,
        PlatformKind.instagram: both,
      };
      final request = CaptionGenerationRequest(
        group: group,
        images: [],
        localeCode: 'de',
        platformLanguages: languages,
      );
      languages.clear();
      expect(request.localeCode, 'de');
      expect(request.platformLanguages[PlatformKind.telegram], ru);
      expect(request.platformLanguages[PlatformKind.instagram], both);
      expect(
        VlmGenerationRequest(group: group, images: []).platformLanguages,
        isEmpty,
      );
      expect(
        const AppSettings(localeCode: 'ru').defaultCaptionLanguages,
        isEmpty,
      );
    },
  );
}
