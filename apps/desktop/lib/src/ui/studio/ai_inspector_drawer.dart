import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';

import '../../state/studio_view_model.dart';
import '../ai_engine_controls.dart';
import '../l10n_helpers.dart';
import 'caption_language_pills.dart';
import 'media_tools_drawer.dart';

Future<void> showAiInspectorDrawer(BuildContext context, StudioViewModel vm) =>
    showStudioDrawer(
      context,
      AiInspectorDrawer(viewModel: vm),
      rightPanelWidth: MediaQuery.textScalerOf(
        context,
      ).scale(500).clamp(500, 640),
    );

enum _PrivacyChoice { local, allow }

Future<bool> confirmExternalAiImagePrivacy(
  BuildContext context,
  StudioViewModel vm, {
  PostGroup? group,
}) async {
  final target = group ?? vm.activeGroup;
  if (!vm.groupNeedsExternalImagePrivacyNotice(target)) return true;
  final route = vm.activeAiRoute;
  final host = route.externalImageHost!;
  final preset = vm.settings.aiProviderPreset;
  if (Uri.tryParse(route.activeBaseUrl.trim())?.host.isEmpty ?? true) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.l10n.aiConfig)));
    return false;
  }
  final duration = AppMotion.duration(context, AppMotion.medium);
  final choice = await showDialog<_PrivacyChoice>(
    context: context,
    animationStyle: AnimationStyle(
      duration: duration,
      reverseDuration: duration,
      curve: AppMotion.standard,
    ),
    builder: (context) {
      final l = context.l10n;
      return AlertDialog(
        key: const Key('ai_external_image_privacy'),
        scrollable: true,
        icon: const Icon(Icons.privacy_tip_outlined),
        title: Text(l.aiConsentTitle(host)),
        content: SizedBox(width: 440, child: Text(l.aiConsentBody(host))),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.actionCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, _PrivacyChoice.local),
            child: Text(l.aiSwitchLocal),
          ),
          FilledButton(
            key: const Key('ai_privacy_continue'),
            onPressed: () => Navigator.pop(context, _PrivacyChoice.allow),
            child: Text(l.aiRemember),
          ),
        ],
      );
    },
  );
  if (!context.mounted ||
      choice == null ||
      vm.activeGroup.id != target.id ||
      vm.settings.aiProviderPreset != preset ||
      vm.activeAiRoute.activeBaseUrl != route.activeBaseUrl ||
      vm.activeAiRoute.activeModel != route.activeModel ||
      vm.activeAiRoute.externalImageHost != host) {
    return false;
  }
  if (choice == _PrivacyChoice.local) {
    vm.setAiProviderPreset(AiProviderPreset.local);
    return vm.settings.aiProviderPreset == AiProviderPreset.local;
  }
  vm.setAiCloudImagePrivacyAccepted(true);
  return vm.settings.aiCloudImagePrivacyAccepted;
}

/// Keep shortcuts and every generation target behind the same consent check.
Future<void> runAiAction(
  BuildContext context,
  StudioViewModel vm,
  Future<void> Function() action,
) async {
  if (vm.aiLoading || !vm.hasGroups) return;
  if (await confirmExternalAiImagePrivacy(context, vm) && context.mounted) {
    await action();
  }
}

