import 'dart:async';

import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../state/studio_view_model.dart';
import '../../update/app_update_controller.dart';
import '../../update/app_update_view.dart';
import '../ai_engine_controls.dart';
import '../l10n_helpers.dart';
import '../settings_fields.dart';
import '../studio/caption_language_pills.dart';
import '../studio/media_tool_controls.dart';

part 'settings_accounts_card.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.viewModel,
    this.appUpdateController,
  });

  final StudioViewModel viewModel;
  final AppUpdateController? appUpdateController;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _controllers = <String, TextEditingController>{};
  // Incomplete Unified Login edits belong to the form, never the workspace.
  final _pendingInstagramIds = <String, String>{};
  final _selectedIds = <PlatformKind, String>{};
  // The legacy channel field moves inside a card on its first keystroke.
  final _primaryChannelField = GlobalKey();

  void _setPendingInstagramId(String id, String? text) {
    setState(() {
      if (text == null) {
        _pendingInstagramIds.remove(id);
      } else {
        _pendingInstagramIds[id] = text;
      }
    });
  }

  void _selectAccount(PlatformAccount account) {
    setState(() => _selectedIds[account.platform] = account.id);
  }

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
        final updates = widget.appUpdateController;
        final appearance = _appearance();
        final ai = _ai();
        final defaults = _defaults();
        final platforms = _platforms();
        final staging = _staging();
        final mediaTools = _mediaTools();
        final video = _videoSettings();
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
                      if (updates != null)
                        AppUpdateSettingsCard(controller: updates),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 16,
                        children: [
                          Expanded(child: stack([appearance, defaults])),
                          Expanded(child: ai),
                        ],
                      ),
                      mediaTools,
                      video,
                      platforms,
                      staging,
                      siglip,
                    ])
                  : stack([
                      if (updates != null)
                        AppUpdateSettingsCard(controller: updates),
                      appearance,
                      ai,
                      defaults,
                      mediaTools,
                      video,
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
      fontWeight: FontWeight.w500,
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
    String? errorText,
    String? entityId,
  }) {
    final controller = _controllers.putIfAbsent(
      entityId == null ? id : '$entityId:$id',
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
      inputFormatters: entityId == null ? null : [_metadataFormatter(context)],
      decoration: InputDecoration(
        labelText: label,
        helperText: hint,
        errorText: errorText,
        errorMaxLines: 3,
        helperStyle: context.textTheme.bodyMedium?.copyWith(
          color: context.colorScheme.onSurface,
        ),
        helperMaxLines: 3,
      ),
      onChanged: (text) {
        try {
          onChanged(text);
        } on FormatException {
          controller.text = value;
          _metadataError(context);
        }
      },
    );
  }

  Widget _secret(String id, String key, String label) => SecretVaultField(
    key: ValueKey(key),
    vm: vm,
    id: id,
    secretKey: key,
    label: label,
  );

  Widget _ai() {
    final l = context.l10n;
    return _card(l.settingsAiTitle, [
      AiEngineControls(viewModel: vm),
      SwitchListTile(
        key: const Key('settings_ai_image_consent'),
        contentPadding: EdgeInsets.zero,
        title: Text(l.aiConsentSwitch),
        subtitle: Text(l.aiConsentHint),
        value: vm.settings.aiCloudImagePrivacyAccepted,
        onChanged: vm.setAiCloudImagePrivacyAccepted,
      ),
      const Divider(),
      Text(l.captionDefaults, style: context.textTheme.titleSmall),
      CaptionLanguageSelector(viewModel: vm, defaults: true),
    ]);
  }

  Widget _videoSettings() {
    final l = context.l10n;
    final config = vm.settings.videoExport;
    final tools = vm.videoToolStatus;
    final encoders =
        tools?.availableHardwareEncoders
            .where((encoder) => encoder != VideoHardwareEncoder.cpu)
            .map((encoder) => encoder.name.toUpperCase())
            .join(' · ') ??
        '';
    String? executable(String text) => text.trim().isEmpty ? null : text;
    return _card(l.videoSettings, [
      _note(l.videoPathNote),
      _input(
        'video_ffmpeg_path',
        l.videoFfmpegPath,
        config.ffmpegPath ?? '',
        (text) => vm.updateVideoExportSettings(
          config.copyWith(ffmpegPath: executable(text)),
        ),
        entityId: 'video',
      ),
      _input(
        'video_ffprobe_path',
        l.videoFfprobePath,
        config.ffprobePath ?? '',
        (text) => vm.updateVideoExportSettings(
          config.copyWith(ffprobePath: executable(text)),
        ),
        entityId: 'video',
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.tonalIcon(
          key: const Key('video_check_tools'),
          onPressed: vm.checkingVideoTools ? null : () => vm.probeVideoTools(),
          icon: const Icon(Icons.fact_check_outlined),
          label: Text(l.videoCheck),
        ),
      ),
      if (vm.checkingVideoTools)
        const FpLinearProgress()
      else if (tools != null)
        Semantics(
          liveRegion: true,
          child: tools.ffmpegAvailable && tools.ffprobeAvailable
              ? Text(
                  l.videoVersions(
                    tools.ffmpegVersion ?? l.statusReady,
                    tools.ffprobeVersion ?? l.statusReady,
                  ),
                )
              : Text(
                  l.videoToolsMissing,
                  style: context.textTheme.bodyMedium?.copyWith(
                    color: context.colorScheme.error,
                  ),
                ),
        ),
      const Divider(),
      SwitchListTile(
        key: const Key('video_default_strip'),
        contentPadding: EdgeInsets.zero,
        title: Text(l.videoSettingsStrip),
        value: config.stripMetadata,
        onChanged: (value) =>
            vm.updateVideoExportSettings(config.copyWith(stripMetadata: value)),
      ),
      SwitchListTile(
        key: const Key('video_settings_transcode'),
        contentPadding: EdgeInsets.zero,
        title: Text(l.videoSettingsAuto),
        value: config.autoTranscodeTelegramOver50Mb,
        onChanged: (value) => vm.updateVideoExportSettings(
          config.copyWith(autoTranscodeTelegramOver50Mb: value),
        ),
      ),
      SwitchListTile(
        key: const Key('video_hardware'),
        contentPadding: EdgeInsets.zero,
        title: Text(l.videoSettingsHardware),
        subtitle: Text(l.videoHardwareWarning),
        value: config.enableHardwareEncoding,
        onChanged: (value) => vm.updateVideoExportSettings(
          config.copyWith(enableHardwareEncoding: value),
        ),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          key: const Key('video_detect_hardware'),
          onPressed: vm.checkingVideoTools
              ? null
              : () => vm.probeVideoTools(probeHardware: true),
          icon: const Icon(Icons.memory),
          label: Text(l.videoDetect),
        ),
      ),
      if (!vm.checkingVideoTools &&
          vm.checkedVideoHardware &&
          tools?.ffmpegAvailable == true)
        Semantics(
          liveRegion: true,
          child: Text(
            encoders.isEmpty ? l.videoNoHardware : l.videoEncoders(encoders),
          ),
        ),
    ], key: const Key('video_settings'));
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

  Widget _mediaTools() {
    final l = context.l10n;
    final heading = context.textTheme.titleSmall;
    return _card(l.mediaToolsTitle, [
      Text(l.watermarkDefault, style: heading),
      WatermarkControls(
        config: vm.settings.defaultWatermark,
        onChanged: vm.setDefaultWatermark,
      ),
      const Divider(),
      Text(l.cullDefaults, style: heading),
      CullingThresholds(viewModel: vm),
    ], key: const Key('settings_media_tools'));
  }

  Widget _staging() {
    final l = context.l10n;
    final s = vm.settings;
    return _card(l.settingsStagingTitle, [
      settingsDropdown<StagingProviderKind>(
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

  Widget _status(
    ConnectionServiceKind service, {
    PlatformAccount? account,
    String? channelId,
  }) {
    final l = context.l10n;
    final s = vm.settings;
    if (service == ConnectionServiceKind.instagram &&
        _pendingInstagramIds.containsKey(
          account?.id ?? StudioViewModel.defaultInstagramAccountId,
        )) {
      return FpStatusBadge(
        label: l.settingsStatusNotConfigured,
        tone: FpStatusTone.warning,
      );
    }
    final result = account == null
        ? vm.connectionResult(service)
        : vm.accountConnectionResult(account.id) ??
              (channelId == null
                  ? null
                  : vm.accountConnectionResult('ch:$channelId'));
    bool saved(String key) => account == null
        ? vm.hasSecret(key)
        : vm.hasAccountSecret(account.platform, account.id, key: key);
    final mode = account?.instagramAuthMode ?? s.instagramAuthMode;
    final configured = switch (service) {
      ConnectionServiceKind.ai =>
        vm.activeAiRoute.activeBaseUrl.trim().isNotEmpty,
      ConnectionServiceKind.telegram => saved(SecretKeys.telegramBotToken),
      ConnectionServiceKind.instagram =>
        saved(SecretKeys.instagramTokenFor(mode)) &&
            (mode == InstagramAuthMode.instagramLogin ||
                StudioViewModel.isInstagramAccountId(
                  account?.externalId ?? s.instagramUserId,
                )),
      ConnectionServiceKind.pinterest =>
        saved(SecretKeys.pinterestAccessToken) ||
            ((account?.appId ?? s.pinterestAppId).isNotEmpty &&
                saved(SecretKeys.pinterestAppSecret)),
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
    Future<ConnectionCheckResult> Function() test, {
    String? target,
    String? buttonId,
    String? label,
  }) {
    final l = context.l10n;
    final busy = target == null
        ? vm.isTestingConnection(service)
        : vm.isTestingAccount(target);
    final result = target == null
        ? vm.connectionResult(service)
        : vm.accountConnectionResult(target);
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
              key: Key(buttonId ?? 'btn_test_${service.name}'),
              onPressed: busy ? null : test,
              child: Text(
                busy
                    ? l.actionTestingConnection
                    : label ?? l.actionTestConnection,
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
