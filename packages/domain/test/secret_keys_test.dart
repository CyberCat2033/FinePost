import 'package:finepost_domain/finepost_domain.dart';
import 'package:test/test.dart';

void main() {
  const builders = {
    PlatformKind.telegram: [SecretKeys.telegramBotTokenFor],
    PlatformKind.instagram: [
      SecretKeys.instagramAccessTokenFor,
      SecretKeys.instagramSystemUserAccessTokenFor,
      SecretKeys.instagramAppSecretFor,
    ],
    PlatformKind.pinterest: [
      SecretKeys.pinterestAppSecretFor,
      SecretKeys.pinterestAccessTokenFor,
      SecretKeys.pinterestRefreshTokenFor,
    ],
  };

  test(
    'scoped keys are platform-specific and recognized alongside legacy keys',
    () {
      expect(SecretKeys.all, hasLength(12));
      expect(SecretKeys.all.every(SecretKeys.isSecretKey), isTrue);
      for (final id in ['a', 'User_1-A', 'a' * 64]) {
        final expected = {
          PlatformKind.telegram: ['telegram.account.$id.bot_token'],
          PlatformKind.instagram: [
            'instagram.account.$id.access_token',
            'instagram.account.$id.system_user_access_token',
            'instagram.account.$id.app_secret',
          ],
          PlatformKind.pinterest: [
            'pinterest.account.$id.app_secret',
            'pinterest.account.$id.access_token',
            'pinterest.account.$id.refresh_token',
          ],
        };
        for (final platform in PlatformKind.values) {
          final keys = SecretKeys.keysForAccount(platform, id);
          expect(keys, expected[platform]);
          expect(builders[platform]!.map((build) => build(id)), keys);
          expect(keys.every(SecretKeys.isSecretKey), isTrue);
        }
      }
    },
  );

  test('BYOK credentials have separate vault slots and Cloud has none', () {
    expect(SecretKeys.aiApiKeyFor(AiProviderPreset.local), 'ai.api_key');
    expect(
      SecretKeys.aiApiKeyFor(AiProviderPreset.openRouter),
      'ai.openrouter.api_key',
    );
    expect(
      SecretKeys.aiApiKeyFor(AiProviderPreset.custom),
      'ai.custom.api_key',
    );
    expect(SecretKeys.aiApiKeyFor(AiProviderPreset.finePostCloud), isNull);
    for (final key in [
      SecretKeys.aiApiKey,
      SecretKeys.openRouterApiKey,
      SecretKeys.customAiApiKey,
    ]) {
      expect(SecretKeys.all, contains(key));
      expect(SecretKeys.isSecretKey(key), isTrue);
    }
  });

  test('Instagram token slots are isolated by account and login mode', () {
    const login = InstagramAuthMode.instagramLogin;
    const suat = InstagramAuthMode.facebookBusinessSystemUser;
    expect(
      SecretKeys.instagramTokenFor(login),
      SecretKeys.instagramAccessToken,
    );
    expect(
      SecretKeys.instagramTokenFor(suat),
      SecretKeys.instagramSystemUserAccessToken,
    );
    expect(
      SecretKeys.instagramTokenForAccount('ig', login),
      SecretKeys.instagramAccessTokenFor('ig'),
    );
    expect(
      SecretKeys.instagramTokenForAccount('ig', suat),
      SecretKeys.instagramSystemUserAccessTokenFor('ig'),
    );
    for (final mode in InstagramAuthMode.values) {
      expect(
        SecretKeys.instagramTokenForAccount('other', mode),
        isNot(SecretKeys.instagramTokenForAccount('ig', mode)),
      );
      expect(
        () => SecretKeys.instagramTokenForAccount('bad.id', mode),
        throwsArgumentError,
      );
    }
  });

  test('all builders reject invalid account IDs without normalizing them', () {
    for (final id in ['', 'a.b', 'a b', ' a', 'a/', 'a\n', 'ü', 'a' * 65]) {
      for (final entry in builders.entries) {
        for (final build in entry.value) {
          expect(() => build(id), throwsArgumentError);
        }
        expect(
          () => SecretKeys.keysForAccount(entry.key, id),
          throwsArgumentError,
        );
      }
      expect(SecretKeys.isSecretKey('telegram.account.$id.bot_token'), isFalse);
    }
  });

  test('secret key recognition rejects malformed keys and wrong platforms', () {
    for (final key in [
      'telegram.account.a.access_token',
      'instagram.account.a.refresh_token',
      'pinterest.account.a.system_user_access_token',
      'pinterest.account.a.bot_token',
      'r2.account.a.access_key_id',
      'prefix.telegram.account.a.bot_token',
      'telegram.account.a.bot_token.extra',
      'instagram.account.a.access_token\n',
      'pinterest.account.a.app_secret ',
      'telegramXaccountXaXbot_token',
      'unknown',
    ]) {
      expect(SecretKeys.isSecretKey(key), isFalse, reason: key);
    }
  });
}
