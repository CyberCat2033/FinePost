import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_desktop/l10n/app_localizations.dart';
import 'package:finepost_desktop/src/state/studio_view_model.dart';
import 'package:finepost_desktop/src/ui/l10n_helpers.dart';
import 'package:finepost_desktop/src/ui/pages/settings_page.dart';
import 'package:finepost_storage/finepost_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'studio_shell_test.dart' show keyed, press, tap;

const _tg = PlatformKind.telegram;
const _ig = PlatformKind.instagram;
const _pin = PlatformKind.pinterest;

String _marker() => Random.secure().nextInt(1 << 30).toString();

class _Probe extends Fake implements ServiceConnectionTester {
  @override
  Future<ConnectionCheckResult> testTelegram({
    required String botToken,
    String channelId = '',
  }) async => ConnectionCheckResult(
    ok: botToken.isNotEmpty && channelId == '@film',
    messageSafe: 'Checked',
    metadata: {'channelTitle': 'Film', 'discussionGroupId': '-42'},
  );
}

class _Boards implements PinterestBoardCatalog {
  final requests = <String, Completer<List<PinterestBoard>>>{};

  @override
  Future<List<PinterestBoard>> listBoards({
    String? accountId,
    CancelToken? cancelToken,
  }) {
    return (requests[accountId!] = Completer<List<PinterestBoard>>()).future;
  }
}

Future<void> _mount(
  WidgetTester tester,
  StudioViewModel vm, {
  Size size = const Size(1280, 800),
  Locale locale = const Locale('en'),
  double scale = 1,
  Brightness brightness = Brightness.dark,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  addTearDown(vm.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.create(
        brightness: brightness,
        canvasMode: ThemeCanvasMode.neutral,
      ),
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: true,
        ),
        child: child!,
      ),
      home: Scaffold(body: SettingsPage(viewModel: vm)),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String key, String value) async {
  await tester.ensureVisible(keyed(key));
  await tester.enterText(keyed(key), value);
  await tester.pumpAndSettle();
}

