part of 'settings_page.dart';

void _metadataError(BuildContext context) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(context.l10n.noticePersistenceError)),
    );
}

// Reject pasted credentials before they enter the editor or legacy settings.
TextInputFormatter _metadataFormatter(BuildContext context) =>
    TextInputFormatter.withFunction((oldValue, next) {
      final text = next.text.trim();
      if (!StudioViewModel.isSafeMetadata(text)) {
        _metadataError(context);
        return oldValue;
      }
      return next;
    });

Widget _row(List<Widget> children) => Wrap(
  spacing: 8,
  runSpacing: 6,
  crossAxisAlignment: WrapCrossAlignment.center,
  children: children,
);

extension _AccountsCard on _SettingsPageState {
  Widget _platforms() {
    final l = context.l10n;
    return _card(l.settingsAccountsTitle, [
      _presets(),
      _platformTile(
        PlatformKind.telegram,
        l.settingsTgBotsTitle,
        'btn_add_tg_bot',
        l.actionAddTgBot,
      ),
      _platformTile(
        PlatformKind.instagram,
        l.settingsIgAccountsTitle,
        'btn_add_ig_account',
        l.actionAddIgAccount,
      ),
      _platformTile(
        PlatformKind.pinterest,
        l.settingsPinAccountsTitle,
        'btn_add_pin_account',
        l.actionAddPinAccount,
      ),
    ], key: const Key('settings_platforms_card'));
  }

