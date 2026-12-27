import 'dart:convert';
import 'dart:io';

import 'package:finepost_storage/finepost_storage.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  late Directory dir;
  late SqliteWorkspaceRepository repo;
  late Database db;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('ai-settings-');
    final path = '${dir.path}/workspace.sqlite';
    repo = SqliteWorkspaceRepository.open(databasePath: path);
    db = sqlite3.open(path);
  });
  tearDown(() async {
    db.dispose();
    await repo.close();
    dir.deleteSync(recursive: true);
  });

  void put(String key, String json) => db.execute(
    'INSERT OR REPLACE INTO app_settings(key,value_json) VALUES (?,?)',
    [key, json],
  );

  const local = AppSettings(
    aiBaseUrl: 'http://localhost:9000/v1',
    aiModel: 'my-local-model',
    localeCode: 'ru',
  );
  const configured = AppSettings(
    aiBaseUrl: 'http://localhost:9000/v1',
    aiModel: 'my-local-model',
    localeCode: 'ru',
    aiProviderPreset: AiProviderPreset.openRouter,
    openRouterModel: 'vendor/writer',
    openRouterCustomSupportsVision: false,
    customAiBaseUrl: 'https://models.example/v1',
    customAiModel: 'alternate',
    customAiSupportsVision: false,
    aiHybridEnabled: true,
    aiLocalVisionModel: 'my-vision-model',
    aiCloudImagePrivacyAccepted: true,
  );

  test('legacy rows keep the original Local endpoint and model', () async {
    put('aiBaseUrl', jsonEncode(local.aiBaseUrl));
    put('aiModel', jsonEncode(local.aiModel));
    put('localeCode', '"ru"');
    final restored = await repo.loadSettings();
    expect(restored, local);
    expect(resolveAiRoute(restored).activeModel, local.aiModel);
    expect(restored.aiCloudImagePrivacyAccepted, isFalse);
    await repo.saveSettings(restored);
    expect(await repo.loadSettings(), local);
  });

  test('all routes retain inactive provider settings across restart', () async {
    for (final preset in AiProviderPreset.values) {
      final settings = configured.copyWith(aiProviderPreset: preset);
      await repo.saveSettings(settings);
      await repo.close();
      repo.reopenAfterUpdateFailure();
      expect(await repo.loadSettings(), settings);
      final rows = db.select('SELECT key,value_json FROM app_settings');
      final stored = {
        for (final row in rows) row['key'] as String: row['value_json'],
      };
      expect(stored['aiProviderPreset'], jsonEncode(preset.name));
      expect(stored.keys.any(SecretKeys.isSecretKey), isFalse);
    }
    final empty = configured.copyWith(customAiBaseUrl: '');
    await repo.saveSettings(empty);
    expect(await repo.loadSettings(), empty);
  });

  test(
    'bad JSON, types, and unknown presets fall back field by field',
    () async {
      await repo.saveSettings(configured);
      put('aiProviderPreset', '"unknown"');
      expect(
        await repo.loadSettings(),
        configured.copyWith(aiProviderPreset: AiProviderPreset.local),
      );
      for (final invalid in ['{', 'null', '[]', '123']) {
        for (final key in [
          'aiProviderPreset',
          'openRouterModel',
          'openRouterCustomSupportsVision',
          'customAiBaseUrl',
          'customAiModel',
          'customAiSupportsVision',
          'aiHybridEnabled',
          'aiLocalVisionModel',
          'aiCloudImagePrivacyAccepted',
        ]) {
          put(key, invalid);
        }
        expect(await repo.loadSettings(), local);
      }
      put('aiCloudImagePrivacyAccepted', '"true"');
      put('customAiBaseUrl', '"https://user:pass@remote.example/v1"');
      put('openRouterModel', jsonEncode(SecretKeys.openRouterApiKey));
      put('customAiModel', jsonEncode('sk-${'x' * 24}'));
      expect(await repo.loadSettings(), local);
    },
  );

  test('unsafe Custom URLs are rejected before replacing settings', () async {
    await repo.saveSettings(local);
    for (final url in [
      'https://user:pass@remote.example/v1',
      'https://remote.example/v1?x=y',
      'https://remote.example/v1#part',
      'https://remote.example/v1?',
      'https://remote.example/v1#',
      'http://[bad',
      'http://models.example/v1',
    ]) {
      await expectLater(
        repo.saveSettings(configured.copyWith(customAiBaseUrl: url)),
        throwsFormatException,
      );
      expect(await repo.loadSettings(), local);
    }
  });

  test(
    'both endpoints and every model reject invalid metadata on write and load',
    () async {
      const remote = 'http://remote.example/v1';
      await expectLater(
        repo.saveSettings(local.copyWith(aiBaseUrl: remote)),
        throwsFormatException,
      );
      put('aiBaseUrl', jsonEncode(remote));
      put('customAiBaseUrl', jsonEncode(remote));
      for (final id in [
        'x y',
        'line\nbreak',
        'bad\u0000id',
        'ghp_${'x' * 24}',
      ]) {
        for (final unsafe in [
          local.copyWith(aiModel: id),
          local.copyWith(openRouterModel: id),
          local.copyWith(customAiModel: id),
          local.copyWith(aiLocalVisionModel: id),
        ]) {
          await expectLater(repo.saveSettings(unsafe), throwsFormatException);
        }
        put('aiModel', jsonEncode(id));
        expect(await repo.loadSettings(), const AppSettings());
      }
    },
  );

  test('a legacy default true cannot authorize an unknown model', () async {
    put('openRouterModel', '"vendor/unknown"');
    put('openRouterCustomSupportsVision', 'true');
    final settings = await repo.loadSettings();
    expect(settings.openRouterCustomSupportsVision, isFalse);
    final optedIn = settings.copyWith(openRouterCustomSupportsVision: true);
    await repo.saveSettings(optedIn);
    expect(await repo.loadSettings(), optedIn);
    put('openRouterModel', '"another/model"');
    expect((await repo.loadSettings()).openRouterCustomSupportsVision, isFalse);
  });

  test('vault names and raw API keys cannot enter app_settings', () async {
    await repo.saveSettings(local);
    for (final value in [
      SecretKeys.openRouterApiKey,
      SecretKeys.customAiApiKey,
      'sk-or-v1-${'x_9-' * 4}',
      'sk-${'z_7-' * 5}',
    ]) {
      for (final unsafe in [
        configured.copyWith(openRouterModel: value),
        configured.copyWith(customAiModel: value),
        configured.copyWith(aiLocalVisionModel: value),
        configured.copyWith(customAiBaseUrl: value),
        if (value.startsWith('sk-'))
          configured.copyWith(
            customAiBaseUrl: 'https://remote.example/$value/v1',
          ),
      ]) {
        await expectLater(repo.saveSettings(unsafe), throwsFormatException);
      }
      expect(await repo.loadSettings(), local);
      expect(
        db.select(
          'SELECT * FROM app_settings WHERE key=? OR instr(value_json,?)>0',
          [value, value],
        ),
        isEmpty,
      );
    }
  });
}
