import 'dart:async';

import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';

import '../../state/studio_view_model.dart';
import '../l10n_helpers.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.viewModel});

  final StudioViewModel viewModel;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _controllers = <String, TextEditingController>{};
  StudioViewModel get vm => widget.viewModel;

  @override
  void initState() {
    super.initState();
    if (vm.siglipStatus == null && vm.isMediaCoreAvailable) {
      unawaited(vm.refreshSiglipStatus());
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: vm,
    builder: (context, _) => LayoutBuilder(
      builder: (context, constraints) {
        final appearance = _appearance();
        final ai = _ai();
        final defaults = _defaults();
        final platforms = _platforms();
        final staging = _staging();
        final siglip = _SiglipModelCard(viewModel: vm);

        Widget stack(List<Widget> cards) => Column(
          spacing: 16,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: cards,
        );

        final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final twoColThreshold = textScale > 1.3 ? 1080.0 : 820.0;

        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: textScale <= 1.6 && constraints.maxWidth >= twoColThreshold
                  ? stack([
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 16,
                        children: [
                          Expanded(
                            child: stack([appearance, defaults, platforms]),
                          ),
                          Expanded(child: stack([ai, staging])),
                        ],
                      ),
                      siglip,
                    ])
                  : stack([
                      appearance,
                      ai,
                      defaults,
                      platforms,
                      staging,
                      siglip,
                    ]),
            ),
          ),
        );
      },
    ),
  );

  Widget _card(String title, List<Widget> children, {Key? key}) =>
      FpSurfaceCard(
        key: key,
        padding: const EdgeInsets.all(18),
        child: FocusTraversalGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: context.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              ...children,
            ],
          ),
        ),
      );

  Widget _note(String text) => Text(
    text,
    style: context.textTheme.bodySmall?.copyWith(
      color: context.colorScheme.onSurfaceVariant,
    ),
  );

  Widget _appearance() {
    final l = context.l10n;
    final settings = vm.settings;
    final backend = vm.secretVaultBackendName;
    return _card(l.settingsAppearanceTitle, [
      _note(l.settingsAppearanceDesc),
      FpSegmentedPill<CanvasModePreference>(
        key: const Key('settings_canvas_switcher'),
        semanticLabel: l.settingsCanvasSemantics,
        expand: true,
        selected: settings.canvasMode,
        onSelected: vm.setCanvasMode,
        items: [
          FpSegmentItem(
            value: CanvasModePreference.neutral,
            label: l.settingsCanvasNeutral,
            tooltip: l.settingsCanvasNeutral,
          ),
          FpSegmentItem(
            value: CanvasModePreference.dynamicMaterialYou,
            label: l.settingsCanvasDynamic,
            tooltip: l.settingsCanvasDynamic,
          ),
        ],
      ),
      FpSegmentedPill<AppBrightnessPreference>(
        key: const Key('settings_brightness_switcher'),
        semanticLabel: l.settingsBrightnessSemantics,
        expand: true,
        selected: settings.brightness == AppBrightnessPreference.light
            ? AppBrightnessPreference.light
            : AppBrightnessPreference.dark,
        onSelected: vm.setBrightness,
        items: [
          FpSegmentItem(
            value: AppBrightnessPreference.dark,
            label: l.settingsBrightnessDark,
            icon: Icons.dark_mode_outlined,
          ),
          FpSegmentItem(
            value: AppBrightnessPreference.light,
            label: l.settingsBrightnessLight,
            icon: Icons.light_mode_outlined,
          ),
        ],
      ),
      Text(l.settingsLanguageLabel, style: context.textTheme.labelLarge),
      FpSegmentedPill<String>(
        key: const Key('settings_language_switcher'),
        semanticLabel: l.settingsLanguageLabel,
        expand: true,
        selected: settings.localeCode,
        onSelected: vm.setLocaleCode,
        items: [
          FpSegmentItem(value: 'en', label: l.settingsLanguageEn),
          FpSegmentItem(value: 'ru', label: l.settingsLanguageRu),
        ],
      ),
      const Divider(height: 1),
      Column(
        key: const Key('settings_storage_status'),
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(l.settingsStorageTitle, style: context.textTheme.labelLarge),
              FpStatusBadge(
                label: vm.isPersistentStorageActive
                    ? l.settingsStorageSqliteReady
                    : l.settingsStorageMemoryOnly,
                tone: vm.isPersistentStorageActive
                    ? FpStatusTone.ok
                    : FpStatusTone.warning,
              ),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                l.settingsStorageVaultLabel,
                style: context.textTheme.labelLarge,
              ),
              FpStatusBadge(
                label: backend ?? l.settingsStatusNotConfigured,
                tone: backend == null
                    ? FpStatusTone.warning
                    : FpStatusTone.neutral,
                icon: Icons.lock_outline,
              ),
            ],
          ),
        ],
      ),
    ]);
  }

  Widget _input(
    String id,
    String label,
    String value,
    ValueChanged<String> onChanged, {
    String? hint,
  }) {
    final controller = _controllers.putIfAbsent(
      id,
      () => TextEditingController(text: value),
    );
    // Keep auto-detected IDs in sync without disturbing an active IME selection.
    if (controller.text != value) {
      controller.value = TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      );
    }
    return TextField(
      key: Key(id),
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        helperText: hint,
        helperMaxLines: 3,
      ),
      onChanged: onChanged,
    );
  }

  Widget _dropdown<T extends Object>(
    String id,
    T? value,
    Map<T, String> labels,
    ValueChanged<T> onChanged, {
    String? label,
  }) => InputDecorator(
    decoration: InputDecoration(labelText: label),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        key: Key(id),
        value: value,
        isExpanded: true,
        isDense: true,
        onChanged: (next) {
          if (next != null) onChanged(next);
        },
        items: [
          for (final entry in labels.entries)
            DropdownMenuItem<T>(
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

  Widget _secret(String id, String key, String label) => _SecretVaultField(
    key: ValueKey(key),
    vm: vm,
    id: id,
    secretKey: key,
    label: label,
  );

  Widget _ai() {
    final l = context.l10n;
    final settings = vm.settings;
    final custom = _controllers.putIfAbsent(
      'settings_ai_custom_model',
      TextEditingController.new,
    );
    void submit(String value) {
      if (value.trim().isEmpty) return;
      vm.setAiModel(value);
      custom.clear();
    }

    return _card(l.settingsAiTitle, [
      _input(
        'settings_ai_url',
        l.settingsAiUrlLabel,
        settings.aiBaseUrl,
        vm.setAiBaseUrl,
      ),
      _dropdown<String>(
        'settings_ai_model',
        settings.aiModel.isEmpty ? null : settings.aiModel,
        {
          for (final id in vm.selectableAiModels)
            id: switch (id) {
              'gemma4:e4b' => l.settingsAiModelGemma4b,
              'gemma4:e2b' => l.settingsAiModelGemma2b,
              'qwen3-vl:4b' => l.settingsAiModelQwen4b,
              _ => id,
            },
        },
        vm.setAiModel,
        label: l.settingsAiModelLabel,
      ),
      TextField(
        key: const Key('settings_ai_custom_model'),
        controller: custom,
        decoration: InputDecoration(
          isDense: true,
          labelText: l.settingsAiCustomModelHint,
          suffixIcon: IconButton(
            tooltip: l.actionSave,
            icon: const Icon(Icons.check_rounded),
            onPressed: () => submit(custom.text),
          ),
        ),
        onSubmitted: submit,
      ),
      _secret(
        'secret_ai_api_key',
        SecretKeys.aiApiKey,
        l.settingsAiApiKeyLabel,
      ),
      _check(ConnectionServiceKind.ai, vm.testAiConnection),
      _note(l.settingsAiFootNote),
    ]);
  }

  Widget _defaults() {
    final l = context.l10n;
    final s = vm.settings;
    Widget toggle(
      String id,
      String label,
      bool value,
      ValueChanged<bool> change,
    ) => SwitchListTile(
      key: Key(id),
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      shape: const RoundedRectangleBorder(borderRadius: AppRadii.smBorder),
      title: Text(label, style: context.textTheme.bodyMedium),
      value: value,
      onChanged: change,
    );

    return _card(l.settingsDefaultsTitle, [
      _note(l.settingsDefaultsDesc),
      Column(
        children: [
          toggle(
            'switch_default_strip_gps',
            l.settingsDefaultStripGps,
            s.defaultStripGps,
            vm.setDefaultStripGps,
          ),
          toggle(
            'switch_default_exif_ai',
            l.settingsDefaultExifToAi,
            s.defaultIncludeExifInAi,
            vm.setDefaultIncludeExifInAi,
          ),
          toggle(
            'switch_default_tg_originals',
            l.settingsDefaultTgOriginals,
            s.defaultTgAttachOriginals,
            vm.setDefaultTgAttachOriginals,
          ),
          toggle(
            'switch_default_pinterest_all',
            l.settingsDefaultPinterestAll,
            s.pinterestDefaultAllPhotos,
            vm.setPinterestDefaultAllPhotos,
          ),
        ],
      ),
    ], key: const Key('settings_defaults_card'));
  }

  Widget _platforms() {
    final l = context.l10n;
    final s = vm.settings;
    final unified =
        s.instagramAuthMode == InstagramAuthMode.facebookBusinessSystemUser;
    return _card(l.settingsPlatformsTitle, [
      _tile(ConnectionServiceKind.telegram, l.settingsTgSectionTitle, [
        _secret(
          'secret_tg_bot_token',
          SecretKeys.telegramBotToken,
          l.settingsTgBotTokenLabel,
        ),
        _input(
          'settings_tg_channel',
          l.settingsTgChannelLabel,
          s.telegramChannelId,
          (value) => vm.setTelegramConfig(channelId: value),
        ),
        _input(
          'settings_tg_discussion',
          l.settingsTgDiscussionLabel,
          s.telegramDiscussionGroupId,
          (value) => vm.setTelegramConfig(discussionGroupId: value),
          hint: l.settingsTgDiscussionHint,
        ),
        _check(ConnectionServiceKind.telegram, vm.testTelegramConnection),
      ]),
      _tile(ConnectionServiceKind.instagram, l.settingsIgSectionTitle, [
        Text(l.settingsIgAuthModeLabel, style: context.textTheme.labelLarge),
        FpSegmentedPill<InstagramAuthMode>(
          key: const Key('settings_ig_mode_switcher'),
          expand: true,
          semanticLabel: l.settingsIgAuthModeLabel,
          selected: s.instagramAuthMode,
          onSelected: (mode) => vm.setInstagramConfig(authMode: mode),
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
        _note(unified ? l.settingsIgUnifiedNote : l.settingsIgLoginNote),
        _input(
          'settings_ig_user_id',
          unified ? l.settingsIgAccountIdLabel : l.settingsIgUserIdLabel,
          s.instagramUserId,
          (value) => vm.setInstagramConfig(userId: value),
          hint: unified
              ? l.settingsIgAccountIdUnifiedHint
              : l.settingsIgUserIdLoginHint,
        ),
        _secret(
          'secret_ig_token_${s.instagramAuthMode.name}',
          SecretKeys.instagramTokenFor(s.instagramAuthMode),
          unified ? l.settingsIgSystemUserTokenLabel : l.settingsIgTokenLabel,
        ),
        if (!unified) ...[
          _input(
            'settings_ig_app_id',
            l.settingsIgAppIdLabel,
            s.instagramAppId,
            (value) => vm.setInstagramConfig(appId: value),
          ),
          _secret(
            'secret_ig_app_secret',
            SecretKeys.instagramAppSecret,
            l.settingsIgAppSecretLabel,
          ),
        ],
        _check(ConnectionServiceKind.instagram, vm.testInstagramConnection),
      ]),
      _tile(ConnectionServiceKind.pinterest, l.settingsPinSectionTitle, [
        Text(l.settingsPinAccessTierLabel, style: context.textTheme.labelLarge),
        FpSegmentedPill<bool>(
          key: const Key('settings_pin_tier_switcher'),
          expand: true,
          semanticLabel: l.settingsPinAccessTierLabel,
          selected: s.pinterestStandardAccess,
          onSelected: (value) => vm.setPinterestConfig(standardAccess: value),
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
          s.pinterestAppId,
          (value) => vm.setPinterestConfig(appId: value),
        ),
        _secret(
          'secret_pin_app_secret',
          SecretKeys.pinterestAppSecret,
          l.settingsPinAppSecretLabel,
        ),
        _secret(
          'secret_pin_token',
          SecretKeys.pinterestAccessToken,
          l.settingsPinTokenLabel,
        ),
        _secret(
          'secret_pin_refresh_token',
          SecretKeys.pinterestRefreshToken,
          l.settingsPinRefreshTokenLabel,
        ),
        _check(ConnectionServiceKind.pinterest, vm.testPinterestConnection),
        if (vm.isLivePublishEnabled)
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                key: const Key('btn_settings_sync_boards'),
                onPressed: vm.isSyncingBoards
                    ? null
                    : () => unawaited(vm.syncPinterestBoards()),
                icon: const Icon(Icons.sync_rounded, size: 16),
                label: Text(
                  vm.isSyncingBoards
                      ? l.actionSyncingBoards
                      : l.actionSyncBoards,
                ),
              ),
              if (vm.hasRealCachedBoards)
                FpStatusBadge(
                  label: l.settingsPinBoardsSynced(vm.boards.length),
                  tone: FpStatusTone.ok,
                  showDot: false,
                ),
            ],
          ),
      ]),
    ], key: const Key('settings_platforms_card'));
  }

  Widget _tile(
    ConnectionServiceKind service,
    String title,
    List<Widget> children,
  ) {
    final l = context.l10n;
    final duration = AppMotion.duration(context, AppMotion.medium);
    return Material(
      color: context.colorScheme.surfaceContainer,
      clipBehavior: Clip.antiAlias,
      borderRadius: AppRadii.smBorder,
      child: ExpansionTile(
        key: Key('platform_tile_${service.name}'),
        shape: const Border(),
        collapsedShape: const Border(),
        expansionAnimationStyle: AnimationStyle(
          duration: duration,
          reverseDuration: duration,
          curve: AppMotion.standard,
        ),
        tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        title: Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(title, style: context.textTheme.titleSmall),
            _status(service),
            if (service == ConnectionServiceKind.pinterest)
              FpStatusBadge(
                label: vm.settings.pinterestStandardAccess
                    ? l.settingsStatusStandard
                    : l.settingsStatusTrial,
                tone: vm.settings.pinterestStandardAccess
                    ? FpStatusTone.neutral
                    : FpStatusTone.warning,
                showDot: false,
              ),
          ],
        ),
        children: [
          Column(
            spacing: 12,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ],
      ),
    );
  }

  Widget _staging() {
    final l = context.l10n;
    final s = vm.settings;
    return _card(l.settingsStagingTitle, [
      _dropdown<StagingProviderKind>(
        'settings_staging_provider',
        s.stagingProvider,
        {
          StagingProviderKind.cloudflareR2: l.settingsStagingR2,
          StagingProviderKind.cloudflaredTunnel: l.settingsStagingTunnel,
        },
        vm.setStagingProvider,
      ),
      if (s.stagingProvider == StagingProviderKind.cloudflareR2) ...[
        _input(
          'settings_r2_account_id',
          l.settingsR2AccountIdLabel,
          s.r2AccountId,
          (value) => vm.setR2Config(accountId: value),
        ),
        _input(
          'settings_r2_bucket',
          l.settingsR2BucketLabel,
          s.r2BucketName,
          (value) => vm.setR2Config(bucketName: value),
        ),
        _input(
          'settings_r2_public_url',
          l.settingsR2PublicUrlLabel,
          s.r2PublicBaseUrl,
          (value) => vm.setR2Config(publicBaseUrl: value),
        ),
        _secret(
          'secret_r2_access_key',
          SecretKeys.r2AccessKeyId,
          l.settingsR2AccessKeyLabel,
        ),
        _secret(
          'secret_r2_secret_key',
          SecretKeys.r2SecretAccessKey,
          l.settingsR2SecretKeyLabel,
        ),
      ] else
        _input(
          'settings_cloudflared_path',
          l.settingsCloudflaredPathLabel,
          s.cloudflaredBinaryPath,
          vm.setCloudflaredBinaryPath,
          hint: l.settingsCloudflaredPathHint,
        ),
      _check(ConnectionServiceKind.staging, vm.testStagingConnection),
      _note(l.settingsStagingFootNote),
    ], key: const Key('settings_staging_card'));
  }

  Widget _status(ConnectionServiceKind service) {
    final l = context.l10n;
    final s = vm.settings;
    final result = vm.connectionResult(service);
    final configured = switch (service) {
      ConnectionServiceKind.ai => s.aiBaseUrl.trim().isNotEmpty,
      ConnectionServiceKind.telegram => vm.hasSecret(
        SecretKeys.telegramBotToken,
      ),
      ConnectionServiceKind.instagram =>
        vm.hasSecret(SecretKeys.instagramTokenFor(s.instagramAuthMode)) &&
            (s.instagramAuthMode == InstagramAuthMode.instagramLogin ||
                s.instagramUserId.trim().isNotEmpty),
      ConnectionServiceKind.pinterest =>
        vm.hasSecret(SecretKeys.pinterestAccessToken) ||
            (s.pinterestAppId.isNotEmpty &&
                vm.hasSecret(SecretKeys.pinterestAppSecret)),
      ConnectionServiceKind.staging =>
        s.stagingProvider == StagingProviderKind.cloudflaredTunnel ||
            (s.r2AccountId.isNotEmpty &&
                s.r2BucketName.isNotEmpty &&
                s.r2PublicBaseUrl.isNotEmpty &&
                vm.hasSecret(SecretKeys.r2AccessKeyId) &&
                vm.hasSecret(SecretKeys.r2SecretAccessKey)),
    };
    final (label, tone) = switch (result) {
      ConnectionCheckResult(ok: false) => (
        l.settingsStatusError,
        FpStatusTone.error,
      ),
      ConnectionCheckResult(:final metadata)
          when metadata['mode'] != 'app_only' =>
        (l.settingsStatusConnected, FpStatusTone.ok),
      _ when configured => (l.settingsStatusConfigured, FpStatusTone.neutral),
      _ => (l.settingsStatusNotConfigured, FpStatusTone.neutral),
    };
    return FpStatusBadge(label: label, tone: tone);
  }

  Widget _check(
    ConnectionServiceKind service,
    Future<ConnectionCheckResult> Function() test,
  ) {
    final l = context.l10n;
    final busy = vm.isTestingConnection(service);
    final result = vm.connectionResult(service);
    return Column(
      spacing: 8,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.tonal(
              key: Key('btn_test_${service.name}'),
              onPressed: busy ? null : test,
              child: Text(
                busy ? l.actionTestingConnection : l.actionTestConnection,
              ),
            ),
            if (service == ConnectionServiceKind.ai ||
                service == ConnectionServiceKind.staging)
              _status(service),
          ],
        ),
        if (result != null)
          Semantics(
            container: true,
            liveRegion: true,
            child: _note(formatConnectionMessage(l, result)),
          ),
      ],
    );
  }
}