String _text(WidgetTester tester, String key) =>
    tester.widget<TextField>(keyed(key)).controller!.text;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final fonts = File(
      Platform.resolvedExecutable,
    ).uri.resolve('../../material_fonts/');
    final loader = FontLoader('Roboto');
    for (final weight in ['Regular', 'Medium', 'Bold']) {
      loader.addFont(
        File.fromUri(
          fonts.resolve('Roboto-$weight.ttf'),
        ).readAsBytes().then(ByteData.sublistView),
      );
    }
    await loader.load();
    final icons = FontLoader('MaterialIcons');
    icons.addFont(
      File.fromUri(
        fonts.resolve('MaterialIcons-Regular.otf'),
      ).readAsBytes().then(ByteData.sublistView),
    );
    await icons.load();
  });

  testWidgets(
    'Login and SUAT editors keep credentials and expiry per account and mode',
    (tester) async {
      const login = InstagramAuthMode.instagramLogin;
      const suat = InstagramAuthMode.facebookBusinessSystemUser;
      final vault = InMemorySecretVault();
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      final vm = StudioViewModel(
        repository: repo,
        loadDemoData: false,
        secretVault: vault,
      );
      final personal = vm.addAccount(platform: _ig, label: 'Personal');
      final work = vm.addAccount(platform: _ig, label: 'Work');
      await _mount(tester, vm);
      await tap(tester, keyed('platform_tile_instagram'));
      final l = tester.element(keyed('settings_ig_mode_switcher')).l10n;
      Future<void> save(InstagramAuthMode mode, String value) async {
        final field = 'secret_ig_token_${mode.name}';
        await _enter(tester, field, value);
        await tap(tester, keyed('btn_save_$field'));
      }

      final personalToken = _marker();
      final workToken = _marker();
      await save(login, personalToken);
      final expiry = vm.accountById(personal.id)!.sessionExpiresAt;
      expect(expiry, isNotEmpty);
      await tap(tester, keyed('account_tab_${work.id}'));
      await tap(tester, find.text(l.settingsIgModeUnified));
      expect(vm.accountById(work.id)!.instagramAuthMode, login);
      expect(find.text(l.igAccountIdRequired), findsOneWidget);
      expect(keyed('settings_ig_app_id'), findsNothing);
      expect(keyed('secret_ig_app_secret'), findsNothing);
      await _enter(tester, 'settings_ig_user_id', '123');
      await _enter(tester, 'settings_ig_user_id', '123x');
      expect(_text(tester, 'settings_ig_user_id'), '123x');
      expect(find.text(l.igAccountIdRequired), findsOneWidget);
      expect(vm.accountById(work.id)!.externalId, '123');
      await _enter(tester, 'settings_ig_user_id', '');
      expect(vm.accountById(work.id)!.externalId, '123');
      await vm.flushPersistence();
      final persisted = (await repo.loadAccounts()).singleWhere(
        (a) => a.id == work.id,
      );
      expect(persisted.instagramAuthMode, suat);
      expect(persisted.externalId, '123');
      expect(find.text(l.igAccountIdRequired), findsOneWidget);
      await _enter(tester, 'settings_ig_user_id', '123');
      await save(suat, workToken);
      expect(vm.accountById(work.id)!.sessionExpiresAt, isEmpty);
      expect(vm.settings.instagramAuthMode, login);
      expect(vm.settings.instagramSessionExpiresAt, expiry);
      await tap(tester, find.text(l.settingsIgModeLogin));
      expect(vm.hasAccountSecret(_ig, work.id), isFalse);
      expect(keyed('settings_ig_app_id'), findsOneWidget);
      final workLogin = _marker();
      await save(login, workLogin);
      expect(vm.accountById(work.id)!.sessionExpiresAt, isNotEmpty);
      await tap(tester, find.text(l.settingsIgModeUnified));
      expect(vm.accountById(work.id)!.sessionExpiresAt, isEmpty);
      expect(vm.hasAccountSecret(_ig, work.id), isTrue);
      for (final (id, mode, expected) in [
        (personal.id, login, personalToken),
        (personal.id, suat, null),
        (work.id, login, workLogin),
        (work.id, suat, workToken),
      ]) {
        expect(
          await vault.read(SecretKeys.instagramTokenForAccount(id, mode)) ==
              expected,
          isTrue,
        );
      }
      await tap(tester, keyed('account_tab_${personal.id}'));
      expect(keyed('secret_ig_token_instagramLogin'), findsOneWidget);
      expect(vm.accountById(personal.id)!.sessionExpiresAt, expiry);
    },
  );

  testWidgets('first token save selects a persisted real bot', (tester) async {
    final vault = InMemorySecretVault();
    final repo = SqliteWorkspaceRepository.inMemory();
    addTearDown(repo.close);
    final vm = StudioViewModel(repository: repo, secretVault: vault);
    await _mount(tester, vm);
    await tap(tester, keyed('platform_tile_telegram'));
    final demoId = vm.defaultAccountFor(_tg)!.id;
    await _enter(tester, 'secret_tg_bot_token', _marker());
    await tap(tester, keyed('btn_save_secret_tg_bot_token'));
    await vm.flushPersistence();
    final bot = (await repo.loadAccounts()).single;
    expect(bot.id, isNot(startsWith('demo_')));
    expect(keyed('settings_account_label_${bot.id}'), findsOneWidget);
    expect(
      await vault.containsKey(SecretKeys.telegramBotTokenFor(bot.id)),
      isTrue,
    );
    expect(
      await vault.containsKey(SecretKeys.telegramBotTokenFor(demoId)),
      isFalse,
    );
  });

  testWidgets(
    'editing a second demo account keeps its tab and token together',
    (tester) async {
      final vm = StudioViewModel(secretVault: InMemorySecretVault());
      await _mount(tester, vm);
      await tap(tester, keyed('platform_tile_instagram'));
      await tap(tester, keyed('account_tab_${vm.accountsFor(_ig).last.id}'));
      await _enter(tester, 'settings_ig_app_id', '123');
      final second = vm.accountsFor(_ig).last;
      expect(second.id, isNot(startsWith('demo_')));
      expect(_text(tester, 'settings_ig_app_id'), '123');
      await _enter(tester, 'secret_ig_token_instagramLogin', _marker());
      await tap(tester, keyed('btn_save_secret_ig_token_instagramLogin'));
      expect(vm.hasAccountSecret(_ig, second.id), isTrue);
      expect(vm.hasAccountSecret(_ig, vm.defaultAccountFor(_ig)!.id), isFalse);
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets('expanded Settings contrast and action labels in $brightness', (
      tester,
    ) async {
      await _mount(tester, StudioViewModel(), brightness: brightness);
      for (final platform in PlatformKind.values) {
        await tap(tester, keyed('platform_tile_${platform.name}'));
      }
      for (final key in [
        'settings_platforms_card',
        'tg_channel_card_demo_tg_ch_street',
        'platform_tile_instagram',
        'platform_tile_pinterest',
      ]) {
        await tester.ensureVisible(keyed(key));
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      }
    });
  }
  testWidgets(
    'first channel keeps focus and follows typing through legacy setup',
    (tester) async {
      final vm = StudioViewModel(loadDemoData: false);
      await _mount(tester, vm);
      await tap(tester, keyed('platform_tile_telegram'));
      await _enter(tester, 'settings_tg_channel', '@');
      expect(tester.testTextInput.isVisible, isTrue);
      tester.testTextInput.enterText('@film');
      await tester.pumpAndSettle();
      expect(vm.defaultTelegramChannel?.channelId, '@film');
      expect(vm.defaultTelegramChannel?.displayName, '@film');
    },
  );

  testWidgets(
    'Tab and Shift+Tab traverse the channel dialog, Space cancels and Enter saves',
    (tester) async {
      final vm = StudioViewModel(loadDemoData: false);
      vm.addAccount(platform: _tg, label: 'Main');
      await _mount(tester, vm);
      await tap(tester, keyed('platform_tile_telegram'));
      for (final cancel in [true, false]) {
        await tap(tester, keyed('btn_add_tg_channel'));
        await _enter(tester, 'input_tg_channel_id', '@film');
        for (var i = 0; i < 4; i++) {
          await press(tester, LogicalKeyboardKey.tab);
        }
        if (cancel) {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          await press(tester, LogicalKeyboardKey.tab);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
          await press(tester, LogicalKeyboardKey.space);
          expect(vm.telegramChannels, isEmpty);
        } else {
          await press(tester, LogicalKeyboardKey.enter);
          expect(vm.telegramChannels.single.channelId, '@film');
        }
        expect(find.byType(AlertDialog), findsNothing);
      }
    },
  );
  testWidgets(
    'a second bot verifies its own channels and deletion clears its Vault token',
    (tester) async {
      final vault = InMemorySecretVault();
      final vm = StudioViewModel(
        loadDemoData: false,
        secretVault: vault,
        connectionTester: _Probe(),
      );
      final first = vm.addAccount(platform: _tg, label: 'Main');
      vm.addTelegramChannel(accountId: first.id, channelId: '@main');
      await _mount(tester, vm);
      await tap(tester, keyed('platform_tile_telegram'));
      await tap(tester, keyed('btn_add_tg_bot'));
      final bot = vm.accountsFor(_tg).last;
      expect(bot.id, isNot(first.id));
      expect(bot.label, 'Telegram Bot 2');
      expect(keyed('settings_account_label_${bot.id}'), findsOneWidget);
      await _enter(tester, 'secret_tg_bot_token', _marker());
      await tap(tester, keyed('btn_save_secret_tg_bot_token'));
      final tokenKey = SecretKeys.telegramBotTokenFor(bot.id);
      expect(await vault.containsKey(tokenKey), isTrue);
      for (final name in ['@studio', '@film']) {
        await tap(tester, keyed('btn_add_tg_channel'));
        expect(
          tester.widget<FilledButton>(keyed('btn_save_tg_channel')).onPressed,
          isNull,
        );
        await _enter(tester, 'input_tg_channel_id', name);
        await tap(tester, keyed('btn_save_tg_channel'));
      }
      final channels = vm.telegramChannelsForBot(bot.id);
      expect(channels, hasLength(2));
      final id = channels.last.id;
      await tap(tester, keyed('btn_verify_tg_channel_$id'));
      expect(vm.accountConnectionResult('ch:$id')?.ok, isTrue);
      expect(_text(tester, 'settings_tg_channel_label_$id'), 'Film');
      expect(_text(tester, 'settings_tg_discussion_$id'), '-42');
      expect(_text(tester, 'settings_tg_channel'), '@studio');
      await tap(tester, keyed('btn_default_tg_channel_$id'));
      expect(_text(tester, 'settings_tg_channel'), '@film');
      expect(_text(tester, 'settings_tg_discussion'), '-42');
      await _enter(tester, 'settings_tg_channel', '@other');
      expect(_text(tester, 'settings_tg_discussion'), isEmpty);
      expect(vm.defaultTelegramChannel!.discussionGroupId, isEmpty);
      await tap(tester, keyed('account_tab_${first.id}'));
      expect(_text(tester, 'settings_tg_channel'), '@main');
      await tap(tester, keyed('account_tab_${bot.id}'));
      await tap(tester, keyed('btn_delete_account_${bot.id}'));
      final l = tester.element(find.byType(AlertDialog)).l10n;
      expect(find.text(l.settingsConfirmDeleteBotBody(2)), findsOneWidget);
      await press(tester, LogicalKeyboardKey.escape);
      expect(vm.telegramChannelsForBot(bot.id), hasLength(2));
      await tap(tester, keyed('btn_delete_account_${bot.id}'));
      await tap(tester, keyed('btn_confirm_delete_account'));
      expect(vm.accountById(bot.id), isNull);
      expect(vm.telegramChannelsForBot(bot.id), isEmpty);
      expect(await vault.containsKey(tokenKey), isFalse);
      expect(vm.defaultTelegramChannel?.channelId, '@main');
    },
  );

  testWidgets(
    'Instagram switching discards visible drafts and keeps saved status and IDs scoped',
    (tester) async {
      final vault = InMemorySecretVault();
      final vm = StudioViewModel(loadDemoData: false, secretVault: vault);
      final first = vm.addAccount(
        platform: _ig,
        label: 'Portraits',
        externalId: '123',
      );
      await _mount(tester, vm);
      await tap(tester, keyed('platform_tile_instagram'));
      await _enter(tester, 'secret_ig_token_instagramLogin', _marker());
      await tap(tester, keyed('btn_save_secret_ig_token_instagramLogin'));
      expect(
        await vault.containsKey(SecretKeys.instagramAccessTokenFor(first.id)),
        isTrue,
      );
      await _enter(tester, 'secret_ig_token_instagramLogin', _marker());
      await tap(
        tester,
        find.descendant(
          of: keyed('secret_ig_token_instagramLogin'),
          matching: find.byType(IconButton),
        ),
      );
      expect(
        tester
            .widget<TextField>(keyed('secret_ig_token_instagramLogin'))
            .obscureText,
        isFalse,
      );
      await tap(tester, keyed('btn_add_ig_account'));
      final second = vm.accountsFor(_ig).last;
      expect(_text(tester, 'secret_ig_token_instagramLogin'), isEmpty);
      expect(
        tester
            .widget<TextField>(keyed('secret_ig_token_instagramLogin'))
            .obscureText,
        isTrue,
      );
      expect(keyed('btn_clear_secret_ig_token_instagramLogin'), findsNothing);
      expect(_text(tester, 'settings_ig_user_id'), isEmpty);
      await _enter(tester, 'settings_ig_user_id', '456');
      await _enter(tester, 'secret_ig_app_secret', _marker());
      await tap(tester, keyed('account_tab_${first.id}'));
      expect(_text(tester, 'settings_ig_user_id'), '123');
      expect(_text(tester, 'secret_ig_app_secret'), isEmpty);
      expect(_text(tester, 'secret_ig_token_instagramLogin'), isEmpty);
      expect(keyed('btn_clear_secret_ig_token_instagramLogin'), findsOneWidget);
      expect(vm.accountById(second.id)?.externalId, '456');
      expect(vm.hasAccountSecret(_ig, second.id), isFalse);
      await _enter(
        tester,
        'settings_account_label_${first.id}',
        'Bearer ${_marker()}',
      );
      final hex = 'a' * 32;
      await _enter(tester, 'settings_account_label_${first.id}', hex);
      await _enter(tester, 'settings_ig_app_id', hex);
      expect(_text(tester, 'settings_ig_app_id'), isEmpty);
      expect(vm.accountById(first.id)?.appId, isEmpty);
      expect(vm.accountById(first.id)?.label, 'Portraits');
      expect(_text(tester, 'settings_account_label_${first.id}'), 'Portraits');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Pinterest tier and simultaneous board sync stay with the selected account',
    (tester) async {
      final catalog = _Boards();
      final vm = StudioViewModel(
        loadDemoData: false,
        pinterestBoardCatalog: catalog,
      );
      final first = vm.addAccount(platform: _pin, label: 'Travel');
      await _mount(tester, vm);
      await tap(tester, keyed('platform_tile_pinterest'));
      await tap(tester, keyed('btn_add_pin_account'));
      final second = vm.accountsFor(_pin).last;
      final tier = keyed('settings_pin_tier_switcher');
      final l = tester.element(tier).l10n;
      await tap(
        tester,
        find.descendant(
          of: tier,
          matching: find.text(l.settingsPinTierStandard),
        ),
      );
      expect(vm.accountById(second.id)?.standardAccess, isTrue);
      expect(vm.accountById(first.id)?.standardAccess, isFalse);
      final sync = keyed('btn_settings_sync_boards');
      await tap(tester, sync);
      expect(tester.widget<OutlinedButton>(sync).onPressed, isNull);
      await tap(tester, keyed('account_tab_${first.id}'));
      expect(tester.widget<FpSegmentedPill<bool>>(tier).selected, isFalse);
      await tap(tester, sync);
      expect(catalog.requests.keys, [second.id, first.id]);
      const board = PinterestBoard(id: 'a', name: 'Film');
      catalog.requests[second.id]!.complete([board]);
      catalog.requests[first.id]!.complete([
        board,
        const PinterestBoard(id: 'b', name: 'Landscapes'),
      ]);
      await tester.pumpAndSettle();
      expect(find.text(l.settingsPinBoardsSynced(2)), findsOneWidget);
      await tap(tester, keyed('account_tab_${second.id}'));
      expect(find.text(l.settingsPinBoardsSynced(1)), findsOneWidget);
      expect(vm.boardsForAccount(second.id).single.accountId, second.id);
    },
  );

  testWidgets(
    'create, edit, default and delete a preset with optional destinations',
    (tester) async {
      final vm = StudioViewModel(loadDemoData: false);
      final bot = vm.addAccount(platform: _tg, label: 'Main');
      final channel = vm.addTelegramChannel(
        accountId: bot.id,
        channelId: '@film',
        label: 'Film',
      );
      final ig = vm.addAccount(platform: _ig, label: 'Street');
      final pin = vm.addAccount(platform: _pin, label: 'Portfolio');
      await _mount(tester, vm);
      await tap(tester, keyed('btn_add_preset'));
      final save = keyed('btn_save_preset');
      await _enter(tester, 'input_preset_name', '  ');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await _enter(tester, 'input_preset_name', ' Originals ');
      Future<void> choose(String platform, String label) async {
        await tap(tester, keyed('dropdown_preset_$platform'));
        await tap(tester, find.text(label).last);
      }

      await choose('tg', 'Film · @film');
      await choose('ig', ig.label);
      await choose('pin', pin.label);
      await tap(tester, save);
      final preset = vm.accountPresets.single;
      expect(preset.name, 'Originals');
      expect(preset.telegramChannelId, channel.id);
      expect(preset.instagramAccountId, ig.id);
      expect(preset.pinterestAccountId, pin.id);
      await tap(tester, keyed('btn_edit_preset_${preset.id}'));
      expect(_text(tester, 'input_preset_name'), 'Originals');
      await _enter(tester, 'input_preset_name', 'Prints');
      await choose('ig', tester.element(save).l10n.presetNoneOption);
      await tap(tester, save);
      expect(vm.accountPresets.single.instagramAccountId, isNull);
      expect(vm.accountPresets.single.telegramChannelId, channel.id);
      await tap(tester, keyed('btn_default_preset_${preset.id}'));
      expect(vm.activePreset?.name, 'Prints');
      await tap(tester, keyed('btn_delete_preset_${preset.id}'));
      expect(vm.activePreset, isNull);
      expect(vm.accountPresets, isEmpty);
    },
  );

  for (final size in const [
    Size(900, 700),
    Size(1280, 800),
    Size(1600, 900),
    Size(2560, 1440),
  ]) {
    for (final locale in const [Locale('en'), Locale('ru')]) {
      testWidgets('expanded accounts and dialogs fit $size $locale at 2x', (
        tester,
      ) async {
        await _mount(
          tester,
          StudioViewModel(),
          size: size,
          locale: locale,
          scale: 2,
        );
        for (final platform in PlatformKind.values) {
          await tap(tester, keyed('platform_tile_${platform.name}'));
          expect(keyed('btn_test_${platform.name}'), findsOneWidget);
        }
        for (final button in ['btn_add_tg_channel', 'btn_add_preset']) {
          await tap(tester, keyed(button));
          expect(find.byType(AlertDialog), findsOneWidget);
          await press(tester, LogicalKeyboardKey.escape);
          expect(find.byType(AlertDialog), findsNothing);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
