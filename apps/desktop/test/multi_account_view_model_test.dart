import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:finepost_desktop/src/app.dart'
    show telegramDestination, telegramJobConfig;
import 'package:finepost_desktop/src/state/studio_view_model.dart';
import 'package:finepost_storage/finepost_storage.dart';
import 'package:flutter_test/flutter_test.dart';
// Use the storage adapter's SQLite dependency to create the pre-upgrade file.
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart';

const _tg = PlatformKind.telegram;
const _ig = PlatformKind.instagram;
const _pin = PlatformKind.pinterest;

String _marker() {
  final random = Random.secure();
  return List.generate(24, (_) => random.nextInt(256)).join();
}

class _Publisher extends Fake implements PlatformPublisher {
  _Publisher(this.kind, {this.failFirst, this.detail, this.errorCode});

  final String? errorCode;

  final bool? failFirst;
  final String? detail;

  @override
  final PlatformKind kind;
  final jobs = <PublishJob>[];
  final sent = <PublishTargetState>[];

  @override
  Future<PlatformPublishResult> publish(
    PublishJob job,
    CancelToken cancelToken, {
    PublishProgressCallback? onProgress,
  }) async {
    jobs.add(job);
    sent.add(job.targets[kind]!);
    final fail = (failFirst ?? kind == _ig) && sent.length == 1;
    return PlatformPublishResult(
      platform: kind,
      status: fail ? PublishTargetStatus.failed : PublishTargetStatus.published,
      detail: detail,
      errorCode: fail ? errorCode : null,
      remotePostId: fail ? null : 'post-${sent.length}',
    );
  }
}

class _Catalog implements PinterestBoardCatalog {
  final requests = <String, Completer<List<PinterestBoard>>>{};
  final tokens = <String, CancelToken?>{};
  @override
  Future<List<PinterestBoard>> listBoards({
    String? accountId,
    CancelToken? cancelToken,
  }) {
    tokens[accountId!] = cancelToken;
    return (requests[accountId] = Completer<List<PinterestBoard>>()).future;
  }
}

class _RefreshingCatalog implements PinterestBoardCatalog {
  late StudioViewModel vm;
  final ready = Completer<void>();
  @override
  Future<List<PinterestBoard>> listBoards({
    String? accountId,
    CancelToken? cancelToken,
  }) async {
    await ready.future;
    await vm.handlePinterestTokenRefreshed(
      accountId: accountId,
      accessToken: _marker(),
    );
    return const [PinterestBoard(id: 'live', name: 'Live')];
  }
}

class _Tester extends Fake implements ServiceConnectionTester {
  @override
  Future<ConnectionCheckResult> testTelegram({
    required String botToken,
    String channelId = '',
  }) async => ConnectionCheckResult(
    ok: botToken.isNotEmpty && ['@film', '@unlinked'].contains(channelId),
    messageSafe: '',
    metadata: {
      'botUsername': 'studio',
      'channelTitle': 'Film',
      if (channelId == '@film') 'discussionGroupId': '-42',
    },
  );

  @override
  Future<ConnectionCheckResult> testInstagram({
    required String accessToken,
    String userId = '',
    InstagramAuthMode authMode = InstagramAuthMode.instagramLogin,
  }) async => ConnectionCheckResult(
    ok: accessToken.isNotEmpty,
    messageSafe: '',
    metadata: {
      'instagramUserId': userId.isEmpty ? '45' : userId,
      'username': 'portraits',
    },
  );

  @override
  Future<ConnectionCheckResult> testPinterest({
    String accessToken = '',
    String appId = '',
    String appSecret = '',
    bool standardAccess = false,
  }) async => ConnectionCheckResult(
    ok: accessToken.isNotEmpty,
    messageSafe: '',
    metadata: {'username': 'pins'},
  );
}

final _frame = File('assets/demo/autumn1.png');
final _digest = sha256.convert(_frame.readAsBytesSync()).toString();

Future<void> _photo(SqliteWorkspaceRepository repo) => repo.replaceWorkspace(
  mediaItems: [
    MediaItem(
      id: 'photo',
      sourcePath: _frame.path,
      fileName: 'autumn1.png',
      sha256: _digest,
    ),
  ],
  groups: [
    PostGroup(
      id: 'post',
      title: 'Film',
      mediaIds: ['photo'],
      drafts: {
        for (final p in [_tg, _ig])
          p: PlatformDraft(platform: p, enabled: true),
      },
    ),
  ],
);

class _FaultVault implements SecretVault {
  final values = <String, String>{};
  final writes = <String>[];
  String? fail;
  bool discardWrites = false;

  @override
  String get backendName => 'Test';

  @override
  Future<bool> containsKey(String key) async => values.containsKey(key);

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    writes.add(key);
    if (key == fail) throw StateError('Storage unavailable');
    if (!discardWrites) values[key] = value;
  }

  @override
  Future<void> delete(String key) async => values.remove(key);
}