class _SecretVaultField extends StatefulWidget {
  const _SecretVaultField({
    super.key,
    required this.vm,
    required this.id,
    required this.secretKey,
    required this.label,
  });

  final StudioViewModel vm;
  final String id;
  final String secretKey;
  final String label;

  @override
  State<_SecretVaultField> createState() => _SecretVaultFieldState();
}

class _SecretVaultFieldState extends State<_SecretVaultField> {
  final _controller = TextEditingController();
  bool _obscure = true;
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _update({bool clear = false}) async {
    if (_busy || (!clear && _controller.text.trim().isEmpty)) return;
    setState(() {
      _busy = true;
      _obscure = true;
    });
    final ok = clear
        ? await widget.vm.clearSecret(widget.secretKey)
        : await widget.vm.saveSecret(widget.secretKey, _controller.text);
    if (!mounted) return;
    if (ok) _controller.clear();
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final saved = widget.vm.hasSecret(widget.secretKey);
    return Column(
      spacing: 6,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: Key(widget.id),
          controller: _controller,
          enabled: !_busy,
          obscureText: _obscure,
          autocorrect: false,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
          onSubmitted: (_) => _update(),
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: saved ? l.settingsSecretPlaceholderSaved : null,
            suffixIcon: IconButton(
              tooltip: _obscure ? l.actionShowSecret : l.actionHideSecret,
              icon: Icon(
                _obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
              onPressed: _busy
                  ? null
                  : () => setState(() => _obscure = !_obscure),
            ),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FpStatusBadge(
              label: saved ? l.settingsSecretSaved : l.settingsSecretNotSet,
              tone: saved ? FpStatusTone.ok : FpStatusTone.neutral,
            ),
            ValueListenableBuilder(
              valueListenable: _controller,
              builder: (context, value, _) => FilledButton.tonal(
                key: Key('btn_save_${widget.id}'),
                onPressed: _busy || value.text.trim().isEmpty ? null : _update,
                child: Text(l.actionSave),
              ),
            ),
            if (saved)
              TextButton(
                key: Key('btn_clear_${widget.id}'),
                onPressed: _busy ? null : () => _update(clear: true),
                child: Text(l.actionClear),
              ),
          ],
        ),
      ],
    );
  }
}

