import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';

import '../state/studio_view_model.dart';
import 'l10n_helpers.dart';
import 'settings_fields.dart';

/// Both entry points edit the same settings. Only unsubmitted text lives here.
class AiEngineControls extends StatefulWidget {
  const AiEngineControls({
    super.key,
    required this.viewModel,
    this.forCurrentPost = false,
  });
  final bool forCurrentPost;
  final StudioViewModel viewModel;

  @override
  State<AiEngineControls> createState() => _AiEngineControlsState();
}

class _AiEngineControlsState extends State<AiEngineControls> {
  bool _cloudInfo = false;

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    final l = context.l10n;
    final preset = _cloudInfo
        ? AiProviderPreset.finePostCloud
        : vm.settings.aiProviderPreset;
    final scheme = context.colorScheme;
    return Column(
      spacing: 12,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final width = constraints.maxWidth;
            final columns = width >= 440 * scale
                ? 4
                : width >= 240 * scale
                ? 2
                : 1;
            return Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (provider, icon, name) in [
                  (AiProviderPreset.local, Icons.computer_outlined, l.aiLocal),
                  (
                    AiProviderPreset.openRouter,
                    Icons.hub_outlined,
                    l.aiOpenRouter,
                  ),
                  (AiProviderPreset.custom, Icons.tune_rounded, l.aiCustom),
                  (
                    AiProviderPreset.finePostCloud,
                    Icons.cloud_outlined,
                    l.aiCloud,
                  ),
                ])
                  SizedBox(
                    width: (width + 6) / columns - 6,
                    child: Semantics(
                      selected: preset == provider,
                      child: OutlinedButton(
                        key: Key('ai_provider_${provider.name}'),
                        clipBehavior: Clip.antiAlias,
                        style: OutlinedButton.styleFrom(
                          backgroundColor: preset == provider
                              ? scheme.primary
                              : scheme.surfaceContainer,
                          foregroundColor: preset == provider
                              ? scheme.onPrimary
                              : scheme.onSurfaceVariant,
                          side: BorderSide(
                            color: preset == provider
                                ? scheme.primary
                                : scheme.outlineVariant,
                          ),
                          padding: const EdgeInsets.symmetric(
                            vertical: 9,
                            horizontal: 4,
                          ),
                          shape: const RoundedRectangleBorder(
                            borderRadius: AppRadii.smBorder,
                          ),
                        ),
                        onPressed: () {
                          setState(
                            () => _cloudInfo =
                                provider == AiProviderPreset.finePostCloud,
                          );
                          if (!_cloudInfo) vm.setAiProviderPreset(provider);
                        },
                        child: Flex(
                          direction: columns == 4
                              ? Axis.vertical
                              : Axis.horizontal,
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          spacing: 5,
                          children: [
                            Icon(icon, size: 19),
                            Text(
                              name,
                              style: context.textTheme.labelMedium?.copyWith(
                                color: preset == provider
                                    ? scheme.onPrimary
                                    : scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        if (preset == AiProviderPreset.finePostCloud)
          FpSurfaceCard(
            tone: FpSurfaceCardTone.wash,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Text(l.aiCloudStage, style: context.textTheme.titleSmall),
                Text(l.aiCloudInfo(l.appName)),
              ],
            ),
          )
        else
          _ProviderFields(
            key: ValueKey(preset),
            vm: vm,
            forCurrentPost: widget.forCurrentPost,
          ),
      ],
    );
  }
}

class _ProviderFields extends StatefulWidget {
  const _ProviderFields({
    super.key,
    required this.vm,
    required this.forCurrentPost,
  });
  final bool forCurrentPost;
  final StudioViewModel vm;

  @override
  State<_ProviderFields> createState() => _ProviderFieldsState();
}

class _ProviderFieldsState extends State<_ProviderFields> {
  final _custom = TextEditingController();
  final _url = TextEditingController();
  final _model = TextEditingController();
  final _vision = TextEditingController();

  @override
  void dispose() {
    _custom.dispose();
    _url.dispose();
    _model.dispose();
    _vision.dispose();
    super.dispose();
  }

  Widget _input(
    String id,
    TextEditingController controller,
    String label,
    String value,
    ValueChanged<String> change,
  ) {
    final editingInvalidUrl = controller == _url && widget.vm.aiUrlInvalid;
    if (!editingInvalidUrl && controller.text != value) {
      controller.value = TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      );
    }
    return TextField(
      key: Key(id),
      controller: controller,
      decoration: InputDecoration(labelText: label, isDense: true),
      onChanged: change,
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.vm;
    final s = vm.settings;
    final l = context.l10n;
    final preset = s.aiProviderPreset;
    final route = vm.activeAiRoute;
    final local = preset == AiProviderPreset.local;
    final router = preset == AiProviderPreset.openRouter;
    final known = {
      for (final m in curatedOpenRouterModels) m.id: m.displayName,
    };
    final secret = SecretKeys.aiApiKeyFor(preset)!;
    final host = aiHostDisplay(route.activeBaseUrl);
    final loopback = isLoopbackAiUrl(route.activeBaseUrl);
    final test = vm.connectionResult(ConnectionServiceKind.ai);
    final busy = vm.isTestingConnection(ConnectionServiceKind.ai);
    final configured =
        !vm.aiUrlInvalid &&
        host.isNotEmpty &&
        (!local || loopback) &&
        (!router || vm.hasSecret(secret));
    final (label, tone) = switch (test?.ok) {
      true => (l.settingsStatusConnected, FpStatusTone.ok),
      false => (l.settingsStatusError, FpStatusTone.error),
      null => (
        configured ? l.settingsStatusConfigured : l.settingsStatusNotConfigured,
        FpStatusTone.neutral,
      ),
    };
    String privacyHint() {
      if (local && !loopback) return l.aiLoopbackRequired;
      if (!route.supportsVision &&
          s.aiHybridEnabled &&
          isCloudBackedLocalModel(s.aiLocalVisionModel)) {
        return l.aiOfflineRequired;
      }
      if (host.isEmpty) return l.aiConfig;
      if (widget.forCurrentPost && vm.orderedPhotosOf(vm.activeGroup).isEmpty) {
        return loopback ? l.aiPrivacyLocal : l.aiPrivacyText(host);
      }
      if (!route.supportsVision &&
          s.aiHybridEnabled &&
          !isLoopbackAiUrl(s.aiBaseUrl)) {
        return l.aiLoopbackRequired;
      }
      if (loopback) return l.aiPrivacyLocal;
      if (route.canUseHybrid) {
        return l.aiPrivacyHybrid(s.aiLocalVisionModel, host);
      }
      return route.supportsVision
          ? l.aiPrivacyExternal(host)
          : l.aiPrivacyText(host);
    }

    void select(String id) {
      if (router) {
        vm.setOpenRouterModel(id);
      } else {
        vm.setAiModel(id);
      }
      _custom.clear();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (local)
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final (name, url) in [
                (l.aiOllama, defaultLocalOllamaBaseUrl),
                (l.aiLlama, defaultLocalLlamaServerBaseUrl),
              ])
                ChoiceChip(
                  clipBehavior: Clip.antiAlias,
                  selected: s.aiBaseUrl == url,
                  onSelected: (_) => vm.applyLocalAiServerPreset(url),
                  label: Text(name),
                ),
            ],
          ),
        if (!router)
          _input(
            local ? 'settings_ai_url' : 'settings_custom_ai_url',
            _url,
            l.settingsAiUrlLabel,
            local ? s.aiBaseUrl : s.customAiBaseUrl,
            local ? vm.setAiBaseUrl : vm.setCustomAiBaseUrl,
          ),
        if (vm.aiUrlInvalid || vm.aiModelInvalid)
          Text(
            vm.aiUrlInvalid ? l.aiUrlRequired : l.aiMetadataInvalid,
            style: context.textTheme.bodySmall?.copyWith(
              color: context.colorScheme.error,
            ),
          ),
        if (router)
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              FpStatusBadge(
                label: l.aiRecommended,
                icon: Icons.star_outline,
                tone: FpStatusTone.ok,
              ),
              FpStatusBadge(
                label: route.supportsVision ? l.aiVision : l.aiTextOnly,
                icon: route.supportsVision
                    ? Icons.image_outlined
                    : Icons.notes_rounded,
              ),
            ],
          ),
        if (local || router) ...[
          settingsDropdown<String>(
            local ? 'settings_ai_model' : 'settings_openrouter_model',
            route.activeModel.isEmpty ? null : route.activeModel,
            {
              for (final id in vm.selectableAiModels)
                id: router
                    ? known[id] ?? id
                    : switch (id) {
                        'gemma4:e4b' => l.settingsAiModelGemma4b,
                        'gemma4:e2b' => l.settingsAiModelGemma2b,
                        'qwen3-vl:4b' => l.settingsAiModelQwen4b,
                        _ => id,
                      },
            },
            select,
            label: local ? l.settingsAiModelLabel : l.aiModel,
          ),
          TextField(
            key: Key(
              local
                  ? 'settings_ai_custom_model'
                  : 'settings_openrouter_custom_model',
            ),
            controller: _custom,
            decoration: InputDecoration(
              isDense: true,
              labelText: router
                  ? l.aiCustomModelId
                  : l.settingsAiCustomModelHint,
              suffixIcon: IconButton(
                tooltip: l.actionSave,
                icon: const Icon(Icons.check_rounded),
                onPressed: () => select(_custom.text),
              ),
            ),
            onSubmitted: select,
          ),
        ] else
          _input(
            'settings_custom_ai_model',
            _model,
            l.aiModel,
            s.customAiModel,
            vm.setCustomAiModel,
          ),
        if (!local &&
            (!router ||
                (knownOpenRouterVision(route.activeModel) == null &&
                    vm.discoveredVision == null)))
          SwitchListTile(
            key: const Key('ai_supports_vision'),
            contentPadding: EdgeInsets.zero,
            title: Text(l.aiSupportsVision),
            value: route.supportsVision,
            onChanged: router
                ? vm.setOpenRouterCustomSupportsVision
                : vm.setCustomAiSupportsVision,
          ),
        if (vm.requiresAiRebinding(secret)) Text(l.aiRebind),
        SecretVaultField(
          key: ValueKey((
            secret,
            normalizeAiOrigin(route.activeBaseUrl),
            vm.aiUrlInvalid,
          )),
          vm: vm,
          id: local
              ? 'secret_ai_api_key'
              : router
              ? 'secret_openrouter_api_key'
              : 'secret_custom_ai_api_key',
          secretKey: secret,
          label: router ? l.aiApiKey : l.settingsAiApiKeyLabel,
        ),
        Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.tonal(
              key: const Key('btn_test_ai'),
              onPressed: busy || vm.aiUrlInvalid ? null : vm.testAiConnection,
              child: Text(
                busy ? l.actionTestingConnection : l.actionTestConnection,
              ),
            ),
            FpStatusBadge(label: label, tone: tone),
          ],
        ),
        if (test != null)
          Semantics(
            liveRegion: true,
            child: Text(
              aiConnectionMessage(l, test),
              style: context.textTheme.bodySmall,
            ),
          ),
        if (!route.supportsVision) ...[
          if (router)
            LayoutBuilder(
              builder: (context, size) {
                final mode = l.aiHybridMode(l.aiOpenRouter);
                return SegmentedButton<bool>(
                  key: const Key('ai_hybrid_mode'),
                  direction:
                      size.maxWidth <
                          MediaQuery.textScalerOf(context).scale(410)
                      ? Axis.vertical
                      : Axis.horizontal,
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: false,
                      label: Text(l.aiRewrite, textAlign: TextAlign.center),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text(mode, textAlign: TextAlign.center),
                    ),
                  ],
                  selected: {s.aiHybridEnabled},
                  onSelectionChanged: (v) => vm.setAiHybridEnabled(v.single),
                );
              },
            )
          else
            SwitchListTile(
              key: const Key('ai_hybrid_switch'),
              contentPadding: EdgeInsets.zero,
              title: Text(l.aiHybrid),
              value: s.aiHybridEnabled,
              onChanged: vm.setAiHybridEnabled,
            ),
          if (s.aiHybridEnabled)
            _input(
              'ai_local_vision_model',
              _vision,
              l.aiLocalVision,
              s.aiLocalVisionModel,
              vm.setAiLocalVisionModel,
            ),
        ],
        if (!vm.aiUrlInvalid)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Icon(
                route.externalImageHost == null
                    ? Icons.shield_outlined
                    : Icons.cloud_upload_outlined,
                size: 17,
                color: context.colorScheme.primary,
              ),
              Expanded(
                child: Text(
                  privacyHint(),
                  style: context.textTheme.bodySmall?.copyWith(
                    color: context.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }
}