class AiInspectorDrawer extends StatelessWidget {
  const AiInspectorDrawer({super.key, required this.viewModel});
  final StudioViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final vm = viewModel;
    final l = context.l10n;
    return Material(
      color: context.colorScheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      borderRadius: const BorderRadius.horizontal(
        left: Radius.circular(AppRadii.md),
      ),
      elevation: 5,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 10, 10),
              child: Row(
                spacing: 10,
                children: [
                  Icon(
                    Icons.auto_awesome_outlined,
                    color: context.colorScheme.primary,
                  ),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        l.aiStatusTooltip,
                        style: context.textTheme.titleMedium,
                      ),
                    ),
                  ),
                  IconButton(
                    autofocus: true,
                    tooltip: l.actionClose,
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListenableBuilder(
                listenable: vm,
                builder: (context, _) => SingleChildScrollView(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    spacing: 12,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        l.aiChooseProvider,
                        style: context.textTheme.titleSmall,
                      ),
                      AiEngineControls(viewModel: vm, forCurrentPost: true),
                      const Divider(height: 1),
                      Text(
                        l.captionLanguages,
                        style: context.textTheme.titleSmall,
                      ),
                      CaptionLanguageSelector(viewModel: vm),
                      if (vm.settings.aiProviderPreset !=
                          AiProviderPreset.finePostCloud)
                        _GenerationRoute(vm: vm),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GenerationRoute extends StatelessWidget {
  const _GenerationRoute({required this.vm});
  final StudioViewModel vm;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final route = vm.activeAiRoute;
    final visual = vm.orderedPhotosOf(vm.activeGroup).isNotEmpty;
    final blocked = visual && !route.supportsVision && !route.canUseHybrid;
    final hybrid = visual && route.canUseHybrid;
    final local = isLoopbackAiUrl(route.activeBaseUrl);
    final canEnable = isLoopbackAiUrl(vm.settings.aiBaseUrl);
    final steps = [
      (
        visual ? Icons.photo_library_outlined : Icons.notes,
        visual ? l.aiInputFrames : l.aiInputText,
      ),
      if (hybrid) (Icons.computer_outlined, vm.settings.aiLocalVisionModel),
      (
        local ? Icons.computer_outlined : Icons.cloud_outlined,
        route.activeModel.isEmpty ? l.aiModel : vm.activeAiModelLabel,
      ),
      if (!hybrid) (Icons.edit_note_rounded, l.aiOutput),
    ];
    return FpSurfaceCard(
      padding: const EdgeInsets.all(14),
      tone: FpSurfaceCardTone.wash,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text(l.aiPipeline, style: context.textTheme.titleSmall),
          if (!vm.hasGroups)
            Text(l.aiNewPostHint)
          else if (blocked) ...[
            Text(
              isCloudBackedLocalModel(vm.settings.aiLocalVisionModel) &&
                      vm.settings.aiHybridEnabled
                  ? l.aiOfflineRequired
                  : l.aiVisionRequired,
              style: context.textTheme.bodyMedium?.copyWith(
                color: context.colorScheme.error,
              ),
            ),
            OutlinedButton(
              key: const Key('ai_unblock_vision'),
              onPressed: () {
                if (canEnable) {
                  if (vm.settings.aiLocalVisionModel.isEmpty ||
                      isCloudBackedLocalModel(vm.settings.aiLocalVisionModel)) {
                    vm.setAiLocalVisionModel(defaultLocalVisionModel);
                  }
                  vm.setAiHybridEnabled(true);
                } else {
                  vm.setAiProviderPreset(AiProviderPreset.local);
                }
              },
              child: Text(canEnable ? l.aiEnableHybrid : l.aiSwitchLocal),
            ),
          ] else
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (i, step) in steps.indexed)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      if (i > 0)
                        const Icon(Icons.arrow_forward_rounded, size: 15),
                      Flexible(
                        child: FpStatusBadge(
                          icon: step.$1,
                          label: step.$2,
                          tone: hybrid && vm.aiHybridStep == i && i > 0
                              ? FpStatusTone.ok
                              : FpStatusTone.neutral,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          AiGenerationFeedback(
            viewModel: vm,
            inspector: true,
            hideError: blocked,
          ),
          if (vm.lastHybridSceneBrief case final brief?) ...[
            Text(l.aiSceneBrief, style: context.textTheme.labelLarge),
            SelectableText(brief, style: context.textTheme.bodyMedium),
          ],
          if (!vm.aiLoading)
            FilledButton.icon(
              key: const Key('ai_inspector_generate'),
              onPressed:
                  blocked ||
                      vm.aiUrlInvalid ||
                      vm.aiModelInvalid ||
                      !vm.hasGroups
                  ? null
                  : () => runAiAction(context, vm, vm.generateAiCaptions),
              icon: const Icon(Icons.auto_awesome_rounded),
              label: Text(l.actionGenerateAi),
            ),
        ],
      ),
    );
  }
}

class AiGenerationFeedback extends StatelessWidget {
  const AiGenerationFeedback({
    super.key,
    required this.viewModel,
    this.inspector = false,
    this.hideError = false,
  });
  final StudioViewModel viewModel;
  final bool inspector;
  final bool hideError;