class _SiglipModelCard extends StatelessWidget {
  const _SiglipModelCard({required this.viewModel});

  final StudioViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final status = viewModel.siglipStatus;
    final available = viewModel.isMediaCoreAvailable;
    final state = status?.state ?? SiglipModelState.notDownloaded;

    final (String statusLabel, FpStatusTone statusTone) = switch (state) {
      SiglipModelState.ready => (
        l10n.settingsSiglipStatusReady,
        FpStatusTone.ok,
      ),
      SiglipModelState.downloading => (
        l10n.settingsSiglipStatusDownloading,
        FpStatusTone.neutral,
      ),
      SiglipModelState.error => (
        l10n.settingsSiglipStatusError,
        FpStatusTone.error,
      ),
      SiglipModelState.notDownloaded => (
        l10n.settingsSiglipStatusNotDownloaded,
        FpStatusTone.neutral,
      ),
    };

    final canReembed =
        available &&
        state == SiglipModelState.ready &&
        !viewModel.isReembedding &&
        !viewModel.isDemoWorkspace &&
        viewModel.hasMedia;

    return FpSurfaceCard(
      key: const Key('settings_siglip_card'),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(
                  l10n.settingsSiglipTitle,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              FpStatusBadge(
                label: available
                    ? l10n.settingsSiglipEngineCpu
                    : l10n.settingsSiglipEngineUnavailable,
                tone: available ? FpStatusTone.ok : FpStatusTone.warning,
              ),
              FpStatusBadge(
                label: statusLabel,
                tone: statusTone,
                showDot: false,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            state == SiglipModelState.error && status?.errorMessage != null
                ? status!.errorMessage!
                : l10n.settingsSiglipDesc,
            style: textTheme.bodySmall?.copyWith(
              color: state == SiglipModelState.error
                  ? scheme.error
                  : scheme.onSurfaceVariant,
            ),
          ),
          if (state == SiglipModelState.downloading) ...<Widget>[
            const SizedBox(height: 12),
            Semantics(
              container: true,
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  ClipRRect(
                    borderRadius: AppRadii.pillBorder,
                    child: FpLinearProgress(
                      key: const Key('siglip_download_progress'),
                      minHeight: 6,
                      value: status?.progress,
                      semanticsLabel: l10n.settingsSiglipStatusDownloading,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      if (status?.totalBytes != null && status!.totalBytes! > 0)
                        Text(
                          l10n.siglipDownloadProgress(
                            (status.bytesDownloaded / (1024 * 1024))
                                .toStringAsFixed(1),
                            (status.totalBytes! / (1024 * 1024))
                                .toStringAsFixed(1),
                          ),
                          style: textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      TextButton(
                        key: const Key('btn_cancel_siglip'),
                        onPressed: viewModel.cancelSiglipDownload,
                        child: Text(l10n.actionCancel),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              if (state != SiglipModelState.ready)
                FilledButton.tonalIcon(
                  key: const Key('btn_download_siglip'),
                  onPressed: available && state != SiglipModelState.downloading
                      ? () => unawaited(viewModel.downloadSiglipModel())
                      : null,
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: Text(l10n.actionDownloadSiglip),
                )
              else
                FilledButton.tonalIcon(
                  key: const Key('btn_reembed_siglip'),
                  onPressed: canReembed
                      ? () =>
                            unawaited(viewModel.recomputeEmbeddingsWithSiglip())
                      : null,
                  icon: viewModel.isReembedding
                      ? SizedBox(
                          width: 14,
                          height: 14,
                          child: FpCircularProgress(
                            strokeWidth: 2,
                            color: scheme.onSecondaryContainer,
                          ),
                        )
                      : const Icon(Icons.auto_fix_high_rounded, size: 18),
                  label: Text(
                    viewModel.isReembedding
                        ? l10n.siglipReembeddingProgress(
                            viewModel.reembedDone,
                            viewModel.reembedTotal,
                          )
                        : l10n.actionReembedWorkspace,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