void main() {
  test(
    'Legacy retry revocation uses the resolved account generation',
    () async {
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      await _photo(repo);
      final now = DateTime.utc(2026);
      await repo.savePublishRun(
        PublishRun(
          id: 'legacy',
          groupId: 'post',
          photoCount: 1,
          createdAt: now,
          targets: {
            _ig: PublishTargetState(
              platform: _ig,
              destinationId: '123',
              status: PublishTargetStatus.failed,
              updatedAt: now,
            ),
          },
        ),
      );
      final ig = _Publisher(_ig, errorCode: 'ig_token_revoked');
      final vm = StudioViewModel(
        repository: repo,
        publishEngine: PublishEngine(publishers: {_ig: ig}),
      );
      addTearDown(vm.dispose);
      await vm.hydrate();
      vm.setInstagramConfig(userId: '123');
      final original = vm.defaultAccountFor(_ig)!;
      final other = vm.addAccount(platform: _ig, label: 'Temporary');
      await vm.deleteAccount(other.id);
      expect(
        vm.secretGeneration(ConnectionServiceKind.instagram),
        isNot(vm.accountSecretGeneration(original.id)),
      );
      await vm.retryHistoryRun('legacy');
      expect(ig.sent.single.accountId, original.id);
      expect(
        vm.accountConnectionResult(original.id)?.metadata['code'],
        'ig_token_revoked',
      );
      await vm.flushPersistence();
    },
  );

  test(
    'Migration keeps the global credential on SQLite or read-back failure',
    () async {
      for (final failSqlite in [true, false]) {
        final repo = SqliteWorkspaceRepository.inMemory();
        addTearDown(repo.close);
        const key = SecretKeys.pinterestAccessToken;
        final value = _marker();
        final vault = _FaultVault()
          ..values[key] = value
          ..discardWrites = !failSqlite;
        final vm = StudioViewModel(
          repository: repo,
          secretVaultFactory: () async {
            // Workspace reads have completed. Fail the subsequent account insert.
            if (failSqlite) await repo.close();
            return vault;
          },
        );
        addTearDown(vm.dispose);
        await vm.hydrate();
        expect(vm.latestNotice?.kind, StudioNoticeKind.persistenceError);
        expect(await vault.read(key) == value, isTrue);
        if (failSqlite) {
          expect(vm.accountsFor(_pin), isEmpty);
        } else {
          expect(vault.writes, [
            SecretKeys.pinterestAccessTokenFor('pin_default'),
          ]);
          expect((await repo.loadAccounts()).single.id, 'pin_default');
        }
      }
    },
  );

  test(
    'Pinterest rotation writes refresh first and reports either vault failure',
    () async {
      final vault = _FaultVault();
      final vm = StudioViewModel(secretVault: vault, loadDemoData: false);
      addTearDown(vm.dispose);
      final account = vm.addAccount(platform: _pin, label: 'Film');
      final access = SecretKeys.pinterestAccessTokenFor(account.id);
      final refresh = SecretKeys.pinterestRefreshTokenFor(account.id);
      final old = {access: _marker(), refresh: _marker()};
      vault.values.addAll(old);
      for (final key in [refresh, access]) {
        vault.fail = key;
        vault.writes.clear();
        await expectLater(
          vm.handlePinterestTokenRefreshed(
            accountId: account.id,
            accessToken: _marker(),
            refreshToken: _marker(),
            expiresAt: DateTime.utc(2028),
          ),
          throwsStateError,
        );
        expect(
          vault.writes,
          key == refresh ? [refresh] : [refresh, access, refresh],
        );
        expect(old.keys.every((k) => vault.values[k] == old[k]), isTrue);
        expect(vm.accountById(account.id)!.sessionExpiresAt, isEmpty);
      }
    },
  );

  test('Legacy board IDs never authorize a Pinterest account', () async {
    for (final ids in <List<String>>[
      [],
      ['other'],
      ['pin_default', 'other'],
      ['pin_default'],
    ]) {
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      await _photo(repo);
      final group = (await repo.loadGroups()).single;
      await repo.saveGroup(
        group.copyWith(
          drafts: {
            _pin: PlatformDraft(
              platform: _pin,
              enabled: true,
              boardId: 'edited',
            ),
          },
        ),
      );
      for (final id in ids) {
        await repo.saveAccount(
          PlatformAccount(id: id, platform: _pin, isDefault: id == 'other'),
        );
      }
      final now = DateTime.utc(2026);
      await repo.savePublishRun(
        PublishRun(
          id: 'legacy',
          groupId: group.id,
          photoCount: 1,
          createdAt: now,
          targets: {
            _pin: PublishTargetState(
              platform: _pin,
              destinationId: 'board7',
              status: PublishTargetStatus.failed,
              updatedAt: now,
            ),
          },
        ),
      );
      final pin = _Publisher(_pin);
      final vm = StudioViewModel(
        repository: repo,
        publishEngine: PublishEngine(publishers: {_pin: pin}),
      );
      addTearDown(vm.dispose);
      await vm.hydrate();
      await vm.retryHistoryRun('legacy');
      await vm.flushPersistence();
      if (ids.singleOrNull == 'pin_default') {
        expect(pin.sent.single.accountId, 'pin_default');
        expect(pin.sent.single.boardId, 'board7');
      } else {
        expect(pin.sent, isEmpty);
        expect(
          vm.publishRunFor(group.id)!.targets[_pin]!.errorCode,
          'ambiguous_legacy_target',
        );
      }
    }
  });

  test(
    'Legacy Telegram comment retries keep raw addresses and matching discussions',
    () async {
      for (final address in ['@film', '-1001122']) {
        final repo = SqliteWorkspaceRepository.inMemory();
        addTearDown(repo.close);
        final now = DateTime.utc(2026);
        final group = PostGroup(
          id: 'text',
          drafts: {_tg: PlatformDraft(platform: _tg, enabled: true)},
        );
        await repo.saveGroup(group);
        await repo.saveSettings(
          AppSettings(
            telegramChannelId: address,
            telegramDiscussionGroupId: '-42',
          ),
        );
        await repo.createPublishRun(
          PublishRun(
            id: 'legacy',
            groupId: group.id,
            createdAt: now,
            targets: {
              _tg: PublishTargetState(
                platform: _tg,
                destinationId: address,
                remotePostId: '7',
                status: PublishTargetStatus.partialFailed,
                updatedAt: now,
                commentStatus: CommentDeliveryStatus.failed,
              ),
            },
          ),
          snapshot: PublishedPostSnapshot(
            runId: 'legacy',
            capturedAt: now,
            targets: {
              _tg: PublishedTargetSnapshot(
                platform: _tg,
                destinationId: address,
                tgAttachOriginals: true,
              ),
            },
          ),
        );
        final tg = _Publisher(_tg, failFirst: true);
        final vm = StudioViewModel(
          repository: repo,
          publishEngine: PublishEngine(publishers: {_tg: tg}),
        );
        addTearDown(vm.dispose);
        await vm.hydrate();
        vm.addTelegramChannel(
          accountId: 'tg_default',
          channelId: '@other',
          makeDefault: true,
        );
        await vm.retryHistoryRun('legacy');
        final job = tg.jobs.single;
        final t = job.targets[_tg]!;
        expect(t.effectiveRemotePostIds, ['7']);
        expect(t.accountId, 'tg_default');
        expect(t.destinationAddress, address);
        for (final target in [t, t.copyWith(destinationId: null)]) {
          final config = await telegramJobConfig(
            vm,
            PublishJob(
              runId: job.runId,
              group: job.group,
              mediaItems: job.mediaItems,
              targets: {_tg: target},
            ),
          );
          expect(config.channelId, address);
          expect(config.discussionGroupId, '-42');
        }
        await vm.flushPersistence();
      }
    },
  );

  for (final strip in [true, false]) {
    test(
      'Retry restores GPS=$strip and blocks changed Instagram ID and mode',
      () async {
        final repo = SqliteWorkspaceRepository.inMemory();
        addTearDown(repo.close);
        await _photo(repo);
        final ig = _Publisher(_ig);
        final engine = PublishEngine(publishers: {_ig: ig});
        final first = StudioViewModel(repository: repo, publishEngine: engine);
        await first.hydrate();
        const unified = InstagramAuthMode.facebookBusinessSystemUser;
        final original = first.addAccount(
          platform: _ig,
          label: 'Original',
          instagramAuthMode: unified,
          externalId: '123',
        );
        first.togglePlatform(_tg);
        first.setStripGps(strip);
        await first.publishActiveGroup();
        await first.flushPersistence();
        first.dispose();
        final run = (await repo.loadPublishHistory()).single;
        final snapshot = (await repo.loadPublishSnapshot(run.id))!;
        expect(snapshot.stripGps, strip);
        expect(snapshot.targets[_ig]!.destinationAddress, '123');
        expect(snapshot.targets[_ig]!.instagramAuthMode, unified);
        expect(run.targets[_ig]!.destinationAddress, '123');
        expect(run.targets[_ig]!.instagramAuthMode, unified);
        final vm = StudioViewModel(repository: repo, publishEngine: engine);
        addTearDown(vm.dispose);
        await vm.hydrate();
        vm.setStripGps(!strip);
        for (final changed in [
          original.copyWith(externalId: '456'),
          original.copyWith(
            instagramAuthMode: InstagramAuthMode.instagramLogin,
          ),
        ]) {
          vm.updateAccount(changed);
          await vm.retryHistoryRun(run.id);
          expect(ig.jobs, hasLength(1));
          expect(
            vm.publishRunFor('post')!.targets[_ig]!.errorCode,
            'ig_target_account_mismatch',
          );
        }
        vm.updateAccount(original);
        await vm.publishActiveGroup(retryFailedOnly: true);
        expect(ig.jobs, hasLength(2));
        expect(ig.jobs.last.group.stripGps, strip);
        expect(vm.activeGroup.stripGps, !strip);
        await vm.flushPersistence();
      },
    );
  }

  test(
    'legacy SUAT migrates to its own account key and ignores Login refreshes',
    () async {
      const mode = InstagramAuthMode.facebookBusinessSystemUser;
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      await repo.saveSettings(
        const AppSettings(instagramAuthMode: mode, instagramUserId: '123'),
      );
      final token = _marker();
      final vault = InMemorySecretVault();
      await vault.write(SecretKeys.instagramTokenFor(mode), token);
      final vm = StudioViewModel(
        repository: repo,
        secretVault: vault,
        connectionTester: _Tester(),
      );
      addTearDown(vm.dispose);
      await vm.hydrate();
      final work = vm.defaultAccountFor(_ig)!;
      expect(work.instagramAuthMode, mode);
      expect((await repo.loadAccounts()).single.instagramAuthMode, mode);
      expect(
        await vault.containsKey(SecretKeys.instagramTokenFor(mode)),
        isFalse,
      );
      final personal = vm.addAccount(
        platform: _ig,
        label: 'Personal',
        makeDefault: true,
      );
      await vm.saveSecret(
        SecretKeys.instagramAccessTokenFor(personal.id),
        _marker(),
      );
      await vm.handleInstagramTokenRefreshed(
        _marker(),
        DateTime.utc(2027),
        accountId: work.id,
      );
      expect(vm.accountById(work.id)!.sessionExpiresAt, isEmpty);
      expect(
        await vm.readAccountSecret(work, SecretKeys.instagramTokenFor(mode)) ==
            token,
        isTrue,
      );
      expect(
        await vm.readAccountSecret(work, SecretKeys.instagramAccessToken),
        isEmpty,
      );
      expect(
        await vault.containsKey(SecretKeys.instagramAccessTokenFor(work.id)),
        isFalse,
      );
      expect((await vm.testAccountConnection(work.id)).ok, isTrue);
      expect(vm.accountById(work.id)!.externalId, '123');
      expect(vm.settings.instagramAuthMode, InstagramAuthMode.instagramLogin);
      await vm.flushPersistence();
    },
  );

  test(
    'legacy Instagram secrets never follow a new default across restarts',
    () async {
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      final vault = InMemorySecretVault();
      const key = SecretKeys.instagramAccessToken;
      final value = _marker();
      final first = StudioViewModel(repository: repo, secretVault: vault);
      await first.saveSecret(key, value);
      final a = first.defaultAccountFor(_ig)!;
      final b = first.addAccount(
        platform: _ig,
        label: 'New',
        makeDefault: true,
      );
      expect(first.hasAccountSecret(_ig, b.id), isFalse);
      expect(await first.readAccountSecret(b, key), isEmpty);
      await first.flushPersistence();
      first.dispose();

      for (final deleted in [false, true]) {
        if (deleted) await repo.deleteAccount(a.id);
        final legacy = deleted ? _marker() : value;
        await vault.write(key, legacy); // A stale copy survived cleanup.
        final vm = StudioViewModel(repository: repo, secretVault: vault);
        await vm.hydrate();
        expect(vm.defaultAccountFor(_ig)?.id, b.id);
        expect(vm.hasAccountSecret(_ig, b.id), isFalse);
        expect(await vm.readAccountSecret(b, key), isEmpty);
        expect(await vault.containsKey(key), deleted);
        if (deleted) expect(await vault.read(key) == legacy, isTrue);
        if (!deleted) {
          expect(await vm.readAccountSecret(a, key) == value, isTrue);
        }
        vm.dispose();
      }
    },
  );

  test(
    'raw credentials are rejected before metadata changes or demo promotion',
    () {
      final vm = StudioViewModel();
      addTearDown(vm.dispose);
      final account = vm.defaultAccountFor(_ig)!;
      for (final value in [
        'a' * 32,
        'F' * 64,
        'IGAA',
        'IGQV',
        'EAAG',
        'pina_',
        'pinr_',
        'ghp_',
        'github_pat_',
      ]) {
        expect(
          () => vm.updateAccount(account.copyWith(label: ' $value ')),
          throwsFormatException,
        );
        expect(
          () => vm.setInstagramConfig(appId: value),
          throwsFormatException,
        );
      }
      expect(vm.isDemoAccounts, isTrue);
      expect(vm.settings.instagramAppId, isEmpty);
    },
  );

  test(
    'an existing bot does not prevent missing platforms from migrating',
    () async {
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      await repo.saveAccount(const PlatformAccount(id: 'bot', platform: _tg));
      await repo.saveSettings(const AppSettings(instagramAppId: '123'));
      final vault = InMemorySecretVault();
      final value = _marker();
      await vault.write(SecretKeys.pinterestRefreshToken, value);
      for (var pass = 0; pass < 2; pass++) {
        final vm = StudioViewModel(repository: repo, secretVault: vault);
        await vm.hydrate();
        expect(vm.accountsFor(_tg).single.id, 'bot');
        expect(vm.accountsFor(_ig).single.appId, '123');
        final pin = vm.accountsFor(_pin).single;
        expect(pin.id, 'pin_default');
        expect(
          await vm.readAccountSecret(pin, SecretKeys.pinterestRefreshToken) ==
              value,
          isTrue,
        );
        expect(
          await vault.containsKey(SecretKeys.pinterestRefreshToken),
          isFalse,
        );
        vm.dispose();
      }
    },
  );

  test(
    'a scoped demo secret creates a real account even after editing demo photos',
    () async {
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      final vault = InMemorySecretVault();
      final vm = StudioViewModel(repository: repo, secretVault: vault);
      vm.updateDraftCaption(_tg, 'Edited');
      expect(vm.isDemoWorkspace, isFalse);
      final key = SecretKeys.telegramBotTokenFor(vm.defaultAccountFor(_tg)!.id);
      final value = _marker();
      expect(await vm.saveSecret(key, value), isTrue);
      expect(await vault.containsKey(key), isFalse);
      expect(await vm.saveSecret(key, _marker()), isFalse);
      await vm.flushPersistence();
      vm.dispose();
      final restored = StudioViewModel(repository: repo, secretVault: vault);
      addTearDown(restored.dispose);
      await restored.hydrate();
      expect(restored.isDemoAccounts, isFalse);
      final bot = restored.accountsFor(_tg).single;
      expect(bot.id, isNot(startsWith('demo_')));
      expect(
        await restored.readAccountSecret(bot, SecretKeys.telegramBotToken) ==
            value,
        isTrue,
      );
    },
  );

  test(
    'first channel or preset save remaps demo references and survives restart',
    () async {
      for (final channelFirst in [true, false]) {
        final repo = SqliteWorkspaceRepository.inMemory();
        addTearDown(repo.close);
        final vm = StudioViewModel(repository: repo);
        vm.setActivePreset('demo_preset_personal');
        vm.updateDraftCaption(_tg, 'Edited');
        if (channelFirst) {
          vm.addTelegramChannel(
            accountId: vm.defaultAccountFor(_tg)!.id,
            channelId: '@new',
          );
        } else {
          vm.saveAccountPreset(
            name: 'New',
            telegramChannelId: vm.defaultTelegramChannel!.id,
            instagramAccountId: vm.defaultAccountFor(_ig)!.id,
            pinterestAccountId: vm.defaultAccountFor(_pin)!.id,
          );
        }
        vm.addAccount(platform: _ig, label: 'Later');
        final draft = vm.activeGroup.drafts[_tg]!;
        expect(draft.telegramChannelId, vm.defaultTelegramChannel!.id);
        expect(draft.accountId, vm.defaultTelegramChannel!.accountId);
        await vm.flushPersistence();
        vm.dispose();
        final restored = StudioViewModel(repository: repo);
        await restored.hydrate();
        expect(restored.activePreset?.name, 'Personal Diary');
        expect(restored.activeGroup.drafts[_tg], draft);
        expect([
          ...restored.accounts.map((a) => a.id),
          ...restored.telegramChannels.map((c) => c.id),
          ...restored.accountPresets.map((p) => p.id),
        ], everyElement(isNot(startsWith('demo_'))));
        if (channelFirst) {
          expect(restored.telegramChannels.last.channelId, '@new');
        } else {
          final preset = restored.accountPresets.singleWhere(
            (p) => p.name == 'New',
          );
          expect(preset.telegramChannelId, draft.telegramChannelId);
          expect(
            preset.instagramAccountId,
            restored.defaultAccountFor(_ig)!.id,
          );
          expect(
            preset.pinterestAccountId,
            restored.defaultAccountFor(_pin)!.id,
          );
        }
        restored.dispose();
      }
    },
  );

  test(
    'Telegram retry keeps the original address and ignores a different discussion',
    () async {
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      final tg = _Publisher(_tg, failFirst: true);
      final engine = PublishEngine(publishers: {_tg: tg});
      final first = StudioViewModel(repository: repo, publishEngine: engine)
        ..setTelegramConfig(channelId: '@one', discussionGroupId: '-1')
        ..createTextPost();
      await first.publishActiveGroup();
      await first.flushPersistence();
      first.dispose();
      final vm = StudioViewModel(repository: repo, publishEngine: engine);
      addTearDown(vm.dispose);
      await vm.hydrate();
      final channel = vm.defaultTelegramChannel!;
      expect(
        telegramDestination(
          tg.sent.single,
          channel,
          vm.settings,
        ).discussionGroupId,
        '-1',
      );
      vm.updateTelegramChannel(
        channel.copyWith(channelId: '@two', discussionGroupId: '-2'),
      );
      await vm.publishActiveGroup(retryFailedOnly: true);
      expect(tg.sent, hasLength(2));
      expect(
        telegramDestination(
          tg.sent.last,
          vm.defaultTelegramChannel,
          vm.settings,
        ),
        (channelId: '@one', discussionGroupId: ''),
      );
      vm.deleteTelegramChannel(channel.id);
      vm.setTelegramConfig(channelId: '@three');
      expect(vm.defaultTelegramChannel!.id, isNot(channel.id));
      await vm.flushPersistence();
    },
  );

  test(
    'legacy retries bind a unique bot but never guess between accounts or channels',
    () async {
      for (final ambiguous in [true, false]) {
        final repo = SqliteWorkspaceRepository.inMemory();
        addTearDown(repo.close);
        await _photo(repo);
        await repo.saveSettings(const AppSettings(telegramChannelId: '@one'));
        for (final id in ['ig_default', 'second']) {
          await repo.saveAccount(PlatformAccount(id: id, platform: _ig));
        }
        if (ambiguous) {
          await repo.saveAccount(
            const PlatformAccount(id: 'tg_default', platform: _tg),
          );
          for (final id in ['one', 'two']) {
            await repo.saveTelegramChannel(
              TelegramChannel(
                id: id,
                accountId: 'tg_default',
                channelId: '@$id',
              ),
            );
          }
        }
        final now = DateTime.utc(2026);
        await repo.savePublishRun(
          PublishRun(
            id: 'old',
            groupId: 'post',
            photoCount: 1,
            createdAt: now,
            targets: {
              for (final p in [_tg, _ig])
                p: PublishTargetState(
                  platform: p,
                  status: PublishTargetStatus.failed,
                  updatedAt: now,
                ),
            },
          ),
        );
        final tg = _Publisher(_tg);
        final ig = _Publisher(_ig);
        final vm = StudioViewModel(
          repository: repo,
          publishEngine: PublishEngine(publishers: {_tg: tg, _ig: ig}),
        );
        await vm.hydrate();
        await vm.publishActiveGroup(retryFailedOnly: true);
        await vm.flushPersistence();
        final targets = (await repo.loadPublishHistory()).single.targets;
        expect(ig.sent, isEmpty);
        expect(targets[_ig]!.errorCode, 'ambiguous_legacy_target');
        if (ambiguous) {
          expect(tg.sent, isEmpty);
          expect(targets[_tg]!.errorCode, 'ambiguous_legacy_target');
        } else {
          expect(tg.sent.single.accountId, 'tg_default');
          expect(tg.sent.single.destinationAddress, '@one');
        }
        vm.dispose();
      }
    },
  );

  test(
    'v1 SQLite and vault migrate together, with scoped boards and no demo accounts',
    () async {
      final dir = await Directory.systemTemp.createTemp('finepost_v1_');
      addTearDown(() => dir.delete(recursive: true));
      final path = dir.uri.resolve('workspace.sqlite').toFilePath();
      final db = sqlite3.open(path);
      try {
        db.execute(
          File(
            '../../packages/storage/test/workspace_v1.sql',
          ).readAsStringSync(),
        );
        db.execute(
          """INSERT INTO app_settings VALUES
        ('telegramDiscussionGroupId', '"-42"'), ('instagramUserId','"123"'),
        ('instagramAppId','"456"'), ('pinterestAppId','"789"'), ('pinterestStandardAccess','true')""",
        );
      } finally {
        db.dispose();
      }
      final repo = SqliteWorkspaceRepository.open(databasePath: path);
      addTearDown(repo.close);
      final vault = InMemorySecretVault();
      final keys = {
        SecretKeys.telegramBotToken: SecretKeys.telegramBotTokenFor(
          'tg_default',
        ),
        SecretKeys.instagramAccessToken: SecretKeys.instagramAccessTokenFor(
          'ig_default',
        ),
        SecretKeys.instagramAppSecret: SecretKeys.instagramAppSecretFor(
          'ig_default',
        ),
        SecretKeys.pinterestAccessToken: SecretKeys.pinterestAccessTokenFor(
          'pin_default',
        ),
        SecretKeys.pinterestAppSecret: SecretKeys.pinterestAppSecretFor(
          'pin_default',
        ),
        SecretKeys.pinterestRefreshToken: SecretKeys.pinterestRefreshTokenFor(
          'pin_default',
        ),
      };
      final values = {for (final key in keys.keys) key: _marker()};
      for (final e in values.entries) {
        await vault.write(e.key, e.value);
      }
      for (var pass = 0; pass < 2; pass++) {
        final vm = StudioViewModel(repository: repo, secretVault: vault);
        await vm.hydrate();
        expect(vm.accounts, hasLength(3));
        expect(vm.accountPresets, isEmpty);
        expect(
          vm.defaultTelegramChannel,
          const TelegramChannel(
            id: 'tg_ch_default',
            accountId: 'tg_default',
            channelId: '@snow',
            label: '@snow',
            discussionGroupId: '-42',
            isDefault: true,
          ),
        );
        expect(vm.defaultAccountFor(_ig)?.externalId, '123');
        expect(vm.defaultAccountFor(_ig)?.appId, '456');
        expect(vm.defaultAccountFor(_pin)?.appId, '789');
        expect(vm.defaultAccountFor(_pin)?.standardAccess, isTrue);
        expect(vm.boards.single.accountId, 'pin_default');
        expect(vm.boards.single.id, 'b');
        expect(
          await repo.loadCachedBoards(accountId: 'pin_default'),
          vm.boards,
        );
        expect(await repo.loadCachedBoards(accountId: ''), isEmpty);
        expect(await repo.loadAccounts(), hasLength(3));
        expect(await repo.loadTelegramChannels(), vm.telegramChannels);
        for (final e in keys.entries) {
          expect(vm.hasSecret(e.value), isTrue);
          expect(await vault.read(e.value) == values[e.key], isTrue);
        }
        vm.dispose();
      }
    },
  );

  test(
    'demo defaults and tailored boards leave initial settings untouched',
    () {
      final vm = StudioViewModel();
      addTearDown(vm.dispose);
      expect(vm.settings, const AppSettings());
      expect(vm.activePreset?.id, 'demo_preset_street');
      vm.setActivePreset('demo_preset_personal');
      expect(vm.matchingPresetForGroup(vm.activeGroup)?.name, 'Street Brand');
      expect(vm.resolvedTelegramHasDiscussionOf(vm.activeGroup), isTrue);
      expect(vm.boards.first.accountId, 'demo_pin_main');
      expect(vm.groupHasDuplicates(vm.activeGroup), isTrue);
      vm.splitGroupAtActivePhoto();
      expect(vm.activeGroup.drafts[_ig]?.accountId, 'demo_ig_portraits');
      expect(vm.activeGroup.drafts[_pin]?.boardId, 'board_client_drafts');
      vm.selectGroup('g1');
      vm.applyPresetToActiveGroup('demo_preset_personal');
      expect(vm.resolvedTelegramHasDiscussionOf(vm.activeGroup), isFalse);
      expect(vm.boards.map((b) => b.id), [
        'board_client_drafts',
        'board_client_lookbook',
      ]);
      expect(vm.activeGroup.drafts[_pin]?.boardId, 'board_client_drafts');
      vm.addAccount(platform: _tg, label: 'Real');
      expect(vm.accounts, hasLength(1));
      expect(vm.telegramChannels, isEmpty);
      expect(vm.accountPresets, isEmpty);
      expect(vm.activeGroup.drafts[_pin]?.accountId, isNull);
      expect(vm.boards, isEmpty);
    },
  );

  test(
    'post bindings survive preset and default changes, restart, and deletion',
    () async {
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      final vault = InMemorySecretVault();
      final vm = StudioViewModel(
        repository: repo,
        secretVault: vault,
        loadDemoData: false,
      );
      await vm.hydrate();
      final bot1 = vm.addAccount(platform: _tg, label: 'One');
      final bot2 = vm.addAccount(platform: _tg, label: 'Two');
      final ch1 = vm.addTelegramChannel(accountId: bot1.id, channelId: '@one');
      final ch2 = vm.addTelegramChannel(accountId: bot2.id, channelId: '@two');
      final ig1 = vm.addAccount(platform: _ig, label: 'City');
      final ig2 = vm.addAccount(platform: _ig, label: 'Studio');
      final pin1 = vm.addAccount(platform: _pin, label: 'Travel');
      final pin2 = vm.addAccount(platform: _pin, label: 'Work');
      final work = vm.saveAccountPreset(
        name: 'Work',
        telegramChannelId: ch2.id,
        instagramAccountId: ig2.id,
        pinterestAccountId: pin2.id,
      );
      vm.createTextPost();
      final first = vm.activeGroup.id;
      vm.setActivePreset(work.id);
      expect(vm.resolvedTelegramChannelOf(vm.activeGroup), ch1);
      expect(vm.resolvedAccountOf(vm.activeGroup, _ig), ig1);
      expect(vm.resolvedAccountOf(vm.activeGroup, _pin), pin1);
      vm.createTextPost();
      final second = vm.activeGroup.id;
      expect(vm.matchingPresetForGroup(vm.activeGroup), work);
      expect(vm.defaultAccountFor(_ig), ig1);
      vm
        ..setActivePreset(null)
        ..selectGroup(first)
        ..applyPresetToActiveGroup(work.id);
      expect(vm.matchingPresetForGroup(vm.activeGroup), work);
      vm
        ..setGroupPlatformAccount(_tg, bot1.id)
        ..setGroupPlatformAccount(_ig, ig1.id)
        ..setGroupPlatformAccount(_pin, pin1.id)
        ..selectGroup(second);
      expect(vm.activeGroup.drafts[_tg]!.accountId, bot2.id);
      expect(vm.activeGroup.drafts[_ig]!.accountId, ig2.id);
      vm
        ..setDefaultAccount(ig2.id)
        ..setDefaultTelegramChannel(ch2.id)
        ..selectGroup(first);
      expect(vm.activeGroup.drafts[_tg]!.telegramChannelId, ch1.id);
      expect(vm.activeGroup.drafts[_ig]!.accountId, ig1.id);
      vm.setActivePreset(work.id);
      await vm.saveSecret(SecretKeys.telegramBotTokenFor(bot2.id), _marker());
      await vm.flushPersistence();
      vm.dispose();
      final restored = StudioViewModel(repository: repo, secretVault: vault);
      addTearDown(restored.dispose);
      await restored.hydrate();
      expect(restored.activePreset, work);
      expect(
        restored.accountsFor(_ig).where((a) => a.isDefault).single.id,
        ig2.id,
      );
      expect(restored.hasAccountSecret(_tg, bot2.id), isTrue);
      restored.selectGroup(second);
      await restored.deleteAccount(bot2.id);
      expect(restored.defaultTelegramChannel?.id, ch1.id);
      expect(restored.activeGroup.drafts[_tg]?.telegramChannelId, isNull);
      expect(restored.activePreset?.telegramChannelId, isNull);
      expect(
        await vault.containsKey(SecretKeys.telegramBotTokenFor(bot2.id)),
        isFalse,
      );
      await restored.deleteAccount(ig2.id);
      expect(restored.defaultAccountFor(_ig)?.isDefault, isTrue);
      expect(restored.activePreset?.instagramAccountId, isNull);
      restored
        ..deleteTelegramChannel(ch1.id)
        ..deleteAccountPreset(work.id);
      await restored.flushPersistence();
      expect((await repo.loadSettings()).activePresetId, isNull);
      expect(await repo.loadAccountPresets(), isEmpty);
      expect(await repo.loadTelegramChannels(), isEmpty);
      expect(await repo.loadGroups(), restored.groups);
    },
  );

  test(
    'concurrent account catalogs, scoped validation and invalidation on tier change',
    () async {
      final catalog = _Catalog();
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      final vm = StudioViewModel(
        loadDemoData: false,
        repository: repo,
        pinterestBoardCatalog: catalog,
        connectionTester: _Tester(),
        secretVault: InMemorySecretVault(),
      );
      addTearDown(vm.dispose);
      final a = vm.addAccount(platform: _pin, label: 'A');
      final b = vm.addAccount(platform: _pin, label: 'B');
      await vm.saveSecret(SecretKeys.pinterestAccessTokenFor(b.id), _marker());
      final first = vm.syncPinterestBoards(accountId: a.id);
      await vm.testAccountConnection(b.id);
      expect(vm.isSyncingBoardsFor(b.id), isTrue);
      expect(vm.isSyncingBoardsFor(a.id), isTrue);
      catalog.requests[b.id]!.complete(const [
        PinterestBoard(id: 'b', name: 'B'),
      ]);
      catalog.requests[a.id]!.complete(const [
        PinterestBoard(id: 'a', name: 'A'),
        PinterestBoard(id: 'a', name: 'Duplicate'),
        PinterestBoard(id: 'c', name: 'C'),
      ]);
      expect(await first, isTrue);
      expect(vm.boardsForAccount(a.id).map((b) => b.name), ['A', 'C']);
      vm.createTextPost();
      expect(vm.activeGroup.drafts[_pin]?.boardId, 'a');
      vm.setGroupPlatformAccount(_pin, b.id);
      expect(vm.boards.single.accountId, b.id);
      expect(vm.activeGroup.drafts[_pin]?.boardId, 'b');
      expect(vm.hasValidBoard('a'), isFalse);
      expect(vm.hasValidBoard('a', accountId: a.id), isTrue);
      await vm.flushPersistence();
      expect(await repo.loadCachedBoards(accountId: b.id), vm.boards);
      final pending = vm.syncPinterestBoards();
      vm.updateAccount(vm.accountById(b.id)!.copyWith(standardAccess: true));
      expect(catalog.tokens[b.id]!.isCancelled, isTrue);
      catalog.requests[b.id]!.complete(const [
        PinterestBoard(id: 'stale', name: 'Stale'),
      ]);
      expect(await pending, isFalse);
      expect(vm.boards, isEmpty);
      expect(vm.hasRealCachedBoardsFor(a.id), isTrue);
      expect(vm.settings.pinterestStandardAccess, isFalse);
      await vm.flushPersistence();
      expect(await repo.loadCachedBoards(accountId: b.id), isEmpty);
    },
  );

  test(
    'a catalog may refresh its own token but never overwrite a manual replacement',
    () async {
      for (final replace in [false, true]) {
        final vault = InMemorySecretVault();
        final catalog = _RefreshingCatalog();
        final vm = StudioViewModel(
          pinterestBoardCatalog: catalog,
          secretVault: vault,
        );
        catalog.vm = vm;
        final account = vm.addAccount(platform: _pin, label: 'Work');
        final key = SecretKeys.pinterestAccessTokenFor(account.id);
        final manual = _marker();
        final sync = vm.syncPinterestBoards();
        if (replace) await vm.saveSecret(key, manual);
        catalog.ready.complete();
        expect(await sync, !replace);
        expect(vm.hasRealCachedBoards, !replace);
        expect(await vault.containsKey(key), isTrue);
        expect(await vault.read(key) == manual, replace);
        vm.dispose();
      }
    },
  );

  test(
    'Pinterest hashes follow the selected account tier, independent of the default',
    () async {
      for (final (live, detail, record) in [
        (true, null, true),
        (false, null, false),
        // A frozen tier takes precedence over legacy free-form detail.
        (false, 'pin_published_standard', false),
        (true, 'pin_published_trial', true),
      ]) {
        final repo = SqliteWorkspaceRepository.inMemory();
        addTearDown(repo.close);
        await _photo(repo);
        final publisher = _Publisher(_pin, detail: detail);
        final vm = StudioViewModel(
          repository: repo,
          publishEngine: PublishEngine(publishers: {_pin: publisher}),
        );
        addTearDown(vm.dispose);
        await vm.hydrate();
        vm.addAccount(platform: _pin, label: 'Default', standardAccess: !live);
        final pin = vm.addAccount(
          platform: _pin,
          label: 'Other',
          standardAccess: live,
        );
        vm
          ..togglePlatform(_tg)
          ..togglePlatform(_ig)
          ..togglePlatform(_pin)
          ..setGroupPlatformAccount(_pin, pin.id)
          ..updateDraftBoard('film');
        final pending = vm.publishActiveGroup();
        vm.updateAccount(pin.copyWith(standardAccess: !live));
        await pending;
        expect(publisher.sent.single.standardAccess, live);
        expect(publisher.sent.single.boardId, 'film');
        await vm.flushPersistence();
        final records = await repo.loadPublishedHashes();
        expect(records.map((r) => r.accountId), record ? [pin.id] : isEmpty);
      }
    },
  );

  test(
    'legacy and scoped secrets, channel discovery, and stale token callbacks are isolated',
    () async {
      final vault = InMemorySecretVault();
      final vm = StudioViewModel(
        secretVault: vault,
        connectionTester: _Tester(),
      );
      addTearDown(vm.dispose);
      await vm.saveSecret(SecretKeys.telegramBotToken, _marker());
      final bot = vm.defaultAccountFor(_tg)!;
      final ch = vm.addTelegramChannel(accountId: bot.id, channelId: '@film');
      final probe = vm.testTelegramChannelConnection(ch.id);
      expect(vm.isTestingAccount('ch:${ch.id}'), isTrue);
      await probe;
      expect(vm.accountConnectionResult('ch:${ch.id}')?.ok, isTrue);
      expect(vm.accountById(bot.id)?.handle, '@studio');
      expect(vm.defaultTelegramChannel?.displayName, 'Film');
      expect(vm.settings.telegramDiscussionGroupId, '-42');
      vm.updateTelegramChannel(
        vm.defaultTelegramChannel!.copyWith(channelId: '@unlinked'),
      );
      expect(vm.settings.telegramDiscussionGroupId, isEmpty);
      vm.updateTelegramChannel(
        vm.defaultTelegramChannel!.copyWith(discussionGroupId: '-43'),
      );
      expect((await vm.testTelegramChannelConnection(ch.id)).ok, isTrue);
      expect(vm.defaultTelegramChannel!.discussionGroupId, isEmpty);
      expect(vm.settings.telegramDiscussionGroupId, isEmpty);
      final other = vm.addAccount(
        platform: _tg,
        label: 'Other',
        makeDefault: true,
      );
      expect(
        await vm.readAccountSecret(other, SecretKeys.telegramBotToken),
        isEmpty,
      );
      expect(vm.hasAccountSecret(_tg, bot.id), isTrue);
      vm.addAccount(platform: _ig, label: 'Main');
      final ig = vm.addAccount(platform: _ig, label: 'Second');
      final key = SecretKeys.instagramAccessTokenFor(ig.id);
      final value = _marker();
      final gen = vm.accountSecretGeneration(ig.id);
      await vm.saveSecret(key, value);
      expect(vm.accountById(ig.id)?.sessionExpiresAt, isNotEmpty);
      expect(vm.settings.instagramSessionExpiresAt, isEmpty);
      await vm.testAccountConnection(ig.id);
      expect(vm.accountById(ig.id)?.externalId, '45');
      expect(vm.settings.instagramUserId, isEmpty);
      await vm.handleInstagramTokenRefreshed(
        _marker(),
        null,
        accountId: ig.id,
        expectedGeneration: gen,
      );
      expect(await vault.read(key) == value, isTrue);
      final date = DateTime.utc(2027, 3);
      await vm.handleInstagramTokenRefreshed(
        _marker(),
        date,
        accountId: ig.id,
        expectedGeneration: vm.accountSecretGeneration(ig.id),
      );
      vm.setDefaultAccount(ig.id);
      expect(vm.settings.instagramSessionExpiresAt, date.toIso8601String());
      await vm.clearSecret(key);
      expect(vm.settings.instagramSessionExpiresAt, isEmpty);
      final pin = vm.addAccount(platform: _pin, label: 'Main');
      await vm.handlePinterestTokenRefreshed(
        accountId: pin.id,
        accessToken: _marker(),
        refreshToken: _marker(),
        expiresAt: date,
        expectedGeneration: 0,
      );
      expect(
        vm.hasAccountSecret(
          _pin,
          pin.id,
          key: SecretKeys.pinterestRefreshToken,
        ),
        isTrue,
      );
      expect(vm.settings.pinterestSessionExpiresAt, date.toIso8601String());
      await vm.clearSecret(SecretKeys.pinterestRefreshTokenFor(pin.id));
      expect(vm.settings.pinterestSessionExpiresAt, isEmpty);
    },
  );

  test('only duplicates at the selected channel warn', () async {
    final repo = SqliteWorkspaceRepository.inMemory();
    addTearDown(repo.close);
    await _photo(repo);
    final vm = StudioViewModel(repository: repo, loadDemoData: false);
    final bot = vm.addAccount(platform: _tg, label: 'Bot');
    final one = vm.addTelegramChannel(accountId: bot.id, channelId: '@one');
    final two = vm.addTelegramChannel(accountId: bot.id, channelId: '@two');
    await vm.flushPersistence();
    vm.dispose();
    await repo.savePublishedHashes([
      PublishedHashRecord(
        sha256: _digest,
        label: 'Film',
        platform: _tg,
        accountId: bot.id,
        destinationId: one.id,
        destinationLabel: 'One',
      ),
    ]);
    final restored = StudioViewModel(repository: repo);
    addTearDown(restored.dispose);
    await restored.hydrate();
    DuplicateScope? scope() => restored
        .duplicateMatchOf(
          restored.activeGroup,
          restored.activePhotoOf(restored.activeGroup)!,
        )
        ?.scope;
    expect(scope(), DuplicateScope.sameDestination);
    expect(restored.groupHasDuplicates(restored.activeGroup), isTrue);
    restored.setGroupTelegramChannel(two.id);
    expect(scope(), DuplicateScope.otherDestination);
    expect(restored.groupHasDuplicates(restored.activeGroup), isFalse);
    expect(restored.mediaById('photo')?.duplicateNote, isNull);
    await restored.flushPersistence();
  });

  test(
    'engine binds labels and hashes, locks edits, retries only the original failed account',
    () async {
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      await _photo(repo);
      final tg = _Publisher(_tg);
      final ig = _Publisher(_ig);
      final vm = StudioViewModel(
        repository: repo,
        publishEngine: PublishEngine(publishers: {_tg: tg, _ig: ig}),
      );
      addTearDown(vm.dispose);
      await vm.hydrate();
      final bot = vm.addAccount(platform: _tg, label: 'Bot');
      final one = vm.addTelegramChannel(
        accountId: bot.id,
        channelId: '@one',
        label: 'Film',
      );
      final two = vm.addTelegramChannel(accountId: bot.id, channelId: '@two');
      final street = vm.addAccount(
        platform: _ig,
        label: 'Street',
        handle: '@street',
      );
      final portraits = vm.addAccount(platform: _ig, label: 'Portraits');
      vm
        ..setGroupTelegramChannel(one.id)
        ..setGroupPlatformAccount(_ig, street.id);
      final publishing = vm.publishActiveGroup();
      vm.setGroupTelegramChannel(two.id);
      expect(vm.activeGroup.drafts[_tg]!.telegramChannelId, one.id);
      await publishing;
      expect(tg.sent.single.accountId, bot.id);
      expect(tg.sent.single.destinationId, one.id);
      expect(tg.sent.single.destinationLabel, 'Film');
      expect(ig.sent.single.destinationLabel, '@street');
      final run = vm.historyController.runs.single;
      final frozen = (await repo.loadPublishSnapshot(run.id))!.targets;
      expect(frozen[_tg]!.accountId, bot.id);
      expect(frozen[_tg]!.destinationId, one.id);
      expect(frozen[_tg]!.destinationLabel, 'Film');
      expect(frozen[_tg]!.destinationAddress, '@one');
      expect(frozen[_ig]!.accountId, street.id);
      vm
        ..setDefaultTelegramChannel(two.id)
        ..setDefaultAccount(portraits.id)
        ..setGroupPlatformAccount(_ig, portraits.id)
        ..setGroupTelegramChannel(two.id);
      await vm.publishActiveGroup(retryFailedOnly: true);
      expect(tg.sent, hasLength(1));
      expect(ig.sent, hasLength(2));
      expect(ig.sent.last.accountId, street.id);
      expect(ig.sent.last.destinationId, street.id);
      expect(vm.historyEntries.first.targetDestinations, {
        _tg: 'Film',
        _ig: '@street',
      });
      await vm.flushPersistence();
      final hashes = await repo.loadPublishedHashes();
      expect(
        hashes.map(
          (r) => (r.platform, r.accountId, r.destinationId, r.destinationLabel),
        ),
        unorderedEquals([
          (_tg, bot.id, one.id, 'Film'),
          (_ig, street.id, street.id, '@street'),
        ]),
      );
      expect(
        (await repo.loadPublishHistory()).single.targets[_ig]?.accountId,
        street.id,
      );
    },
  );
}