  @override
  Widget build(BuildContext context) {
    final vm = viewModel;
    final l = context.l10n;
    if (vm.aiLoading) {
      return _AiProgressStrip(
        viewModel: vm,
        displayedGroupId: vm.activeGroup.id,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        if (!hideError && vm.aiErrorMessage != null) ...[
          _AiErrorStrip(
            message:
                publishErrorMessage(l, vm.aiErrorMessage) ?? vm.aiErrorMessage!,
            onDismiss: vm.clearAiError,
          ),
          if (!inspector && vm.aiErrorCode == VlmErrorCode.visionNotSupported)
            TextButton(
              onPressed: () => showAiInspectorDrawer(context, vm),
              child: Text(l.aiInspector),
            ),
          if (vm.aiErrorCode == VlmErrorCode.rateLimited ||
              vm.aiErrorCode == VlmErrorCode.insufficientCredits)
            TextButton(
              onPressed: () => vm.setAiProviderPreset(AiProviderPreset.local),
              child: Text(l.aiSwitchLocal),
            ),
        ],
        if (vm.lastAiUsage case final usage?)
          Text(
            aiUsageSummary(l, usage, demo: vm.isDemoAi),
            style: context.textTheme.bodySmall?.copyWith(
              color: context.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

class _AiProgressStrip extends StatelessWidget {
  const _AiProgressStrip({
    required this.viewModel,
    required this.displayedGroupId,
  });

  final StudioViewModel viewModel;
  final String displayedGroupId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final model = viewModel.aiActiveModel;

    final String baseLabel;
    final double? value;
    if (viewModel.aiStage == AiGenerationStage.preparingImages) {
      baseLabel = l10n.aiProgressPreparing(
        viewModel.aiPrepDone,
        viewModel.aiPrepTotal,
      );
      value = viewModel.aiPrepTotal > 0
          ? (viewModel.aiPrepDone / viewModel.aiPrepTotal).clamp(0.0, 1.0)
          : null;
    } else {
      value = null;
      baseLabel = viewModel.aiHybridTotalSteps == 2
          ? viewModel.aiHybridStep == 1
                ? l10n.aiStepLocal(viewModel.settings.aiLocalVisionModel)
                : l10n.aiStepCopy(model)
          : switch (viewModel.aiActiveTarget) {
              VlmGenerationTarget.allPlatforms => l10n.aiProgressGenerating(
                model,
              ),
              VlmGenerationTarget.singlePlatform =>
                l10n.aiProgressRegeneratingPlatform(
                  platformLabel(
                    l10n,
                    viewModel.aiActivePlatform ?? PlatformKind.telegram,
                  ),
                  model,
                ),
              VlmGenerationTarget.hashtagsOnly =>
                l10n.aiProgressRegeneratingHashtags(model),
            };
    }

    final otherGroupTitle =
        viewModel.aiActiveGroupId.isNotEmpty &&
            viewModel.aiActiveGroupId != displayedGroupId &&
            viewModel.aiActiveGroupTitle.isNotEmpty
        ? viewModel.aiActiveGroupTitle
        : null;
    final label = otherGroupTitle == null
        ? baseLabel
        : '$otherGroupTitle · $baseLabel';

    return Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        key: const Key('ai_progress_banner'),
        decoration: BoxDecoration(
          color: scheme.surfaceContainer,
          borderRadius: AppRadii.smBorder,
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  TextButton(
                    key: const Key('btn_cancel_ai'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      minimumSize: const Size(0, 28),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: viewModel.cancelAiGeneration,
                    child: Text(l10n.actionCancel),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: AppRadii.pillBorder,
                child: FpLinearProgress(
                  minHeight: 4,
                  value: value,
                  semanticsLabel: label,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AiErrorStrip extends StatelessWidget {
  const _AiErrorStrip({required this.message, required this.onDismiss});

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;

    return Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        key: const Key('ai_error_banner'),
        decoration: BoxDecoration(
          color: scheme.errorContainer,
          borderRadius: AppRadii.smBorder,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
          child: Row(
            children: <Widget>[
              Icon(
                Icons.error_outline_rounded,
                size: 16,
                color: scheme.onErrorContainer,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onErrorContainer,
                  ),
                ),
              ),
              IconButton(
                key: const Key('btn_dismiss_ai_error'),
                tooltip: l10n.actionDismiss,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                onPressed: onDismiss,
                icon: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: scheme.onErrorContainer,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