  Widget _presets() {
    final l = context.l10n;
    final presets = vm.accountPresets;
    return Column(
      key: const Key('settings_presets_section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: 8,
          children: [
            Text(l.settingsPresetsTitle, style: context.textTheme.titleSmall),
            FilledButton.tonalIcon(
              key: const Key('btn_add_preset'),
              onPressed: () => _editPreset(),
              icon: const Icon(Icons.add_rounded),
              label: Text(l.actionAddPreset),
            ),
          ],
        ),
        if (presets.isEmpty)
          _note(l.settingsPresetsEmpty)
        else
          _grid([for (final preset in presets) _presetTile(preset)]),
      ],
    );
  }

  Widget _grid(List<Widget> children) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final columns = (constraints.maxWidth / (310 * scale)).floor().clamp(
        1,
        children.length,
      );
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final child in children)
            SizedBox(
              width: (constraints.maxWidth + 12) / columns - 12,
              child: child,
            ),
        ],
      );
    },
  );

  Widget _presetTile(AccountPreset preset) {
    final l = context.l10n;
    final active = vm.activePreset?.id == preset.id;
    final targets = {
      PlatformKind.telegram: vm
          .telegramChannelById(preset.telegramChannelId)
          ?.displayName,
      PlatformKind.instagram: vm
          .accountById(preset.instagramAccountId)
          ?.displayName,
      PlatformKind.pinterest: vm
          .accountById(preset.pinterestAccountId)
          ?.displayName,
    };
    return FpSurfaceCard(
      key: Key('preset_item_${preset.id}'),
      borderColor: active ? context.colorScheme.primary : null,
      tone: active ? FpSurfaceCardTone.wash : FpSurfaceCardTone.elevated,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Row(
            spacing: 8,
            children: [
              CircleAvatar(
                radius: MediaQuery.textScalerOf(context).scale(20),
                backgroundColor: context.colorScheme.secondaryContainer,
                child: Text(
                  preset.name
                      .trim()
                      .split(RegExp(r'\s+'))
                      .take(2)
                      .map((word) => word.characters.take(1))
                      .join()
                      .toUpperCase(),
                  style: context.textTheme.labelMedium?.copyWith(
                    color: context.colorScheme.onSecondaryContainer,
                  ),
                ),
              ),
              Expanded(
                child: _row([
                  Text(preset.name, style: context.textTheme.titleSmall),
                  if (active) _defaultBadge(),
                ]),
              ),
            ],
          ),
          for (final entry in targets.entries)
            Row(
              spacing: 8,
              children: [
                Icon(
                  platformIcon(entry.key),
                  size: 16,
                  semanticLabel: platformLabel(l, entry.key),
                ),
                Flexible(
                  child: Text(
                    entry.value ?? l.presetNoneOption,
                    style: context.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: context.colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          _row([
            if (!active)
              TextButton(
                key: Key('btn_default_preset_${preset.id}'),
                onPressed: () => vm.setActivePreset(preset.id),
                child: Text(l.actionSetDefault),
              ),
            IconButton(
              key: Key('btn_edit_preset_${preset.id}'),
              tooltip: l.actionEditPreset,
              onPressed: () => _editPreset(preset),
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              key: Key('btn_delete_preset_${preset.id}'),
              tooltip: l.actionDeletePreset,
              onPressed: () => vm.deleteAccountPreset(preset.id),
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _defaultBadge() =>
      FpStatusBadge(label: context.l10n.badgeDefault, icon: Icons.star_rounded);

  AnimationStyle get _motion {
    final duration = AppMotion.duration(context, AppMotion.medium);
    return AnimationStyle(
      duration: duration,
      reverseDuration: duration,
      curve: AppMotion.standard,
    );
  }

  Future<void> _editPreset([AccountPreset? preset]) => showDialog<void>(
    context: context,
    animationStyle: _motion,
    builder: (_) => _AccountEditorDialog(vm: vm, preset: preset),
  );

  Widget _platformTile(
    PlatformKind platform,
    String title,
    String addId,
    String addLabel,
  ) {
    final l = context.l10n;
    final items = vm.accountsFor(platform);
    final account = vm.settingsAccount(platform, _selectedIds[platform]);
    final service = ConnectionServiceKind.values.byName(platform.name);
    final standard =
        account?.standardAccess ?? vm.settings.pinterestStandardAccess;
    final channels = platform == PlatformKind.telegram && account != null
        ? vm.telegramChannelsForBot(account.id)
        : const <TelegramChannel>[];
    final primary =
        channels.where((c) => c.isDefault).firstOrNull ?? channels.firstOrNull;
    return Material(
      color: context.colorScheme.surfaceContainer,
      clipBehavior: Clip.antiAlias,
      borderRadius: AppRadii.smBorder,
      child: ExpansionTile(
        key: Key('platform_tile_${platform.name}'),
        shape: const Border(),
        collapsedShape: const Border(),
        expansionAnimationStyle: _motion,
        tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        title: _row([
          Icon(platformIcon(platform), size: 20),
          Text(title, style: context.textTheme.titleSmall),
          _status(service, account: account, channelId: primary?.id),
          if (platform == PlatformKind.pinterest)
            FpStatusBadge(
              label: standard
                  ? l.settingsStatusStandard
                  : l.settingsStatusTrial,
              tone: standard ? FpStatusTone.neutral : FpStatusTone.warning,
              showDot: false,
            ),
        ]),
        children: [
          Column(
            spacing: 12,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _row([
                for (final item in items)
                  FpFilterChip(
                    key: Key('account_tab_${item.id}'),
                    icon: item.isDefault ? Icons.star_rounded : null,
                    label: platform == PlatformKind.telegram
                        ? '${item.displayName} · ${vm.telegramChannelsForBot(item.id).length}'
                        : item.displayName,
                    tooltip: item.isDefault
                        ? '${item.displayName} · ${l.badgeDefault}'
                        : item.displayName,
                    selected: account?.id == item.id,
                    onSelected: (_) => _selectAccount(item),
                  ),
                OutlinedButton.icon(
                  key: Key(addId),
                  onPressed: () {
                    final name = platform == PlatformKind.telegram
                        ? l.settingsTgSectionTitle.replaceFirstMapped(
                            RegExp(r' [a-z]'),
                            (match) => match[0]!.toUpperCase(),
                          )
                        : platformLabel(l, platform);
                    _selectAccount(
                      vm.addAccount(
                        platform: platform,
                        label: '$name ${items.length + 1}',
                      ),
                    );
                  },
                  icon: const Icon(Icons.add_rounded),
                  label: Text(addLabel),
                ),
              ]),
              if (account != null) ...[
                _input(
                  'settings_account_label_${account.id}',
                  platform == PlatformKind.telegram
                      ? l.settingsBotNameLabel
                      : l.settingsAccountLabelField,
                  account.label,
                  (text) => vm.updateAccount(account.copyWith(label: text)),
                  entityId: account.id,
                ),
                _row([
                  if (account.handle.isNotEmpty)
                    Text(
                      account.handle,
                      style: context.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  if (account.isDefault)
                    _defaultBadge()
                  else
                    TextButton(
                      key: Key('btn_default_account_${account.id}'),
                      onPressed: () => vm.setDefaultAccount(account.id),
                      child: Text(l.actionSetDefault),
                    ),
                  IconButton(
                    key: Key('btn_delete_account_${account.id}'),
                    icon: const Icon(Icons.delete_outline_rounded),
                    tooltip: l.actionDeleteAccount,
                    onPressed: () => _confirmDelete(account, channels.length),
                  ),
                ]),
              ],
              ...switch (platform) {
                PlatformKind.telegram => _telegram(account, channels, primary),
                PlatformKind.instagram => _instagram(account),
                PlatformKind.pinterest => _pinterest(account, standard),
              },
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(PlatformAccount account, int count) async {
    final l = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: _motion,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(l.settingsConfirmDeleteAccountTitle),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Text(account.displayName, style: context.textTheme.titleSmall),
            Text(
              count > 0
                  ? l.settingsConfirmDeleteBotBody(count)
                  : l.settingsConfirmDeleteAccountBody,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.actionCancel),
          ),
          FilledButton(
            key: const Key('btn_confirm_delete_account'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.actionConfirmDelete),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await vm.deleteAccount(account.id);
  }

  Widget _credential(
    PlatformAccount? account,
    String id,
    String label,
    String legacyKey,
    String Function(String) scopedKey,
  ) {
    // A first save replaces the temporary demo collection with real accounts.
    final demo = vm.isDemoAccounts && account != null;
    return _SecretVaultField(
      key: Key('vault_$id'),
      vm: vm,
      id: id,
      label: label,
      secretKey: account == null ? legacyKey : scopedKey(account.id),
      firstSaveKey: demo ? legacyKey : null,
      hasSaved: account == null
          ? vm.hasSecret(legacyKey)
          : vm.hasAccountSecret(account.platform, account.id, key: legacyKey),
    );
  }

  List<Widget> _telegram(
    PlatformAccount? bot,
    List<TelegramChannel> channels,
    TelegramChannel? primary,
  ) {
    final l = context.l10n;
    return [
      _credential(
        bot,
        'secret_tg_bot_token',
        l.settingsTgBotTokenLabel,
        SecretKeys.telegramBotToken,
        SecretKeys.telegramBotTokenFor,
      ),
      if (bot != null) ...[
        _check(
          ConnectionServiceKind.telegram,
          () => vm.testAccountConnection(bot.id),
          target: bot.id,
          buttonId: channels.isEmpty ? null : 'btn_test_tg_bot_${bot.id}',
        ),
        const Divider(height: 1),
        _row([
          Text(l.settingsTgChannelLabel, style: context.textTheme.titleSmall),
          OutlinedButton.icon(
            key: const Key('btn_add_tg_channel'),
            onPressed: () => showDialog<void>(
              context: context,
              animationStyle: _motion,
              builder: (_) => _AccountEditorDialog(vm: vm, bot: bot),
            ),
            icon: const Icon(Icons.add_rounded),
            label: Text(l.actionAddTgChannel),
          ),
        ]),
        if (channels.isEmpty) _note(l.settingsNoTgChannels),
      ],
      if (bot == null || (bot.isDefault && channels.isEmpty))
        ..._firstChannel(bot),
      if (bot == null)
        _check(ConnectionServiceKind.telegram, vm.testTelegramConnection),
      for (final channel in channels)
        _channelCard(channel, channel.id == primary?.id),
    ];
  }

  List<Widget> _firstChannel(PlatformAccount? bot) {
    final l = context.l10n;
    // The global default channel can belong to a different bot.
    final legacy = vm.defaultTelegramChannel == null;
    final id = bot?.id ?? StudioViewModel.defaultTelegramBotId;
    String discussion() => legacy
        ? vm.settings.telegramDiscussionGroupId
        : _controllers['$id:settings_tg_discussion']?.text ?? '';
    return [
      KeyedSubtree(
        key: _primaryChannelField,
        child: _input(
          'settings_tg_channel',
          l.settingsTgChannelLabel,
          legacy ? vm.settings.telegramChannelId : '',
          (text) {
            if (legacy) {
              vm.setTelegramConfig(channelId: text);
            } else if (text.trim().isNotEmpty) {
              vm.addTelegramChannel(
                accountId: id,
                channelId: text,
                discussionGroupId: discussion(),
              );
            }
          },
          entityId: id,
        ),
      ),
      _input(
        'settings_tg_discussion',
        l.settingsTgDiscussionLabel,
        discussion(),
        (text) {
          if (legacy) vm.setTelegramConfig(discussionGroupId: text);
        },
        hint: l.settingsTgDiscussionHint,
        entityId: id,
      ),
    ];
  }

  Widget _channelCard(TelegramChannel channel, bool primary) {
    final l = context.l10n;
    final id = channel.id;
    final suffix = primary ? '' : '_$id';
    return FpSurfaceCard(
      key: Key('tg_channel_card_$id'),
      padding: const EdgeInsets.all(12),
      borderRadius: AppRadii.smBorder,
      child: Column(
        spacing: 12,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _row([
            Text(channel.displayName, style: context.textTheme.titleSmall),
            if (channel.isDefault) _defaultBadge(),
            FpStatusBadge(
              label: channel.hasDiscussionGroup
                  ? l.routingDiscussionLinked
                  : l.routingNoDiscussion,
              tone: channel.hasDiscussionGroup
                  ? FpStatusTone.ok
                  : FpStatusTone.neutral,
            ),
            if (!channel.isDefault)
              TextButton(
                key: Key('btn_default_tg_channel_$id'),
                onPressed: () => vm.setDefaultTelegramChannel(id),
                child: Text(l.actionSetDefault),
              ),
            IconButton(
              key: Key('btn_delete_tg_channel_$id'),
              onPressed: () => vm.deleteTelegramChannel(id),
              tooltip: l.actionConfirmDelete,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ]),
          _grid([
            KeyedSubtree(
              key: primary ? _primaryChannelField : null,
              child: _input(
                'settings_tg_channel$suffix',
                l.settingsTgChannelLabel,
                channel.channelId,
                (text) => vm.updateTelegramChannel(
                  channel.copyWith(
                    channelId: text,
                    label: channel.label == channel.channelId ? text : null,
                  ),
                ),
                entityId: id,
              ),
            ),
            _input(
              'settings_tg_channel_label_$id',
              l.settingsChannelNameLabel,
              channel.label,
              (text) => vm.updateTelegramChannel(channel.copyWith(label: text)),
              entityId: id,
            ),
            _input(
              'settings_tg_discussion$suffix',
              l.settingsTgDiscussionLabel,
              channel.discussionGroupId,
              (text) => vm.updateTelegramChannel(
                channel.copyWith(discussionGroupId: text),
              ),
              entityId: id,
              hint: l.settingsTgDiscussionHint,
            ),
          ]),
          _check(
            ConnectionServiceKind.telegram,
            () => vm.testTelegramChannelConnection(id),
            target: 'ch:$id',
            buttonId: primary ? null : 'btn_verify_tg_channel_$id',
            label: l.actionVerifyChannel,
          ),
        ],
      ),
    );
  }

  List<Widget> _instagram(PlatformAccount? account) {
    final l = context.l10n;
    final id = account?.id ?? StudioViewModel.defaultInstagramAccountId;
    final pending = _pendingInstagramIds[id];
    final storedId = account?.externalId ?? vm.settings.instagramUserId;
    final mode = pending != null
        ? InstagramAuthMode.facebookBusinessSystemUser
        : account?.instagramAuthMode ?? vm.settings.instagramAuthMode;
    final unified = mode == InstagramAuthMode.facebookBusinessSystemUser;
    void edit(InstagramAuthMode next, String text) {
      if (next == InstagramAuthMode.facebookBusinessSystemUser &&
          !StudioViewModel.isInstagramAccountId(text)) {
        _setPendingInstagramId(id, text);
        return;
      }
      if (_pendingInstagramIds.containsKey(id)) {
        _setPendingInstagramId(id, null);
      }
      if (account == null) {
        vm.setInstagramConfig(authMode: next, userId: text);
      } else {
        vm.updateAccount(
          account.copyWith(instagramAuthMode: next, externalId: text),
        );
      }
    }

    return [
      Text(l.settingsIgAuthModeLabel, style: context.textTheme.labelLarge),
      FpSegmentedPill<InstagramAuthMode>(
        key: const Key('settings_ig_mode_switcher'),
        expand: true,
        semanticLabel: l.settingsIgAuthModeLabel,
        selected: mode,
        onSelected: (value) => edit(value, storedId),
        items: [
          FpSegmentItem(
            value: InstagramAuthMode.facebookBusinessSystemUser,
            label: l.settingsIgModeUnified,
            tooltip: l.settingsIgModeUnified,
          ),
          FpSegmentItem(
            value: InstagramAuthMode.instagramLogin,
            label: l.settingsIgModeLogin,
            tooltip: l.settingsIgModeLogin,
          ),
        ],
      ),
      Text(
        unified ? l.settingsIgUnifiedNote : l.settingsIgLoginNote,
        style: context.textTheme.bodyMedium?.copyWith(
          color: context.colorScheme.onSurface,
        ),
      ),
      _input(
        'settings_ig_user_id',
        unified ? l.settingsIgAccountIdLabel : l.settingsIgUserIdLabel,
        pending ?? storedId,
        (text) => edit(mode, text),
        errorText: pending == null ? null : l.igAccountIdRequired,
        hint: unified
            ? l.settingsIgAccountIdUnifiedHint
            : l.settingsIgUserIdLoginHint,
        entityId: id,
      ),
      if (pending == null)
        _credential(
          account,
          'secret_ig_token_${mode.name}',
          unified ? l.settingsIgSystemUserTokenLabel : l.settingsIgTokenLabel,
          SecretKeys.instagramTokenFor(mode),
          (id) => SecretKeys.instagramTokenForAccount(id, mode),
        ),
      if (!unified) ...[
        _input(
          'settings_ig_app_id',
          l.settingsIgAppIdLabel,
          account?.appId ?? vm.settings.instagramAppId,
          (text) => account == null
              ? vm.setInstagramConfig(appId: text)
              : vm.updateAccount(account.copyWith(appId: text)),
          entityId: id,
        ),
        _credential(
          account,
          'secret_ig_app_secret',
          l.settingsIgAppSecretLabel,
          SecretKeys.instagramAppSecret,
          SecretKeys.instagramAppSecretFor,
        ),
      ],
      if (pending == null)
        _check(
          ConnectionServiceKind.instagram,
          account == null
              ? vm.testInstagramConnection
              : () => vm.testAccountConnection(id),
          target: account?.id,
        ),
    ];
  }

  List<Widget> _pinterest(PlatformAccount? account, bool standard) {
    final l = context.l10n;
    final id = account?.id;
    final syncing = vm.isSyncingBoardsFor(id);
    return [
      Text(l.settingsPinAccessTierLabel, style: context.textTheme.labelLarge),
      FpSegmentedPill<bool>(
        key: const Key('settings_pin_tier_switcher'),
        expand: true,
        semanticLabel: l.settingsPinAccessTierLabel,
        selected: standard,
        onSelected: (value) => account == null
            ? vm.setPinterestConfig(standardAccess: value)
            : vm.updateAccount(account.copyWith(standardAccess: value)),
        items: [
          FpSegmentItem(
            value: false,
            label: l.settingsPinTierTrial,
            tooltip: l.settingsPinTierTrial,
          ),
          FpSegmentItem(
            value: true,
            label: l.settingsPinTierStandard,
            tooltip: l.settingsPinTierStandard,
          ),
        ],
      ),
      _input(
        'settings_pin_app_id',
        l.settingsPinAppIdLabel,
        account?.appId ?? vm.settings.pinterestAppId,
        (text) => account == null
            ? vm.setPinterestConfig(appId: text)
            : vm.updateAccount(account.copyWith(appId: text)),
        entityId: id ?? StudioViewModel.defaultPinterestAccountId,
      ),
      _credential(
        account,
        'secret_pin_app_secret',
        l.settingsPinAppSecretLabel,
        SecretKeys.pinterestAppSecret,
        SecretKeys.pinterestAppSecretFor,
      ),
      _credential(
        account,
        'secret_pin_token',
        l.settingsPinTokenLabel,
        SecretKeys.pinterestAccessToken,
        SecretKeys.pinterestAccessTokenFor,
      ),
      _credential(
        account,
        'secret_pin_refresh_token',
        l.settingsPinRefreshTokenLabel,
        SecretKeys.pinterestRefreshToken,
        SecretKeys.pinterestRefreshTokenFor,
      ),
      _check(
        ConnectionServiceKind.pinterest,
        account == null
            ? vm.testPinterestConnection
            : () => vm.testAccountConnection(account.id),
        target: id,
      ),
      _row([
        OutlinedButton.icon(
          key: const Key('btn_settings_sync_boards'),
          onPressed: syncing
              ? null
              : () => vm.syncPinterestBoards(accountId: id),
          icon: const Icon(Icons.sync_rounded, size: 16),
          label: Text(syncing ? l.actionSyncingBoards : l.actionSyncBoards),
        ),
        if (vm.hasRealCachedBoardsFor(id))
          FpStatusBadge(
            label: l.settingsPinBoardsSynced(vm.boardsForAccount(id).length),
            tone: FpStatusTone.ok,
            showDot: false,
          ),
      ]),
    ];
  }
}

class _AccountEditorDialog extends StatefulWidget {
  const _AccountEditorDialog({required this.vm, this.preset, this.bot});
  final StudioViewModel vm;
  final AccountPreset? preset;
  final PlatformAccount? bot;

  @override
  State<_AccountEditorDialog> createState() => _AccountEditorDialogState();
}

class _AccountEditorDialogState extends State<_AccountEditorDialog> {
  late final _name = TextEditingController(text: widget.preset?.name);
  late String? _telegram = widget.preset?.telegramChannelId;
  late String? _instagram = widget.preset?.instagramAccountId;
  late String? _pinterest = widget.preset?.pinterestAccountId;
  String _label = '';
  String _discussion = '';
  bool _invalid = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final bot = widget.bot;
    try {
      if (bot == null) {
        widget.vm.saveAccountPreset(
          id: widget.preset?.id,
          name: _name.text,
          telegramChannelId: _telegram,
          instagramAccountId: _instagram,
          pinterestAccountId: _pinterest,
        );
      } else {
        widget.vm.addTelegramChannel(
          accountId: bot.id,
          channelId: _name.text,
          label: _label,
          discussionGroupId: _discussion,
        );
      }
      Navigator.pop(context);
    } on FormatException {
      setState(() => _invalid = true);
    }
  }

  Widget _dropdown(
    String key,
    String label,
    String? value,
    Map<String, String> options,
    ValueChanged<String?> select,
  ) => InputDecorator(
    decoration: InputDecoration(labelText: label),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        key: Key(key),
        isExpanded: true,
        value: value,
        itemHeight: null,
        onChanged: (id) => setState(() => select(id)),
        items: [
          for (final entry in <String?, String>{
            null: context.l10n.presetNoneOption,
            ...options,
          }.entries)
            DropdownMenuItem<String>(
              value: entry.key,
              child: Text(
                entry.value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final vm = widget.vm;
    final l = context.l10n;
    final channel = widget.bot != null;
    final formatters = [_metadataFormatter(context)];
    return AlertDialog(
      key: Key(channel ? 'tg_channel_editor_dialog' : 'preset_editor_dialog'),
      scrollable: true,
      title: Text(
        channel
            ? l.actionAddTgChannel
            : widget.preset == null
            ? l.actionAddPreset
            : l.actionEditPreset,
      ),
      content: SizedBox(
        width: 460,
        child: Column(
          spacing: 16,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: Key(channel ? 'input_tg_channel_id' : 'input_preset_name'),
              controller: _name,
              autofocus: true,
              decoration: InputDecoration(
                labelText: channel
                    ? l.settingsTgChannelLabel
                    : l.presetNameLabel,
              ),
              inputFormatters: formatters,
              onChanged: (_) => setState(() => _invalid = false),
            ),
            if (channel) ...[
              TextField(
                key: const Key('input_tg_channel_label'),
                decoration: InputDecoration(
                  labelText: l.settingsChannelNameLabel,
                ),
                inputFormatters: formatters,
                onChanged: (text) => _label = text,
              ),
              TextField(
                key: const Key('input_tg_discussion'),
                decoration: InputDecoration(
                  labelText: l.settingsTgDiscussionLabel,
                ),
                inputFormatters: formatters,
                onChanged: (text) => _discussion = text,
              ),
            ] else ...[
              _dropdown(
                'dropdown_preset_tg',
                l.presetTelegramChannelLabel,
                _telegram,
                {
                  for (final c in vm.telegramChannels)
                    c.id: c.displayName == c.channelId
                        ? c.channelId
                        : '${c.displayName} · ${c.channelId}',
                },
                (id) => _telegram = id,
              ),
              _dropdown(
                'dropdown_preset_ig',
                l.presetInstagramAccountLabel,
                _instagram,
                {
                  for (final a in vm.accountsFor(PlatformKind.instagram))
                    a.id: a.displayName,
                },
                (id) => _instagram = id,
              ),
              _dropdown(
                'dropdown_preset_pin',
                l.presetPinterestAccountLabel,
                _pinterest,
                {
                  for (final a in vm.accountsFor(PlatformKind.pinterest))
                    a.id: a.displayName,
                },
                (id) => _pinterest = id,
              ),
            ],
            if (_invalid)
              Text(
                l.noticePersistenceError,
                style: context.textTheme.bodySmall?.copyWith(
                  color: context.colorScheme.error,
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.actionCancel),
        ),
        FilledButton(
          key: Key(channel ? 'btn_save_tg_channel' : 'btn_save_preset'),
          onPressed: _name.text.trim().isEmpty ? null : _save,
          child: Text(l.actionSave),
        ),
      ],
    );
  }
}
