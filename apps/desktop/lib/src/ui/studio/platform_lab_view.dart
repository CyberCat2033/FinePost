import 'dart:async';

import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../state/studio_view_model.dart';
import '../dialogs/retry_dialog.dart';
import '../dialogs/schedule_post_dialog.dart';
import '../l10n_helpers.dart';
import 'caption_language_pills.dart';
import 'curation_ribbon.dart';
import 'media_thumbnail_image.dart';
import 'media_tools_drawer.dart';
import 'platform_preview_stage.dart';
import 'video_card.dart';
import 'video_inspector_drawer.dart';

class PlatformLabView extends StatefulWidget {
  const PlatformLabView({
    super.key,
    required this.viewModel,
    this.editorKey,
    this.onMenuStateChanged,
  });

  final StudioViewModel viewModel;
  final GlobalKey? editorKey;
  final void Function(MenuController controller, bool open)? onMenuStateChanged;

  @override
  State<PlatformLabView> createState() => _PlatformLabViewState();
}

class _PlatformLabViewState extends State<PlatformLabView> {
  final MenuController _mergeMenuController = MenuController();
  final TextEditingController _contextHintController = TextEditingController();
  final TextEditingController _tgCaptionController = TextEditingController();
  final TextEditingController _igCaptionController = TextEditingController();
  final TextEditingController _igTagsController = TextEditingController();
  final TextEditingController _pinTitleController = TextEditingController();
  final TextEditingController _pinDescController = TextEditingController();
  final TextEditingController _pinTagsController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _syncControllers(widget.viewModel.activeGroup);
  }

  @override
  void dispose() {
    widget.onMenuStateChanged?.call(_mergeMenuController, false);
    _contextHintController.dispose();
    _tgCaptionController.dispose();
    _igCaptionController.dispose();
    _igTagsController.dispose();
    _pinTitleController.dispose();
    _pinDescController.dispose();
    _pinTagsController.dispose();
    super.dispose();
  }

  void _syncExact(TextEditingController controller, String target) {
    if (controller.text != target) {
      controller.value = TextEditingValue(
        text: target,
        selection: TextSelection.collapsed(offset: target.length),
      );
    }
  }

  void _syncControllers(PostGroup group) {
    _syncExact(_contextHintController, group.contextHint);
    _syncExact(
      _tgCaptionController,
      group.drafts[PlatformKind.telegram]?.caption ?? '',
    );
    final igDraft = group.drafts[PlatformKind.instagram];
    _syncExact(_igCaptionController, igDraft?.caption ?? '');

    final desiredTags = igDraft?.hashtags ?? const <String>[];
    final currentTags = StudioViewModel.parseHashtags(_igTagsController.text);
    if (!listEquals(currentTags, desiredTags)) {
      _syncExact(_igTagsController, desiredTags.join(' '));
    }

    final pinDraft = group.drafts[PlatformKind.pinterest];
    _syncExact(_pinTitleController, pinDraft?.title ?? '');
    _syncExact(_pinDescController, pinDraft?.caption ?? '');

    final desiredPinTags = pinDraft?.hashtags ?? const <String>[];
    final currentPinTags = StudioViewModel.parseHashtags(
      _pinTagsController.text,
    );
    if (!listEquals(currentPinTags, desiredPinTags)) {
      _syncExact(_pinTagsController, desiredPinTags.join(' '));
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;

    return ListenableBuilder(
      listenable: vm,
      builder: (context, _) {
        final visibleGroups = vm.filteredGroups;
        final activeGroup = vm.activeGroup;
        _syncControllers(activeGroup);

        return LayoutBuilder(
          builder: (context, constraints) {
            final reelWidth = constraints.maxWidth < 900
                ? 84.0
                : (constraints.maxWidth < 1050 ? 88.0 : 96.0);
            final minStage = constraints.maxWidth < 900 ? 250.0 : 280.0;
            final maxEditor = (constraints.maxWidth - reelWidth - minStage)
                .clamp(280.0, 560.0);
            final minEditor = maxEditor < 340.0 ? maxEditor : 340.0;
            final editorWidth = (constraints.maxWidth * 0.42).clamp(
              minEditor,
              maxEditor,
            );

            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // Zone 1: Left Group Reel with drag-target drop support
                SizedBox(
                  width: reelWidth,
                  child: _GroupReel(
                    viewModel: vm,
                    groups: visibleGroups,
                    activeGroupId: activeGroup.id,
                  ),
                ),
                const VerticalDivider(width: 1, thickness: 1),

                // Zone 2: Center Editor Column
                SizedBox(
                  width: editorWidth,
                  child: !vm.hasGroups
                      ? ColoredBox(
                          color: context.colorScheme.surfaceContainerLow,
                          child: FpEmptyState(
                            icon: Icons.photo_library_outlined,
                            title: context.l10n.emptyWorkspaceTitle,
                            subtitle: context.l10n.emptyWorkspaceSubtitle,
                          ),
                        )
                      : visibleGroups.isEmpty
                      ? ColoredBox(
                          color: context.colorScheme.surfaceContainerLow,
                          child: FpEmptyState(
                            icon: Icons.search_off_rounded,
                            title: context.l10n.noMatches,
                            subtitle: context.l10n.noMatchesSubtitle,
                            action: FilledButton.tonal(
                              onPressed: () => vm.setSearchQuery(''),
                              child: Text(context.l10n.actionClearFilter),
                            ),
                          ),
                        )
                      : _CenterEditorColumn(
                          key: widget.editorKey,
                          viewModel: vm,
                          group: activeGroup,
                          mergeMenuController: _mergeMenuController,
                          onMenuStateChanged: widget.onMenuStateChanged,
                          contextHintController: _contextHintController,
                          tgCaptionController: _tgCaptionController,
                          igCaptionController: _igCaptionController,
                          igTagsController: _igTagsController,
                          pinTitleController: _pinTitleController,
                          pinDescController: _pinDescController,
                          pinTagsController: _pinTagsController,
                        ),
                ),
                const VerticalDivider(width: 1, thickness: 1),

                // Zone 3: Right Live Preview Stage
                Expanded(
                  child: PlatformPreviewStage(
                    viewModel: vm,
                    onMenuStateChanged: widget.onMenuStateChanged,
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _GroupReel extends StatelessWidget {
  const _GroupReel({
    required this.viewModel,
    required this.groups,
    required this.activeGroupId,
  });

  final StudioViewModel viewModel;
  final List<PostGroup> groups;
  final String activeGroupId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colorScheme;
    final semantic = context.semanticColors;
    final textTheme = context.textTheme;

    return ColoredBox(
      color: scheme.surfaceContainerLow,
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 16, 6, 10),
            child: Text(
              l10n.groupsLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: groups.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      l10n.noMatches,
                      textAlign: TextAlign.center,
                      style: textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(8, 2, 8, 16),
                    itemCount: groups.length,
                    separatorBuilder: (context, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final group = groups[index];
                      final cover = viewModel.coverPhotoOf(group);
                      final hasDup = viewModel.groupHasDuplicates(group);
                      final isSelected = group.id == activeGroupId;
                      final tooltip = cover?.isVideo == true
                          ? '${group.title} · ${l10n.videoDuration(videoTime(cover?.video?.durationMs ?? 0))}'
                          : group.mediaIds.isEmpty
                          ? l10n.groupTooltipTextOnly(group.title)
                          : l10n.groupTooltip(
                              group.title,
                              viewModel.keptPhotosOf(group).length,
                            );
                      final semanticLabel = hasDup
                          ? '$tooltip · ${l10n.duplicatePhotoTooltip}'
                          : tooltip;

                      return DragTarget<String>(
                        onWillAcceptWithDetails: (details) =>
                            cover?.isVideo != true &&
                            !group.mediaIds.contains(details.data),
                        onAcceptWithDetails: (details) =>
                            viewModel.movePhotoToGroup(details.data, group.id),
                        builder: (context, candidateData, rejectedData) {
                          return Center(
                            child: FpSelectableTile(
                              key: Key('group_tile_${group.id}'),
                              selected: isSelected,
                              isDragTargetActive: candidateData.isNotEmpty,
                              borderRadius: AppRadii.mdBorder,
                              padding: const EdgeInsets.all(5),
                              tooltip: tooltip,
                              semanticLabel: semanticLabel,
                              onTap: () => viewModel.selectGroup(group.id),
                              child: SizedBox(
                                width: 62,
                                height: 62,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: <Widget>[
                                    ClipRRect(
                                      borderRadius: AppRadii.smBorder,
                                      child: cover != null
                                          ? MediaThumbnailImage(
                                              media: cover,
                                              fit: BoxFit.cover,
                                              preferFullRes: false,
                                              cacheWidth: 160,
                                            )
                                          : ColoredBox(
                                              color:
                                                  scheme.surfaceContainerHigh,
                                              child: Center(
                                                child: ExcludeSemantics(
                                                  child: Text(
                                                    '¶',
                                                    style: textTheme.titleMedium
                                                        ?.copyWith(
                                                          color: scheme
                                                              .onSurfaceVariant,
                                                        ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                    ),
                                    Positioned(
                                      right: 3,
                                      bottom: 3,
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          color: scheme.scrim.withValues(
                                            alpha: 0.76,
                                          ),
                                          borderRadius: AppRadii.pillBorder,
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 5,
                                            vertical: 1,
                                          ),
                                          child: Text(
                                            group.mediaIds.isEmpty
                                                ? l10n.groupTextShort
                                                : cover?.isVideo == true
                                                ? videoTime(
                                                    cover?.video?.durationMs ??
                                                        0,
                                                  )
                                                : '${viewModel.keptPhotosOf(group).length}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: textTheme.labelSmall
                                                ?.copyWith(
                                                  color: semantic.photoPaper,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (hasDup)
                                      Positioned(
                                        top: 3,
                                        right: 3,
                                        child: ExcludeSemantics(
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              color: semantic.warning,
                                              borderRadius: AppRadii.pillBorder,
                                            ),
                                            child: ConstrainedBox(
                                              constraints: const BoxConstraints(
                                                minWidth: 16,
                                                minHeight: 16,
                                              ),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 4,
                                                    ),
                                                child: Center(
                                                  child: Text(
                                                    '!',
                                                    style: textTheme.labelSmall
                                                        ?.copyWith(
                                                          color: semantic
                                                              .onWarning,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                        ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _CenterEditorColumn extends StatelessWidget {
  const _CenterEditorColumn({
    super.key,
    required this.viewModel,
    required this.group,
    required this.mergeMenuController,
    this.onMenuStateChanged,
    required this.contextHintController,
    required this.tgCaptionController,
    required this.igCaptionController,
    required this.igTagsController,
    required this.pinTitleController,
    required this.pinDescController,
    required this.pinTagsController,
  });

  final StudioViewModel viewModel;
  final PostGroup group;
  final MenuController mergeMenuController;
  final void Function(MenuController controller, bool open)? onMenuStateChanged;
  final TextEditingController contextHintController;
  final TextEditingController tgCaptionController;
  final TextEditingController igCaptionController;
  final TextEditingController igTagsController;
  final TextEditingController pinTitleController;
  final TextEditingController pinDescController;
  final TextEditingController pinTagsController;

  Widget _routingChip(BuildContext context, PlatformKind platform) {
    final scheme = context.colorScheme;
    final semantic = context.semanticColors;
    final l10n = context.l10n;
    final telegram = platform == PlatformKind.telegram;
    final account = viewModel.resolvedAccountOf(group, platform);
    final configured = viewModel.settings.telegramChannelId.trim();
    final label = telegram
        ? viewModel.resolvedTelegramChannelOf(group)?.displayName ??
              (configured.isEmpty ? l10n.routingNoChannel : configured)
        : account?.routingLabel ?? l10n.routingNoAccount;
    final discussion =
        telegram && viewModel.resolvedTelegramHasDiscussionOf(group);
    final standard =
        account?.standardAccess ?? viewModel.settings.pinterestStandardAccess;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: AppRadii.xsBorder,
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: DestinationSwitcher(
        viewModel: viewModel,
        group: group,
        platform: platform,
        onMenuStateChanged: onMenuStateChanged,
        routeTooltip: l10n.routingTargetTooltip(
          platformLabel(l10n, platform),
          label,
        ),
        child: Row(
          children: [
            Icon(
              platformIcon(platform),
              size: 14,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.labelSmall,
              ),
            ),
            if (discussion)
              Icon(
                Icons.forum_outlined,
                size: 14,
                color: semantic.ok,
                semanticLabel: l10n.routingDiscussionLinked,
              )
            else if (telegram &&
                group.tgAttachOriginals &&
                group.mediaIds.isNotEmpty)
              Icon(
                Icons.warning_amber_rounded,
                size: 14,
                color: semantic.warning,
                semanticLabel: l10n.routingNoDiscussion,
              ),
            if (platform == PlatformKind.pinterest)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: AppRadii.pillBorder,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  child: Text(
                    standard
                        ? l10n.routingStandardBadge
                        : l10n.routingTrialBadge,
                    style: context.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colorScheme;
    final semantic = context.semanticColors;
    final textTheme = context.textTheme;
    final photos = viewModel.orderedPhotosOf(group);
    final activePhoto = viewModel.activePhotoOf(group);
    final hasMedia = photos.isNotEmpty;
    final video = viewModel.videoOf(group);
    final status = viewModel.statusOf(group);
    final (statusText, statusTone) = groupStatusPresentation(l10n, status);
    final channel = viewModel.activePreviewChannel;
    final otherGroups = viewModel.groups
        .where((g) => g.id != group.id && viewModel.videoOf(g) == null)
        .toList();
    final pinDraft = group.drafts[PlatformKind.pinterest];
    final pinAccount = viewModel.resolvedAccountOf(
      group,
      PlatformKind.pinterest,
    );
    final boards = viewModel.boardsForGroup(group);
    final standard =
        pinAccount?.standardAccess ??
        viewModel.settings.pinterestStandardAccess;
    final targets = PublishStateMachine.eligibleTargets(group);
    final activeIndex = activePhoto == null ? -1 : photos.indexOf(activePhoto);
    final exifText = activePhoto == null
        ? ''
        : formatExifSummary(activePhoto.exif);
    final dupMatch = activePhoto == null
        ? null
        : viewModel.duplicateMatchOf(group, activePhoto);
    final otherDestination = dupMatch?.scope == DuplicateScope.otherDestination;
    final duplicateNote = switch (dupMatch?.scope) {
      DuplicateScope.sameDestination =>
        dupMatch!.matchedDestinationLabel != null
            ? l10n.duplicateSameDestinationNote(
                dupMatch.matchedDestinationLabel!,
              )
            : (activePhoto?.duplicateNote ?? dupMatch.matchedLabel),
      DuplicateScope.otherDestination => l10n.duplicateOtherDestinationNote(
        dupMatch!.matchedDestinationLabel ?? dupMatch.matchedLabel,
      ),
      DuplicateScope.workspace =>
        activePhoto?.duplicateNote ?? dupMatch!.matchedLabel,
      null =>
        activePhoto?.isDuplicate == true ? activePhoto?.duplicateNote : null,
    };
    final showExifStrip =
        activePhoto != null &&
        (exifText.isNotEmpty ||
            activePhoto.exif.hasGps ||
            duplicateNote != null);
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final highScale = textScale > 1.3;
    final filmstripHeight = 82.0 + ((textScale - 1.0).clamp(0.0, 1.0) * 18.0);

    final lockedBadge = (group.isManualLocked && hasMedia && video == null)
        ? FpSelectableTile(
            key: const Key('btn_unlock_groups'),
            borderRadius: AppRadii.pillBorder,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            tooltip: l10n.tooltipUnlockGroups,
            semanticLabel: l10n.tooltipUnlockGroups,
            onTap: viewModel.unlockManualGroupsAndRecluster,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  Icons.lock_outline_rounded,
                  size: 13,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    l10n.groupLockedBadge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          )
        : null;

    final statusBadge =
        status == GroupStatusKind.ready &&
            viewModel.hasBlockedVideoTarget(group)
        ? FpStatusBadge(label: l10n.videoReview, tone: FpStatusTone.warning)
        : FpStatusBadge(label: statusText, tone: statusTone);
    final sensitivitySlider = Semantics(
      label: l10n.autoGroupSliderSemantics,
      child: Slider(
        key: const Key('sensitivity_slider'),
        min: 0.50,
        max: 0.95,
        divisions: 45,
        value: viewModel.settings.clusteringSensitivity,
        semanticFormatterCallback: (value) =>
            l10n.autoGroupPercent((value * 100).round()),
        onChanged: viewModel.setSensitivity,
      ),
    );

    return ColoredBox(
      color: scheme.surfaceContainerLow,
      child: Column(
        children: <Widget>[
          // Header: timestamp + group title + locked/status badges
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: highScale
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        formatGroupTime(l10n, group),
                        style: textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Semantics(
                        header: true,
                        child: Text(
                          group.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[?lockedBadge, statusBadge],
                      ),
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              formatGroupTime(l10n, group),
                              style: textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Semantics(
                              header: true,
                              child: Text(
                                group.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onSurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (lockedBadge != null) ...<Widget>[
                        const SizedBox(width: 6),
                        Flexible(flex: 0, child: lockedBadge),
                      ],
                      const SizedBox(width: 8),
                      Flexible(flex: 0, child: statusBadge),
                    ],
                  ),
          ),

          // Scrollable editor body
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  CurationRibbon(
                    viewModel: viewModel,
                    onOpen: (tab) => showMediaTools(context, viewModel, tab),
                  ),
                  const SizedBox(height: 6),
                  if (video != null)
                    UnifiedVideoCard(
                      viewModel: viewModel,
                      media: video,
                      onInspect: () => showVideoInspector(context, viewModel),
                    )
                  else if (highScale)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: <Widget>[
                            Text(
                              l10n.autoGroupLabel,
                              style: textTheme.labelMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            FpStatusBadge(
                              label: l10n.autoGroupPercent(
                                (viewModel.settings.clusteringSensitivity * 100)
                                    .round(),
                              ),
                              showDot: false,
                            ),
                          ],
                        ),
                        sensitivitySlider,
                      ],
                    )
                  else
                    Row(
                      children: <Widget>[
                        Text(
                          l10n.autoGroupLabel,
                          style: textTheme.labelMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 8),
                        FpStatusBadge(
                          label: l10n.autoGroupPercent(
                            (viewModel.settings.clusteringSensitivity * 100)
                                .round(),
                          ),
                          showDot: false,
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: sensitivitySlider),
                      ],
                    ),

                  // Filmstrip + photo tools + IG frame controls (when group has media)
                  if (video == null &&
                      hasMedia &&
                      activePhoto != null) ...<Widget>[
                    const SizedBox(height: 8),
                    if (photos.any((photo) => photo.isCulled))
                      Text(
                        l10n.cullKept(
                          viewModel.keptPhotosOf(group).length,
                          photos.length,
                        ),
                        style: textTheme.labelMedium,
                      ),
                    SizedBox(
                      height: filmstripHeight,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: photos.length,
                        separatorBuilder: (context, _) =>
                            const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          final photo = photos[index];
                          final isSelected = photo.id == activePhoto.id;
                          final isCover =
                              photo.id == viewModel.coverPhotoOf(group)?.id;
                          final thumbLabel = <String>[
                            photo.fileName,
                            if (isCover) l10n.actionCover,
                            if (photo.isDuplicate) l10n.duplicateBadge,
                          ].join(' · ');

                          Widget buildThumb({required bool isFeedback}) {
                            return SizedBox(
                              width: highScale ? 164 : 102,
                              height: filmstripHeight - 8,
                              child: ClipRRect(
                                borderRadius: AppRadii.smBorder,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: <Widget>[
                                    Opacity(
                                      opacity: photo.isCulled ? 0.32 : 1,
                                      child: MediaThumbnailImage(
                                        media: photo,
                                        fit: BoxFit.cover,
                                        cacheWidth: 240,
                                      ),
                                    ),
                                    if (photo.sharpnessScore case final score?)
                                      Positioned(
                                        top: 4,
                                        right: 4,
                                        child: Tooltip(
                                          message: l10n.sharpnessLabel,
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              color:
                                                  scheme.surfaceContainerHigh,
                                              borderRadius: AppRadii.pillBorder,
                                            ),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                  ),
                                              child: Text(
                                                '${score.round()}',
                                                style: textTheme.labelSmall,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    if (photo.isCulled && !isFeedback)
                                      Positioned(
                                        left: 2,
                                        right: 2,
                                        bottom: 2,
                                        child: Tooltip(
                                          message: l10n.keepAction,
                                          child: FilledButton.tonal(
                                            key: Key('keep_${photo.id}'),
                                            style: FilledButton.styleFrom(
                                              tapTargetSize:
                                                  MaterialTapTargetSize
                                                      .shrinkWrap,
                                              minimumSize: const Size(0, 30),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 4,
                                                  ),
                                            ),
                                            onPressed: () => viewModel
                                                .toggleMediaCulled(photo.id),
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                const Icon(
                                                  Icons.restore,
                                                  size: 15,
                                                ),
                                                Flexible(
                                                  child: Text(
                                                    l10n.culledBadge,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: textTheme.labelSmall,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    if (isCover)
                                      Positioned(
                                        top: 4,
                                        left: 4,
                                        child: ExcludeSemantics(
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              color: scheme.scrim.withValues(
                                                alpha: 0.76,
                                              ),
                                              borderRadius: AppRadii.pillBorder,
                                            ),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 5,
                                                    vertical: 1,
                                                  ),
                                              child: Text(
                                                '★',
                                                style: textTheme.labelSmall
                                                    ?.copyWith(
                                                      color:
                                                          semantic.photoPaper,
                                                    ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    if (photo.isDuplicate &&
                                        !isFeedback &&
                                        !photo.isCulled)
                                      Positioned(
                                        left: 4,
                                        bottom: 4,
                                        child: ExcludeSemantics(
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              color: semantic.warning,
                                              borderRadius: AppRadii.xsBorder,
                                            ),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 5,
                                                    vertical: 1,
                                                  ),
                                              child: Text(
                                                l10n.duplicateBadgeShort,
                                                style: textTheme.labelSmall
                                                    ?.copyWith(
                                                      color: semantic.onWarning,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          }

                          return DragTarget<String>(
                            onWillAcceptWithDetails: (details) =>
                                details.data != photo.id &&
                                group.mediaIds.contains(details.data),
                            onAcceptWithDetails: (details) => viewModel
                                .reorderPhoto(group.id, details.data, index),
                            builder: (context, candidateData, rejectedData) {
                              final tile = FpSelectableTile(
                                key: Key('filmstrip_photo_${photo.id}'),
                                selected: isSelected,
                                isDragTargetActive: candidateData.isNotEmpty,
                                borderRadius: AppRadii.smBorder,
                                padding: const EdgeInsets.all(2),
                                tooltip: l10n.photoDragTooltip(photo.fileName),
                                semanticLabel: thumbLabel,
                                onTap: () =>
                                    viewModel.selectPhoto(group.id, photo.id),
                                child: buildThumb(isFeedback: false),
                              );

                              return Draggable<String>(
                                data: photo.id,
                                feedback: Material(
                                  elevation: 6,
                                  color: Colors.transparent,
                                  borderRadius: AppRadii.smBorder,
                                  clipBehavior: Clip.antiAlias,
                                  child: buildThumb(isFeedback: true),
                                ),
                                childWhenDragging: Opacity(
                                  opacity: 0.35,
                                  child: tile,
                                ),
                                child: tile,
                              );
                            },
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Photo tools row: filename, Duplicate badge, Reorder, Set Cover, Split/Merge, Move to...
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Text(
                          activePhoto.fileName,
                          style: textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface,
                          ),
                        ),
                        if (activePhoto.isDuplicate)
                          Tooltip(
                            message:
                                activePhoto.duplicateNote ??
                                l10n.duplicatePhotoTooltip,
                            child: FpStatusBadge(
                              label: l10n.duplicateBadge,
                              tone: FpStatusTone.warning,
                              showDot: false,
                            ),
                          ),
                        TextButton.icon(
                          key: const Key('btn_set_cover'),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            minimumSize: const Size(0, 30),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          onPressed:
                              activePhoto.isCulled ||
                                  activePhoto.id ==
                                      viewModel.coverPhotoOf(group)?.id
                              ? null
                              : viewModel.setActivePhotoAsCover,
                          icon: const Icon(Icons.star_rounded, size: 15),
                          label: Text(
                            activePhoto.id == viewModel.coverPhotoOf(group)?.id
                                ? l10n.actionCover
                                : l10n.actionSetCover,
                          ),
                        ),
                        if (photos.length > 1) ...<Widget>[
                          IconButton(
                            key: const Key('btn_reorder_left'),
                            tooltip: l10n.actionReorderLeft,
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 28,
                              minHeight: 28,
                            ),
                            onPressed: activeIndex > 0
                                ? () => viewModel.nudgeActivePhoto(-1)
                                : null,
                            icon: const Icon(
                              Icons.chevron_left_rounded,
                              size: 18,
                            ),
                          ),
                          IconButton(
                            key: const Key('btn_reorder_right'),
                            tooltip: l10n.actionReorderRight,
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 28,
                              minHeight: 28,
                            ),
                            onPressed:
                                activeIndex >= 0 &&
                                    activeIndex < photos.length - 1
                                ? () => viewModel.nudgeActivePhoto(1)
                                : null,
                            icon: const Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                            ),
                          ),
                        ],
                        if (photos.length >= 2)
                          Tooltip(
                            message: l10n.tooltipSplitGroup,
                            child: TextButton.icon(
                              key: const Key('btn_split_group'),
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                minimumSize: const Size(0, 30),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                              ),
                              onPressed: viewModel.splitGroupAtActivePhoto,
                              icon: const Icon(
                                Icons.call_split_rounded,
                                size: 15,
                              ),
                              label: Text(l10n.actionSplitGroup),
                            ),
                          ),
                        if (otherGroups.isNotEmpty)
                          Tooltip(
                            message: l10n.tooltipMergeGroup,
                            child: MenuAnchor(
                              controller: mergeMenuController,
                              onOpen: () => onMenuStateChanged?.call(
                                mergeMenuController,
                                true,
                              ),
                              onClose: () => onMenuStateChanged?.call(
                                mergeMenuController,
                                false,
                              ),
                              menuChildren: <Widget>[
                                for (final target in otherGroups)
                                  MenuItemButton(
                                    key: Key('merge_target_${target.id}'),
                                    onPressed: () => viewModel
                                        .mergeActiveGroupWith(target.id),
                                    child: Text(
                                      target.title,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              builder: (context, controller, child) {
                                return TextButton.icon(
                                  key: const Key('btn_merge_group'),
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    minimumSize: const Size(0, 30),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                  ),
                                  onPressed: () {
                                    if (controller.isOpen) {
                                      controller.close();
                                    } else {
                                      controller.open();
                                    }
                                  },
                                  icon: const Icon(
                                    Icons.call_merge_rounded,
                                    size: 15,
                                  ),
                                  label: Text(l10n.actionMergeGroup),
                                );
                              },
                            ),
                          ),
                        if (!group.isManualLocked &&
                            viewModel.hasManualLockedPhotoGroups)
                          Tooltip(
                            message: l10n.tooltipUnlockGroups,
                            child: TextButton.icon(
                              key: const Key('btn_unlock_groups'),
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                minimumSize: const Size(0, 30),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                              ),
                              onPressed:
                                  viewModel.unlockManualGroupsAndRecluster,
                              icon: const Icon(
                                Icons.lock_open_rounded,
                                size: 15,
                              ),
                              label: Text(l10n.actionUnlockGroups),
                            ),
                          ),
                        if (otherGroups.isNotEmpty)
                          Semantics(
                            label: l10n.moveToSemantics,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 170),
                              child: InputDecorator(
                                decoration: const InputDecoration(
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    key: const Key('dropdown_move_photo'),
                                    value: null,
                                    isDense: true,
                                    isExpanded: true,
                                    hint: Text(
                                      l10n.moveToPlaceholder,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.labelMedium?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                    onChanged: (targetId) {
                                      if (targetId != null) {
                                        viewModel.movePhotoToGroup(
                                          activePhoto.id,
                                          targetId,
                                        );
                                      }
                                    },
                                    items: <DropdownMenuItem<String>>[
                                      for (final target in otherGroups)
                                        DropdownMenuItem<String>(
                                          value: target.id,
                                          child: Text(
                                            target.title,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (showExifStrip) ...<Widget>[
                      const SizedBox(height: 6),
                      Wrap(
                        key: const Key('active_photo_exif_strip'),
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          if (exifText.isNotEmpty)
                            Text(
                              exifText,
                              style: textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          if (activePhoto.exif.hasGps)
                            FpStatusBadge(
                              label: group.stripGps
                                  ? l10n.exifGpsStripped
                                  : l10n.exifGpsKept,
                              tone: group.stripGps
                                  ? FpStatusTone.ok
                                  : FpStatusTone.warning,
                              showDot: false,
                              icon: Icons.location_off_outlined,
                            ),
                          if (duplicateNote != null)
                            Text(
                              duplicateNote,
                              key: otherDestination
                                  ? const Key(
                                      'duplicate_other_destination_note',
                                    )
                                  : null,
                              style: textTheme.labelSmall?.copyWith(
                                color: otherDestination
                                    ? scheme.onSurfaceVariant
                                    : semantic.warning,
                              ),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 10),
                    // Instagram frame crop chips + rule-of-thirds grid toggle
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Text(
                          l10n.igFrameShort,
                          style: textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        for (final mode in InstagramCropMode.values)
                          FpFilterChip(
                            key: Key('crop_chip_${mode.name}'),
                            label: cropModeLabel(l10n, mode),
                            selected: group.igCropMode == mode,
                            onSelected: (_) => viewModel.setCropMode(mode),
                          ),
                        FpSelectableTile(
                          key: const Key('crop_grid_toggle'),
                          selected: viewModel.showCropGrid,
                          borderRadius: AppRadii.pillBorder,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          tooltip: l10n.cropGridTooltip,
                          semanticLabel: l10n.cropGridTooltip,
                          onTap: viewModel.toggleCropGrid,
                          child: Icon(
                            Icons.grid_on_rounded,
                            size: 16,
                            color: viewModel.showCropGrid
                                ? scheme.onPrimaryContainer
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Divider(height: 1),
                  ],

                  // Publish to section
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Text(
                        l10n.publishToLabel,
                        style: textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurface,
                        ),
                      ),
                      if (!viewModel.isLivePublishEnabled)
                        _InlineCheckbox(
                          key: const Key('checkbox_demo_ig_error'),
                          label: l10n.demoIgError,
                          value: viewModel.simulateIgError,
                          onChanged: viewModel.setSimulateIgError,
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final platform in PlatformKind.values)
                        Builder(
                          builder: (context) {
                            final eligible = PlatformRules.isPlatformEligible(
                              platform,
                              hasMedia: hasMedia,
                            );
                            final selected =
                                eligible &&
                                group.drafts[platform]?.enabled == true;
                            return FpFilterChip(
                              key: Key('platform_chip_${platform.name}'),
                              label: platformLabel(l10n, platform),
                              icon: selected
                                  ? Icons.check_rounded
                                  : Icons.add_rounded,
                              selected: selected,
                              enabled: eligible,
                              tooltip: eligible
                                  ? null
                                  : l10n.platformDisabledNoPhoto,
                              onSelected: eligible
                                  ? (_) => viewModel.togglePlatform(platform)
                                  : null,
                            );
                          },
                        ),
                    ],
                  ),
                  if (targets.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.maxWidth;
                        final tierWidth =
                            targets.contains(PlatformKind.pinterest)
                            ? 64.0 * textScale
                            : 0.0;
                        final columns =
                            width >= (3 * 140 * textScale + tierWidth + 12) &&
                                targets.length == 3
                            ? 3
                            : width >= 280 * textScale + 6 &&
                                  targets.length >= 2
                            ? 2
                            : 1;
                        final fullPin = columns == 2 && targets.length == 3;
                        final reserve = columns > 1 && !fullPin
                            ? tierWidth
                            : 0.0;
                        final chipWidth =
                            (width - 6 * (columns - 1) - reserve) / columns;
                        return Wrap(
                          key: const Key('studio_routing_strip'),
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final platform in targets)
                              SizedBox(
                                width: platform == PlatformKind.pinterest
                                    ? (fullPin ? width : chipWidth + reserve)
                                    : chipWidth,
                                child: _routingChip(context, platform),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                  if (hasMedia && video == null) ...<Widget>[
                    const SizedBox(height: 8),
                    _InlineCheckbox(
                      key: const Key('checkbox_tg_originals'),
                      label: l10n.optionTgOriginals,
                      value: group.tgAttachOriginals,
                      onChanged: viewModel.setTgOriginals,
                    ),
                    if (group.tgAttachOriginals &&
                        targets.contains(PlatformKind.telegram) &&
                        !viewModel.resolvedTelegramHasDiscussionOf(group) &&
                        (viewModel.telegramChannels.isNotEmpty ||
                            viewModel.settings.telegramChannelId
                                .trim()
                                .isNotEmpty))
                      Semantics(
                        liveRegion: true,
                        child: Row(
                          key: const Key('tg_no_discussion_warning'),
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 16,
                              color: semantic.warning,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                l10n.routingNoDiscussionOriginalsWarning,
                                style: textTheme.bodySmall?.copyWith(
                                  color: semantic.warning,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (group.tgAttachOriginals &&
                        viewModel
                            .oversizedTelegramOriginalsOf(group)
                            .isNotEmpty) ...<Widget>[
                      const SizedBox(height: 6),
                      _TelegramOversizedBanner(
                        viewModel: viewModel,
                        oversized: viewModel.oversizedTelegramOriginalsOf(
                          group,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 14,
                      runSpacing: 4,
                      children: <Widget>[
                        _InlineCheckbox(
                          key: const Key('checkbox_strip_gps'),
                          label: l10n.optionStripGps,
                          value: group.stripGps,
                          onChanged: viewModel.setStripGps,
                        ),
                        _InlineCheckbox(
                          key: const Key('checkbox_exif_to_ai'),
                          label: l10n.optionExifToAi,
                          value: group.includeExifInAi,
                          onChanged: viewModel.setIncludeExifInAi,
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),
                  const Divider(height: 1),

                  // Local AI Card
                  const SizedBox(height: 14),
                  FpSurfaceCard(
                    tone: FpSurfaceCardTone.wash,
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Builder(
                          builder: (context) {
                            final styleDropdown = Semantics(
                              label: l10n.aiStyleSemantics,
                              child: InputDecorator(
                                decoration: const InputDecoration(
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<CaptionStylePreset>(
                                    key: const Key('dropdown_ai_style'),
                                    value: group.stylePreset,
                                    isDense: true,
                                    isExpanded: true,
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: scheme.onSurface,
                                    ),
                                    onChanged: (preset) {
                                      if (preset != null) {
                                        viewModel.setStylePreset(preset);
                                      }
                                    },
                                    items:
                                        <DropdownMenuItem<CaptionStylePreset>>[
                                          for (final preset
                                              in CaptionStylePreset.values)
                                            DropdownMenuItem<
                                              CaptionStylePreset
                                            >(
                                              value: preset,
                                              child: Text(
                                                stylePresetLabel(l10n, preset),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                        ],
                                  ),
                                ),
                              ),
                            );

                            final generateBtn = FilledButton.tonalIcon(
                              key: const Key('btn_generate_ai'),
                              onPressed: viewModel.aiLoading
                                  ? null
                                  : () => unawaited(
                                      viewModel.generateAiCaptions(),
                                    ),
                              icon: viewModel.aiLoading
                                  ? SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: FpCircularProgress(
                                        strokeWidth: 2,
                                        color: scheme.onSecondaryContainer,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.auto_awesome_rounded,
                                      size: 16,
                                    ),
                              label: Text(
                                viewModel.aiLoading
                                    ? l10n.actionGeneratingAi
                                    : l10n.actionGenerateAi,
                              ),
                            );

                            if (highScale) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  styleDropdown,
                                  const SizedBox(height: 8),
                                  generateBtn,
                                ],
                              );
                            }

                            return Row(
                              children: <Widget>[
                                Expanded(child: styleDropdown),
                                const SizedBox(width: 8),
                                generateBtn,
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          key: const Key('input_ai_context'),
                          controller: contextHintController,
                          style: textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurface,
                          ),
                          onChanged: viewModel.setContextHint,
                          decoration: InputDecoration(
                            hintText: l10n.aiContextHintPlaceholder,
                          ),
                        ),
                        if (viewModel.aiLoading) ...<Widget>[
                          const SizedBox(height: 10),
                          _AiProgressStrip(
                            viewModel: viewModel,
                            displayedGroupId: group.id,
                          ),
                        ] else if (viewModel.aiErrorMessage !=
                            null) ...<Widget>[
                          const SizedBox(height: 10),
                          _AiErrorStrip(
                            message:
                                publishErrorMessage(
                                  l10n,
                                  viewModel.aiErrorMessage,
                                ) ??
                                viewModel.aiErrorMessage!,
                            onDismiss: viewModel.clearAiError,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Divider(height: 1),

                  // Channel Editor Section
                  const SizedBox(height: 14),
                  FpSegmentedPill<PlatformKind>(
                    key: const Key('channel_switcher_editor'),
                    semanticLabel: l10n.previewChannelSwitcherSemantics,
                    expand: true,
                    compact: true,
                    selected: channel,
                    onSelected: viewModel.setPreviewChannel,
                    items: <FpSegmentItem<PlatformKind>>[
                      for (final platform in PlatformKind.values)
                        FpSegmentItem<PlatformKind>(
                          value: platform,
                          label: platformLabel(l10n, platform),
                          enabled: PlatformRules.isPlatformEligible(
                            platform,
                            hasMedia: hasMedia,
                          ),
                          tooltip:
                              PlatformRules.isPlatformEligible(
                                platform,
                                hasMedia: hasMedia,
                              )
                              ? null
                              : l10n.platformDisabledNoPhoto,
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  CaptionLanguagePills(viewModel: viewModel),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      TextButton.icon(
                        key: const Key('btn_regen_platform'),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          minimumSize: const Size(0, 30),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: viewModel.aiLoading
                            ? null
                            : () => unawaited(
                                viewModel.regeneratePlatformDraft(channel),
                              ),
                        icon: const Icon(Icons.auto_awesome_outlined, size: 15),
                        label: Text(
                          l10n.actionRegeneratePlatform(
                            platformLabel(l10n, channel),
                          ),
                        ),
                      ),
                      if (hasMedia &&
                          (channel == PlatformKind.instagram ||
                              channel == PlatformKind.pinterest))
                        TextButton.icon(
                          key: const Key('btn_regen_hashtags'),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            minimumSize: const Size(0, 30),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          onPressed: viewModel.aiLoading
                              ? null
                              : () => unawaited(
                                  viewModel.regenerateHashtags(channel),
                                ),
                          icon: const Icon(Icons.tag_rounded, size: 15),
                          label: Text(l10n.actionRegenerateHashtags),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (channel == PlatformKind.telegram)
                    TextField(
                      key: const Key('input_telegram_caption'),
                      controller: tgCaptionController,
                      style: textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurface,
                      ),
                      minLines: 3,
                      maxLines: 5,
                      onChanged: (value) => viewModel.updateDraftCaption(
                        PlatformKind.telegram,
                        value,
                      ),
                      decoration: InputDecoration(
                        labelText: l10n.telegramCaptionLabel,
                        alignLabelWithHint: true,
                      ),
                    )
                  else if (channel == PlatformKind.instagram)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        TextField(
                          key: const Key('input_instagram_caption'),
                          controller: igCaptionController,
                          style: textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurface,
                          ),
                          minLines: 2,
                          maxLines: 4,
                          onChanged: (value) => viewModel.updateDraftCaption(
                            PlatformKind.instagram,
                            value,
                          ),
                          decoration: InputDecoration(
                            labelText: l10n.instagramCaptionLabel,
                            alignLabelWithHint: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          key: const Key('input_instagram_hashtags'),
                          controller: igTagsController,
                          style: textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurface,
                          ),
                          onChanged: (value) => viewModel.updateDraftHashtags(
                            PlatformKind.instagram,
                            value,
                          ),
                          decoration: InputDecoration(
                            labelText: l10n.hashtagsLabel,
                          ),
                        ),
                      ],
                    )
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        TextField(
                          key: const Key('input_pin_title'),
                          controller: pinTitleController,
                          style: textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurface,
                          ),
                          onChanged: (value) => viewModel.updateDraftTitle(
                            PlatformKind.pinterest,
                            value,
                          ),
                          decoration: InputDecoration(
                            labelText: l10n.pinTitleLabel,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          key: const Key('input_pin_description'),
                          controller: pinDescController,
                          style: textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurface,
                          ),
                          minLines: 2,
                          maxLines: 4,
                          onChanged: (value) => viewModel.updateDraftCaption(
                            PlatformKind.pinterest,
                            value,
                          ),
                          decoration: InputDecoration(
                            labelText: l10n.pinDescriptionLabel,
                            alignLabelWithHint: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          key: const Key('input_pin_hashtags'),
                          controller: pinTagsController,
                          style: textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurface,
                          ),
                          onChanged: (value) => viewModel.updateDraftHashtags(
                            PlatformKind.pinterest,
                            value,
                          ),
                          decoration: InputDecoration(
                            labelText: l10n.hashtagsLabel,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: <Widget>[
                            Expanded(
                              child: InputDecorator(
                                decoration: InputDecoration(
                                  labelText: l10n.pinBoardSemantics,
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    key: const Key('dropdown_pin_board'),
                                    value:
                                        boards.any(
                                          (board) =>
                                              board.id == pinDraft?.boardId,
                                        )
                                        ? pinDraft!.boardId
                                        : null,
                                    hint: Text(
                                      l10n.pinBoardSemantics,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    isDense: true,
                                    isExpanded: true,
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: scheme.onSurface,
                                    ),
                                    onChanged: (boardId) {
                                      if (boardId != null) {
                                        viewModel.updateDraftBoard(boardId);
                                      }
                                    },
                                    items: <DropdownMenuItem<String>>[
                                      for (final board in boards)
                                        DropdownMenuItem<String>(
                                          value: board.id,
                                          child: Text(
                                            board.name,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            if (viewModel.isLivePublishEnabled) ...<Widget>[
                              const SizedBox(width: 6),
                              IconButton(
                                key: const Key('btn_sync_boards'),
                                tooltip: viewModel.isSyncingBoards
                                    ? l10n.actionSyncingBoards
                                    : l10n.actionSyncBoards,
                                onPressed: viewModel.isSyncingBoards
                                    ? null
                                    : () => unawaited(
                                        viewModel.syncPinterestBoards(),
                                      ),
                                icon: viewModel.isSyncingBoards
                                    ? SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: FpCircularProgress(
                                          strokeWidth: 2,
                                          color: scheme.primary,
                                        ),
                                      )
                                    : const Icon(Icons.sync_rounded, size: 18),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: <Widget>[
                            if (video == null)
                              _InlineCheckbox(
                                key: const Key('checkbox_pinterest_all'),
                                label: l10n.optionPinterestAll,
                                value: pinDraft?.pinterestAllPhotos == true,
                                onChanged: viewModel.setPinterestAllPhotos,
                              ),
                            FpStatusBadge(
                              key: const Key('badge_editor_pin_tier'),
                              label: standard
                                  ? l10n.settingsStatusStandard
                                  : l10n.settingsStatusTrial,
                              tone: standard
                                  ? FpStatusTone.neutral
                                  : FpStatusTone.warning,
                              showDot: false,
                            ),
                          ],
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),

          // Pinned bottom lab-send bar
          _PublishSendBar(viewModel: viewModel, group: group, status: status),
        ],
      ),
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
      baseLabel = switch (viewModel.aiActiveTarget) {
        VlmGenerationTarget.allPlatforms => l10n.aiProgressGenerating(model),
        VlmGenerationTarget.singlePlatform =>
          l10n.aiProgressRegeneratingPlatform(
            platformLabel(
              l10n,
              viewModel.aiActivePlatform ?? PlatformKind.telegram,
            ),
            model,
          ),
        VlmGenerationTarget.hashtagsOnly => l10n.aiProgressRegeneratingHashtags(
          model,
        ),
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

class _PublishSendBar extends StatelessWidget {
  const _PublishSendBar({
    required this.viewModel,
    required this.group,
    required this.status,
  });

  final StudioViewModel viewModel;
  final PostGroup group;
  final GroupStatusKind status;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colorScheme;
    final semantic = context.semanticColors;
    final eligible = PublishStateMachine.eligibleTargets(group);
    final run = viewModel.retryRunFor(group);

    final isRetry = status == GroupStatusKind.failed;
    final blocked = viewModel.hasBlockedVideoTarget(group);
    final isDisabled =
        blocked ||
        status == GroupStatusKind.published ||
        status == GroupStatusKind.sending ||
        status == GroupStatusKind.noTargets;
    final (statusLabel, _) = groupStatusPresentation(l10n, status);

    Widget actionButton;
    if (isRetry) {
      actionButton = FilledButton.tonalIcon(
        key: const Key('btn_publish'),
        style: FilledButton.styleFrom(
          backgroundColor: scheme.errorContainer,
          foregroundColor: scheme.onErrorContainer,
          minimumSize: const Size(144, 40),
        ),
        onPressed: () => unawaited(retryFailed(context, viewModel)),
        icon: const Icon(Icons.refresh_rounded, size: 18),
        label: Text(l10n.actionRetryFailedOnly),
      );
    } else if (isDisabled) {
      actionButton = FilledButton(
        key: const Key('btn_publish'),
        style: FilledButton.styleFrom(minimumSize: const Size(136, 40)),
        onPressed: null,
        child: Text(blocked ? l10n.actionPublish : statusLabel),
      );
    } else {
      actionButton = FilledButton.icon(
        key: const Key('btn_publish'),
        style: FilledButton.styleFrom(minimumSize: const Size(136, 40)),
        onPressed: () => unawaited(viewModel.publishActiveGroup()),
        icon: const Icon(Icons.send_rounded, size: 17),
        label: Text(l10n.actionPublish),
      );
    }

    String retryRoute(PublishTargetState target) {
      final frozen = viewModel.historyController
          .snapshotFor(run!.id)
          ?.targets[target.platform];
      final route =
          historyDestination(l10n, target, frozen) ??
          l10n.historyTargetWithDestination(
            platformLabel(l10n, target.platform),
            target.accountId ?? frozen?.accountId ?? l10n.unknownDestination,
          );
      final board =
          frozen?.boardName ??
          target.boardId ??
          frozen?.boardId ??
          (target.accountId == null ? target.destinationId : null);
      return target.platform == PlatformKind.pinterest && board != null
          ? '$route · $board'
          : route;
    }

    final failedRoutes = [
      if (run != null)
        for (final platform in eligible)
          if (run.targets[platform] case final target?
              when target.status.canRetry)
            retryRoute(target),
    ];
    final failedDetails = <String>[
      if (run != null)
        for (final platform in eligible)
          if (run.targets[platform] case final target?
              when target.status.canRetry)
            '${platformLabel(l10n, platform)}: ${deliveryDetailText(l10n, viewModel, group, platform, target)}',
    ];

    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final deliveryPills = Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        for (final platform in eligible)
          Builder(
            builder: (context) {
              final targetState = viewModel
                  .targetRunFor(group.id, platform)
                  ?.targets[platform];
              final targetStatus = targetState?.status;
              final detail = deliveryDetailText(
                l10n,
                viewModel,
                group,
                platform,
                targetState,
              );
              final Color iconColor;
              Widget? trailing;
              if (targetStatus == PublishTargetStatus.published) {
                iconColor = semantic.ok;
                trailing = Icon(
                  Icons.check_rounded,
                  size: 13,
                  color: semantic.ok,
                );
              } else if (targetStatus == PublishTargetStatus.partialFailed) {
                iconColor = semantic.warning;
                trailing = Icon(
                  Icons.warning_amber_rounded,
                  size: 13,
                  color: semantic.warning,
                );
              } else if (targetStatus != null && targetStatus.canRetry) {
                iconColor = scheme.error;
                trailing = Icon(
                  Icons.error_outline_rounded,
                  size: 13,
                  color: scheme.error,
                );
              } else if (targetStatus != null && targetStatus.isInFlight) {
                iconColor = scheme.primary;
                trailing = SizedBox(
                  width: 11,
                  height: 11,
                  child: FpCircularProgress(
                    strokeWidth: 1.8,
                    color: scheme.primary,
                  ),
                );
              } else {
                iconColor = scheme.onSurfaceVariant;
              }

              return Semantics(
                label: detail,
                excludeSemantics: true,
                child: Tooltip(
                  message: detail,
                  excludeFromSemantics: true,
                  child: DecoratedBox(
                    key: Key('delivery_status_${platform.name}'),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainer,
                      borderRadius: AppRadii.pillBorder,
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            platformIcon(platform),
                            size: 15,
                            color: iconColor,
                          ),
                          if (trailing != null) ...<Widget>[
                            const SizedBox(width: 4),
                            trailing,
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );

    final scheduleButton = OutlinedButton(
      key: const Key('btn_schedule'),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12),
      ),
      onPressed:
          eligible.isEmpty || blocked || viewModel.isPublishingGroup(group.id)
          ? null
          : () => showSchedulePostDialog(
              context,
              viewModel.scheduleController,
              group: group,
            ),
      child: Text(l10n.navSchedule),
    );
    final cancelPublishBtn =
        (status == GroupStatusKind.sending && viewModel.isPublishingActiveGroup)
        ? TextButton(
            key: const Key('btn_cancel_publish'),
            onPressed: viewModel.cancelActivePublish,
            child: Text(l10n.actionCancel),
          )
        : null;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (failedDetails.isNotEmpty) ...<Widget>[
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Semantics(
                  container: true,
                  liveRegion: true,
                  child: Tooltip(
                    message: [...failedRoutes, ...failedDetails].join('\n'),
                    child: DecoratedBox(
                      key: const Key('publish_error_strip'),
                      decoration: BoxDecoration(
                        color: scheme.errorContainer,
                        borderRadius: AppRadii.smBorder,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final route in failedRoutes)
                              Text(
                                '${l10n.retryDestination} · $route',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: context.textTheme.labelMedium?.copyWith(
                                  color: scheme.onErrorContainer,
                                ),
                              ),
                            Text(
                              failedDetails.join(' · '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: context.textTheme.bodySmall?.copyWith(
                                color: scheme.onErrorContainer,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
            if (textScale > 1.3)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  deliveryPills,
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      ?cancelPublishBtn,
                      scheduleButton,
                      actionButton,
                    ],
                  ),
                ],
              )
            else
              Row(
                children: <Widget>[
                  Expanded(child: deliveryPills),
                  const SizedBox(width: 10),
                  if (cancelPublishBtn != null) ...<Widget>[
                    cancelPublishBtn,
                    const SizedBox(width: 6),
                  ],
                  scheduleButton,
                  const SizedBox(width: 6),
                  actionButton,
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _TelegramOversizedBanner extends StatelessWidget {
  const _TelegramOversizedBanner({
    required this.viewModel,
    required this.oversized,
  });

  final StudioViewModel viewModel;
  final List<MediaItem> oversized;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colorScheme;
    final semantic = context.semanticColors;
    final names = oversized.take(2).map((item) => item.fileName).join(', ');
    final suffix = oversized.length > 2 ? ' +${oversized.length - 2}' : '';

    return Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        key: const Key('tg_oversized_banner'),
        decoration: BoxDecoration(
          color: scheme.surfaceContainer,
          borderRadius: AppRadii.smBorder,
          border: Border.all(color: semantic.warning),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 16,
                    color: semantic.warning,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.tgOversizedWarning(
                        oversized.length,
                        '$names$suffix',
                      ),
                      style: context.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              _InlineCheckbox(
                key: const Key('checkbox_skip_oversized_originals'),
                label: l10n.optionSkipOversizedOriginals,
                value: viewModel.skipOversizedTelegramOriginals,
                onChanged: viewModel.setSkipOversizedTelegramOriginals,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineCheckbox extends StatefulWidget {
  const _InlineCheckbox({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  State<_InlineCheckbox> createState() => _InlineCheckboxState();
}

class _InlineCheckboxState extends State<_InlineCheckbox> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;

    return Semantics(
      container: true,
      checked: widget.value,
      label: widget.label,
      enabled: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: AppRadii.xsBorder,
          border: _focused
              ? Border.all(color: scheme.primary, width: 1.5)
              : Border.all(color: Colors.transparent, width: 1.5),
        ),
        child: InkWell(
          borderRadius: AppRadii.xsBorder,
          onFocusChange: (focused) {
            if (_focused != focused) setState(() => _focused = focused);
          },
          onTap: () => widget.onChanged(!widget.value),
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  ExcludeFocus(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: Checkbox(
                        value: widget.value,
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onChanged: (next) => widget.onChanged(next ?? false),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      widget.label,
                      style: textTheme.labelMedium?.copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
