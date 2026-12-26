import 'dart:ui' as ui;

import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';

import '../../state/studio_view_model.dart';
import '../l10n_helpers.dart';
import 'media_thumbnail_image.dart';
import 'watermark_overlay.dart';

class PlatformPreviewStage extends StatelessWidget {
  const PlatformPreviewStage({
    super.key,
    required this.viewModel,
    this.onMenuStateChanged,
  });

  final MenuStateChanged? onMenuStateChanged;

  final StudioViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final group = viewModel.activeGroup;
    final channel = viewModel.activePreviewChannel;
    final hasMedia = group.mediaIds.isNotEmpty;
    final device = viewModel.previewDevice;

    return FpStudioBackdrop(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final isNarrow = constraints.maxWidth < 380 || textScale > 1.3;
          final horizontalPad = constraints.maxWidth < 380 ? 10.0 : 20.0;

          return Padding(
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPad,
              vertical: 14,
            ),
            child: Column(
              children: <Widget>[
                // Top preview header: channel title + Phone/Wide toggle
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Wrap(
                        spacing: 8,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          Text(
                            platformLabel(l10n, channel),
                            style: textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface,
                            ),
                          ),
                          Text(
                            l10n.livePreviewSubtitle,
                            style: textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      FpSegmentedPill<PreviewDeviceMode>(
                        key: const Key('device_mode_switcher'),
                        expand: isNarrow,
                        semanticLabel: l10n.previewDeviceSwitcherSemantics,
                        compact: true,
                        selected: device,
                        onSelected: viewModel.setPreviewDevice,
                        items: <FpSegmentItem<PreviewDeviceMode>>[
                          FpSegmentItem<PreviewDeviceMode>(
                            value: PreviewDeviceMode.phone,
                            label: l10n.previewDevicePhone,
                          ),
                          FpSegmentItem<PreviewDeviceMode>(
                            value: PreviewDeviceMode.wide,
                            label: l10n.previewDeviceWide,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Centered Device Frame
                Expanded(
                  child: Center(
                    child: AnimatedContainer(
                      key: const Key('preview_device_frame'),
                      duration: AppMotion.duration(context, AppMotion.medium),
                      curve: AppMotion.standard,
                      constraints: BoxConstraints(
                        maxWidth: device == PreviewDeviceMode.phone ? 368 : 540,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        borderRadius: device == PreviewDeviceMode.phone
                            ? const BorderRadius.all(Radius.circular(34))
                            : AppRadii.lgBorder,
                        border: Border.all(
                          color: device == PreviewDeviceMode.phone
                              ? scheme.surfaceContainerHighest
                              : scheme.outline,
                          width: device == PreviewDeviceMode.phone ? 7 : 1,
                        ),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: scheme.shadow.withValues(alpha: 0.24),
                            blurRadius: 24,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: device == PreviewDeviceMode.phone
                            ? const BorderRadius.all(Radius.circular(27))
                            : AppRadii.lgBorder,
                        child: Column(
                          mainAxisSize: MainAxisSize.max,
                          children: <Widget>[
                            if (device == PreviewDeviceMode.phone)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: scheme.outline,
                                    borderRadius: AppRadii.pillBorder,
                                  ),
                                  child: const SizedBox(width: 52, height: 5),
                                ),
                              ),
                            Expanded(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: channel == PlatformKind.telegram
                                      ? context.semanticColors.studioWash
                                      : scheme.surfaceContainerLow,
                                ),
                                child: LayoutBuilder(
                                  builder: (context, viewport) =>
                                      SingleChildScrollView(
                                        child: FpSharedAxisSwitcher(
                                          transitionType:
                                              SharedAxisTransitionType
                                                  .horizontal,
                                          child: KeyedSubtree(
                                            key: ValueKey<String>(
                                              '${group.id}_${channel.name}',
                                            ),
                                            child: switch (channel) {
                                              PlatformKind.telegram =>
                                                _TelegramProof(
                                                  viewModel: viewModel,
                                                  onMenuStateChanged:
                                                      onMenuStateChanged,
                                                  group: group,
                                                ),
                                              PlatformKind.instagram =>
                                                _InstagramProof(
                                                  viewportHeight:
                                                      viewport.maxHeight,
                                                  viewModel: viewModel,
                                                  onMenuStateChanged:
                                                      onMenuStateChanged,
                                                  group: group,
                                                ),
                                              PlatformKind.pinterest =>
                                                _PinterestProof(
                                                  viewModel: viewModel,
                                                  onMenuStateChanged:
                                                      onMenuStateChanged,
                                                  group: group,
                                                ),
                                            },
                                          ),
                                        ),
                                      ),
                                ),
                              ),
                            ),
                            if (device == PreviewDeviceMode.phone)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: scheme.outline,
                                    borderRadius: AppRadii.pillBorder,
                                  ),
                                  child: const SizedBox(width: 92, height: 4),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                // Bottom Channel Switcher Pill
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: FpSegmentedPill<PlatformKind>(
                    key: const Key('channel_switcher_preview'),
                    semanticLabel: l10n.previewChannelSwitcherSemantics,
                    compact: isNarrow,
                    selected: channel,
                    onSelected: viewModel.setPreviewChannel,
                    items: <FpSegmentItem<PlatformKind>>[
                      for (final platform in PlatformKind.values)
                        FpSegmentItem<PlatformKind>(
                          value: platform,
                          label: platformLabel(l10n, platform),
                          icon: isNarrow ? null : platformIcon(platform),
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
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

typedef MenuStateChanged = void Function(MenuController controller, bool open);

/// The strip and proof header edit the same post through the same menu.
class DestinationSwitcher extends StatefulWidget {
  const DestinationSwitcher({
    super.key,
    required this.viewModel,
    required this.group,
    required this.platform,
    required this.child,
    required this.onMenuStateChanged,
    this.routeTooltip,
    this.subtitle,
  });

  final StudioViewModel viewModel;
  final PostGroup group;
  final PlatformKind platform;
  final Widget child;
  final MenuStateChanged? onMenuStateChanged;
  final String? routeTooltip;
  final Widget? subtitle;

  @override
  State<DestinationSwitcher> createState() => _DestinationSwitcherState();
}

class _DestinationSwitcherState extends State<DestinationSwitcher> {
  final _controller = MenuController();

  @override
  void dispose() {
    widget.onMenuStateChanged?.call(_controller, false);
    super.dispose();
  }

  List<Widget> _menuItems(BuildContext context) {
    final vm = widget.viewModel;
    final platform = widget.platform;
    final l10n = context.l10n;
    final accounts = vm.accountsFor(platform);
    final items = <Widget>[];
    final detailStyle = context.textTheme.labelSmall?.copyWith(
      color: context.colorScheme.onSurfaceVariant,
    );

    Widget item(
      String key,
      String title,
      String? subtitle,
      bool selected,
      VoidCallback select, {
      Widget? icon,
    }) => MenuItemButton(
      key: Key(key),
      leadingIcon: selected
          ? const Icon(Icons.check_rounded, size: 18)
          : const SizedBox(width: 18),
      trailingIcon: icon,
      onPressed: select,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          if (subtitle != null)
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: detailStyle,
            ),
        ],
      ),
    );

    if (platform == PlatformKind.telegram) {
      final current = vm.resolvedTelegramChannelOf(widget.group);
      final channels = vm.telegramChannels;
      Widget channelItem(TelegramChannel ch) => item(
        'menu_route_tg_${ch.id}',
        ch.displayName,
        ch.channelId,
        ch.id == current?.id,
        () => vm.setGroupTelegramChannel(ch.id),
        icon: Icon(
          ch.hasDiscussionGroup
              ? Icons.forum_outlined
              : Icons.speaker_notes_off_outlined,
          size: 16,
          color: ch.hasDiscussionGroup
              ? context.semanticColors.ok
              : context.colorScheme.onSurfaceVariant,
          semanticLabel: ch.hasDiscussionGroup
              ? l10n.routingDiscussionLinked
              : l10n.routingNoDiscussion,
        ),
      );
      for (final bot in accounts) {
        final owned = channels.where((ch) => ch.accountId == bot.id);
        if (owned.isEmpty) continue;
        items.add(
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              l10n.routingBotGroupLabel(bot.displayName),
              style: detailStyle,
            ),
          ),
        );
        items.addAll(owned.map(channelItem));
      }
      for (final ch in channels) {
        if (!accounts.any((bot) => bot.id == ch.accountId)) {
          items.add(channelItem(ch));
        }
      }
    } else {
      final current = vm.resolvedAccountOf(widget.group, platform);
      final pin = platform == PlatformKind.pinterest;
      for (final account in accounts) {
        items.add(
          item(
            'menu_route_${pin ? 'pin' : 'ig'}_${account.id}',
            account.routingLabel,
            pin
                ? (account.standardAccess
                      ? l10n.routingStandardBadge
                      : l10n.routingTrialBadge)
                : null,
            account.id == current?.id,
            () => vm.setGroupPlatformAccount(platform, account.id),
          ),
        );
      }
    }
    if (widget.routeTooltip != null) {
      if (items.isNotEmpty) items.add(const Divider(height: 1));
      items.add(
        MenuItemButton(
          leadingIcon: const Icon(Icons.manage_accounts_outlined, size: 18),
          onPressed: () => vm.setNavigationPage(AppSection.settings),
          child: Text(
            platform == PlatformKind.telegram
                ? l10n.routingManageChannels
                : l10n.routingManageAccounts,
          ),
        ),
      );
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final inStrip = widget.routeTooltip != null;
    final prefix = inStrip ? 'routing_chip' : 'preview_switcher';
    final key = Key('${prefix}_${widget.platform.name}');
    Widget content(Widget child) => widget.subtitle == null
        ? child
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [child, widget.subtitle!],
          );
    if (widget.viewModel.isPublishingGroup(widget.group.id)) {
      return KeyedSubtree(key: key, child: content(widget.child));
    }
    final items = _menuItems(context);
    if (items.isEmpty) return content(widget.child);
    return MenuAnchor(
      key: key,
      controller: _controller,
      onOpen: () => widget.onMenuStateChanged?.call(_controller, true),
      onClose: () => widget.onMenuStateChanged?.call(_controller, false),
      menuChildren: items,
      builder: (context, controller, _) => FpSelectableTile(
        tooltip:
            widget.routeTooltip ?? context.l10n.routingSwitchDestinationTooltip,
        onTap: () => controller.isOpen ? controller.close() : controller.open(),
        borderRadius: AppRadii.xsBorder,
        padding: inStrip
            ? const EdgeInsets.symmetric(horizontal: 5, vertical: 6)
            : const EdgeInsets.symmetric(horizontal: 2),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 28),
          child: content(
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Flexible(child: widget.child),
                const Icon(Icons.keyboard_arrow_down_rounded, size: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProofAuthorRow extends StatelessWidget {
  const _ProofAuthorRow({
    required this.name,
    required this.subtitle,
    required this.isDisabled,
    required this.viewModel,
    required this.group,
    required this.platform,
    required this.onMenuStateChanged,
  });

  final StudioViewModel viewModel;
  final PostGroup group;
  final PlatformKind platform;
  final MenuStateChanged? onMenuStateChanged;
  final String name;
  final String subtitle;
  final bool isDisabled;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;

    return Row(
      children: <Widget>[
        ClipOval(
          child: Image.asset(
            'assets/branding/app_icon.png',
            width: 34,
            height: 34,
            fit: BoxFit.cover,
            filterQuality: FilterQuality.medium,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: SizedBox(
                width: 34,
                height: 34,
                child: Center(
                  child: Text(
                    l10n.appLogoBadge,
                    style: textTheme.labelSmall?.copyWith(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: DestinationSwitcher(
            viewModel: viewModel,
            group: group,
            platform: platform,
            onMenuStateChanged: onMenuStateChanged,
            subtitle: Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
          ),
        ),
        if (isDisabled)
          FpStatusBadge(
            label: l10n.previewOffBadge,
            tone: FpStatusTone.warning,
            showDot: false,
          ),
      ],
    );
  }
}

class _TelegramProof extends StatefulWidget {
  const _TelegramProof({
    required this.viewModel,
    required this.group,
    required this.onMenuStateChanged,
  });

  final MenuStateChanged? onMenuStateChanged;

  final StudioViewModel viewModel;
  final PostGroup group;

  @override
  State<_TelegramProof> createState() => _TelegramProofState();
}

class _TelegramProofState extends State<_TelegramProof> {
  bool _discussionExpanded = true;

  Widget _discussionBody(Widget child) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return _discussionExpanded ? child : const SizedBox.shrink();
    }
    return AnimatedCrossFade(
      duration: AppMotion.duration(context, AppMotion.fast),
      crossFadeState: _discussionExpanded
          ? CrossFadeState.showFirst
          : CrossFadeState.showSecond,
      firstChild: child,
      secondChild: const SizedBox.shrink(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final group = widget.group;
    final mark = widget.viewModel.effectiveWatermarkFor(group);
    final photos = widget.viewModel.keptPhotosOf(group);
    final activePhoto = widget.viewModel.previewPhotoOf(group);
    final draft = group.drafts[PlatformKind.telegram];
    final timeLabel = formatGroupTime(l10n, group);
    final configuredChannel = widget.viewModel.settings.telegramChannelId
        .trim();
    final channel = widget.viewModel.resolvedTelegramChannelOf(group);
    final channelDisplay =
        channel?.displayName ??
        widget.viewModel.connectedTelegramChannelTitle ??
        (configuredChannel.isNotEmpty
            ? configuredChannel
            : l10n.previewAccountStudio);
    final noDiscussion =
        (channel != null || configuredChannel.isNotEmpty) &&
        !widget.viewModel.resolvedTelegramHasDiscussionOf(group);
    final skipOversized = widget.viewModel.skipOversizedTelegramOriginals;
    final discussion = l10n.previewDiscussionSummary(
      widget.viewModel.telegramOriginalCount(group),
    );

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _ProofAuthorRow(
            viewModel: widget.viewModel,
            group: group,
            platform: PlatformKind.telegram,
            onMenuStateChanged: widget.onMenuStateChanged,
            name: channelDisplay,
            subtitle: channel == null
                ? l10n.previewPublicChannel
                : '${channel.channelId} · ${channel.hasDiscussionGroup ? l10n.routingDiscussionLinked : l10n.routingNoDiscussion}',
            isDisabled: draft?.enabled != true,
          ),
          const SizedBox(height: 12),
          // Channel message bubble
          DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(16),
                bottomRight: Radius.circular(16),
                bottomLeft: Radius.circular(4),
              ),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (photos.isNotEmpty) ...<Widget>[
                    if (widget.viewModel.videoOf(group) case final clip?)
                      _VideoProof(media: clip, platform: PlatformKind.telegram)
                    else
                      _TelegramAlbumGrid(
                        watermark: mark,
                        photos: photos,
                        activePhotoId: activePhoto?.id,
                        onSelect: (photoId) =>
                            widget.viewModel.selectPhoto(group.id, photoId),
                      ),
                    const SizedBox(height: 10),
                  ],
                  Text(
                    draft?.caption ?? '',
                    style: textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.previewChannelPostMeta(timeLabel),
                    style: textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (photos.isNotEmpty &&
              group.tgAttachOriginals &&
              widget.viewModel.videoOf(group) == null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Semantics(
                  container: true,
                  button: true,
                  expanded: _discussionExpanded,
                  label: discussion,
                  child: InkWell(
                    key: const Key('telegram_discussion_tile'),
                    borderRadius: AppRadii.xsBorder,
                    onTap: () => setState(
                      () => _discussionExpanded = !_discussionExpanded,
                    ),
                    child: ExcludeSemantics(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 4,
                        ),
                        child: Row(
                          children: <Widget>[
                            Icon(
                              _discussionExpanded
                                  ? Icons.expand_more_rounded
                                  : Icons.chevron_right_rounded,
                              size: 18,
                              color: scheme.primary,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                discussion,
                                style: textTheme.labelLarge?.copyWith(
                                  color: scheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                _discussionBody(
                  Padding(
                    padding: const EdgeInsets.only(left: 12, top: 6),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        borderRadius: AppRadii.smBorder,
                        border: Border.all(color: scheme.outlineVariant),
                      ),
                      child: ClipRRect(
                        borderRadius: AppRadii.smBorder,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border(
                              left: BorderSide(color: scheme.primary, width: 3),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                Text(
                                  l10n.previewAccountStudio,
                                  style: textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: scheme.onSurface,
                                  ),
                                ),
                                Text(
                                  noDiscussion
                                      ? l10n.routingNoDiscussionOriginalsWarning
                                      : l10n.previewAutoReplySubtitle,
                                  style: textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                for (final photo in photos) ...<Widget>[
                                  const SizedBox(height: 4),
                                  if (mark.isEnabled)
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: ClipRRect(
                                        borderRadius: AppRadii.xsBorder,
                                        child: SizedBox(
                                          width: 84,
                                          height: 56,
                                          child: Stack(
                                            fit: StackFit.expand,
                                            children: [
                                              MediaThumbnailImage(
                                                media: photo,
                                                fit: BoxFit.cover,
                                                cacheWidth: 168,
                                              ),
                                              if (mark.applyToTelegramOriginals)
                                                WatermarkOverlay(config: mark),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  Builder(
                                    builder: (context) {
                                      final isOversized =
                                          photo.fileSizeBytes >
                                          PlatformRules
                                              .telegramMaxFileSizeBytes;
                                      final semantic = context.semanticColors;
                                      final textScale =
                                          MediaQuery.textScalerOf(
                                            context,
                                          ).scale(14) /
                                          14;
                                      final fileSizeText = Text(
                                        formatFileSizeMb(
                                          l10n,
                                          photo.fileSizeBytes,
                                        ),
                                        style: textTheme.labelSmall?.copyWith(
                                          fontFamily: 'monospace',
                                          color: isOversized
                                              ? semantic.warning
                                              : scheme.onSurfaceVariant,
                                        ),
                                      );
                                      final oversizedBadge = isOversized
                                          ? FpStatusBadge(
                                              label: l10n.previewOversizedBadge,
                                              tone: FpStatusTone.warning,
                                              showDot: false,
                                            )
                                          : null;
                                      return DecoratedBox(
                                        decoration: BoxDecoration(
                                          color: scheme.surfaceContainer,
                                          borderRadius: AppRadii.xsBorder,
                                          border: isOversized
                                              ? Border.all(
                                                  color: semantic.warning,
                                                )
                                              : null,
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 6,
                                          ),
                                          child: textScale > 1.35
                                              ? Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: <Widget>[
                                                    Row(
                                                      children: <Widget>[
                                                        Icon(
                                                          isOversized
                                                              ? Icons
                                                                    .warning_amber_rounded
                                                              : Icons
                                                                    .insert_drive_file_outlined,
                                                          size: 15,
                                                          color: isOversized
                                                              ? semantic.warning
                                                              : scheme.primary,
                                                        ),
                                                        const SizedBox(
                                                          width: 6,
                                                        ),
                                                        Expanded(
                                                          child: Text(
                                                            photo.fileName,
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style: textTheme.labelSmall?.copyWith(
                                                              fontFamily:
                                                                  'monospace',
                                                              decoration:
                                                                  isOversized &&
                                                                      skipOversized
                                                                  ? TextDecoration
                                                                        .lineThrough
                                                                  : null,
                                                              color:
                                                                  isOversized &&
                                                                      skipOversized
                                                                  ? scheme
                                                                        .onSurfaceVariant
                                                                  : scheme
                                                                        .onSurface,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Wrap(
                                                      spacing: 6,
                                                      runSpacing: 4,
                                                      crossAxisAlignment:
                                                          WrapCrossAlignment
                                                              .center,
                                                      children: <Widget>[
                                                        ?oversizedBadge,
                                                        fileSizeText,
                                                      ],
                                                    ),
                                                  ],
                                                )
                                              : Row(
                                                  children: <Widget>[
                                                    Icon(
                                                      isOversized
                                                          ? Icons
                                                                .warning_amber_rounded
                                                          : Icons
                                                                .insert_drive_file_outlined,
                                                      size: 15,
                                                      color: isOversized
                                                          ? semantic.warning
                                                          : scheme.primary,
                                                    ),
                                                    const SizedBox(width: 6),
                                                    Expanded(
                                                      child: Text(
                                                        photo.fileName,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: textTheme.labelSmall?.copyWith(
                                                          fontFamily:
                                                              'monospace',
                                                          decoration:
                                                              isOversized &&
                                                                  skipOversized
                                                              ? TextDecoration
                                                                    .lineThrough
                                                              : null,
                                                          color:
                                                              isOversized &&
                                                                  skipOversized
                                                              ? scheme
                                                                    .onSurfaceVariant
                                                              : scheme
                                                                    .onSurface,
                                                        ),
                                                      ),
                                                    ),
                                                    if (oversizedBadge !=
                                                        null) ...<Widget>[
                                                      const SizedBox(width: 6),
                                                      oversizedBadge,
                                                    ],
                                                    const SizedBox(width: 6),
                                                    fileSizeText,
                                                  ],
                                                ),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            )
          else
            Text(
              l10n.previewNoCommentAttachments,
              style: textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

class _TelegramAlbumGrid extends StatelessWidget {
  final WatermarkConfig watermark;
  const _TelegramAlbumGrid({
    required this.watermark,
    required this.photos,
    required this.activePhotoId,
    required this.onSelect,
  });

  final List<MediaItem> photos;
  final String? activePhotoId;
  final ValueChanged<String> onSelect;

  Widget _tile(BuildContext context, MediaItem photo) {
    return _TelegramAlbumTile(
      watermark: watermark,
      photo: photo,
      isSelected: photo.id == activePhotoId,
      onTap: () => onSelect(photo.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: AppRadii.smBorder,
      child: photos.length == 1
          ? AspectRatio(aspectRatio: 4 / 3, child: _tile(context, photos.first))
          : photos.length == 2
          ? SizedBox(
              height: 176,
              child: Row(
                children: <Widget>[
                  Expanded(child: _tile(context, photos[0])),
                  const SizedBox(width: 3),
                  Expanded(child: _tile(context, photos[1])),
                ],
              ),
            )
          : SizedBox(
              height: 196,
              child: Row(
                children: <Widget>[
                  Expanded(flex: 13, child: _tile(context, photos[0])),
                  const SizedBox(width: 3),
                  Expanded(
                    flex: 10,
                    child: Column(
                      children: <Widget>[
                        Expanded(child: _tile(context, photos[1])),
                        const SizedBox(height: 3),
                        Expanded(
                          child: Stack(
                            fit: StackFit.expand,
                            children: <Widget>[
                              _tile(context, photos[2]),
                              if (photos.length > 3)
                                IgnorePointer(
                                  child: ColoredBox(
                                    color: context.colorScheme.scrim.withValues(
                                      alpha: 0.66,
                                    ),
                                    child: Center(
                                      child: Text(
                                        '+${photos.length - 3}',
                                        style: context.textTheme.titleMedium
                                            ?.copyWith(
                                              color: context
                                                  .semanticColors
                                                  .photoPaper,
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _InstagramProof extends StatefulWidget {
  final double viewportHeight;
  const _InstagramProof({
    required this.viewportHeight,
    required this.viewModel,
    required this.group,
    required this.onMenuStateChanged,
  });

  final MenuStateChanged? onMenuStateChanged;

  final StudioViewModel viewModel;
  final PostGroup group;

  @override
  State<_InstagramProof> createState() => _InstagramProofState();
}

class _InstagramProofState extends State<_InstagramProof> {
  static const int _captionFoldLimit = 115;

  double _dragAccumulated = 0;
  bool _captionExpanded = false;

  @override
  void didUpdateWidget(covariant _InstagramProof oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.group.id != widget.group.id) {
      _captionExpanded = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colorScheme;
    final semantic = context.semanticColors;
    final textTheme = context.textTheme;
    final group = widget.group;
    final photos = widget.viewModel.keptPhotosOf(group);
    final activePhoto = widget.viewModel.previewPhotoOf(group);
    if (activePhoto == null) return const SizedBox.shrink();

    final index = photos.indexOf(activePhoto);
    final draft = group.drafts[PlatformKind.instagram];
    final timeLabel = formatGroupTime(l10n, group);
    final account = widget.viewModel.resolvedAccountOf(
      group,
      PlatformKind.instagram,
    );
    final connectedIg = widget.viewModel.connectedInstagramUsername;
    final handle =
        account?.routingLabel ??
        (connectedIg != null ? '@$connectedIg' : l10n.previewAccountStudio);
    final fullCaption = draft?.caption ?? '';
    final canFoldCaption =
        fullCaption.length > _captionFoldLimit ||
        '\n'.allMatches(fullCaption).length >= 2;
    final displayedCaption = canFoldCaption && !_captionExpanded
        ? _truncateInstagramCaption(fullCaption, _captionFoldLimit)
        : fullCaption;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: _ProofAuthorRow(
              viewModel: widget.viewModel,
              group: group,
              platform: PlatformKind.instagram,
              onMenuStateChanged: widget.onMenuStateChanged,
              name: handle,
              subtitle: timeLabel,
              isDisabled: draft?.enabled != true,
            ),
          ),
          const SizedBox(height: 10),
          // Swipeable framed artwork
          Semantics(
            label: activePhoto.fileName,
            onIncrease: photos.length > 1
                ? () => widget.viewModel.stepPreviewPhoto(1)
                : null,
            onDecrease: photos.length > 1
                ? () => widget.viewModel.stepPreviewPhoto(-1)
                : null,
            child: GestureDetector(
              key: const Key('instagram_swipe_stage'),
              onHorizontalDragStart: (_) => _dragAccumulated = 0,
              onHorizontalDragUpdate: (details) =>
                  _dragAccumulated += details.delta.dx,
              onHorizontalDragEnd: (details) {
                final velocity = details.primaryVelocity ?? 0;
                if (velocity < -140 || _dragAccumulated < -32) {
                  widget.viewModel.stepPreviewPhoto(1);
                } else if (velocity > 140 || _dragAccumulated > 32) {
                  widget.viewModel.stepPreviewPhoto(-1);
                }
                _dragAccumulated = 0;
              },
              child: Stack(
                children: <Widget>[
                  if (widget.viewModel.videoOf(group) case final clip?)
                    Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth:
                              (widget.viewportHeight - 92).clamp(280, 960) *
                              9 /
                              16,
                        ),
                        child: _VideoProof(
                          media: clip,
                          platform: PlatformKind.instagram,
                          showGuide: widget.viewModel.showReelsSafeZoneOverlay,
                        ),
                      ),
                    )
                  else
                    _InstagramFramedArtwork(
                      watermark: widget.viewModel.effectiveWatermarkFor(group),
                      media: activePhoto,
                      cropMode: group.igCropMode,
                      showGrid: widget.viewModel.showCropGrid,
                    ),
                  if (photos.length > 1)
                    Positioned(
                      top: 10,
                      right: 10,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: scheme.scrim.withValues(alpha: 0.72),
                          borderRadius: AppRadii.pillBorder,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          child: Text(
                            l10n.previewPhotoIndex(index + 1, photos.length),
                            style: textTheme.labelSmall?.copyWith(
                              color: semantic.photoPaper,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (photos.length > 1) ...<Widget>[
            const SizedBox(height: 6),
            _PhotoPager(
              photos: photos,
              activeIndex: index,
              onStep: widget.viewModel.stepPreviewPhoto,
              onSelect: (id) => widget.viewModel.selectPhoto(group.id, id),
            ),
          ],
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text.rich(
                  key: const Key('instagram_preview_caption'),
                  TextSpan(
                    children: <InlineSpan>[
                      TextSpan(
                        text: '$handle ',
                        style: textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurface,
                        ),
                      ),
                      TextSpan(
                        text: displayedCaption,
                        style: textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
                if (canFoldCaption)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      key: const Key('btn_ig_caption_more'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        minimumSize: const Size(0, 26),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                      ),
                      onPressed: () =>
                          setState(() => _captionExpanded = !_captionExpanded),
                      child: Text(
                        _captionExpanded
                            ? l10n.previewLess
                            : '… ${l10n.previewMore}',
                      ),
                    ),
                  ),
                if (draft != null && draft.hashtags.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(
                    draft.hashtags.join(' '),
                    style: textTheme.bodySmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InstagramFramedArtwork extends StatelessWidget {
  final WatermarkConfig watermark;
  const _InstagramFramedArtwork({
    required this.watermark,
    required this.media,
    required this.cropMode,
    required this.showGrid,
  });

  final MediaItem media;
  final InstagramCropMode cropMode;
  final bool showGrid;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;

    final originalAspect = media.width > 0 && media.height > 0
        ? (media.width / media.height).clamp(0.5, 2.2)
        : 4 / 3;
    final double aspect = switch (cropMode) {
      InstagramCropMode.original => originalAspect,
      InstagramCropMode.crop4x5 => 4 / 5,
      InstagramCropMode.crop1x1 ||
      InstagramCropMode.fitWhite ||
      InstagramCropMode.fitBlur => 1,
    };

    Widget frameBody;
    if (cropMode == InstagramCropMode.fitWhite) {
      frameBody = ColoredBox(
        color: semantic.photoPaper,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Center(
            child: MediaThumbnailImage(
              media: media,
              fit: BoxFit.contain,
              preferFullRes: true,
            ),
          ),
        ),
      );
    } else if (cropMode == InstagramCropMode.fitBlur) {
      frameBody = ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Transform.scale(
                scale: 1.16,
                child: MediaThumbnailImage(
                  media: media,
                  fit: BoxFit.cover,
                  preferFullRes: true,
                ),
              ),
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: MediaThumbnailImage(
                  media: media,
                  fit: BoxFit.contain,
                  preferFullRes: true,
                ),
              ),
            ),
          ],
        ),
      );
    } else {
      frameBody = MediaThumbnailImage(
        media: media,
        fit: BoxFit.cover,
        preferFullRes: true,
      );
    }

    return AspectRatio(
      aspectRatio: aspect,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          frameBody,
          if (watermark.isEnabled) WatermarkOverlay(config: watermark),
          if (showGrid)
            IgnorePointer(
              child: CustomPaint(
                painter: _RuleOfThirdsPainter(
                  color: semantic.photoPaper.withValues(alpha: 0.42),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RuleOfThirdsPainter extends CustomPainter {
  const _RuleOfThirdsPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    final thirdW = size.width / 3;
    final thirdH = size.height / 3;
    canvas
      ..drawLine(Offset(thirdW, 0), Offset(thirdW, size.height), paint)
      ..drawLine(Offset(thirdW * 2, 0), Offset(thirdW * 2, size.height), paint)
      ..drawLine(Offset(0, thirdH), Offset(size.width, thirdH), paint)
      ..drawLine(Offset(0, thirdH * 2), Offset(size.width, thirdH * 2), paint);
  }

  @override
  bool shouldRepaint(_RuleOfThirdsPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _PinterestProof extends StatelessWidget {
  const _PinterestProof({
    required this.viewModel,
    required this.group,
    required this.onMenuStateChanged,
  });

  final MenuStateChanged? onMenuStateChanged;

  final StudioViewModel viewModel;
  final PostGroup group;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final photos = viewModel.keptPhotosOf(group);
    final activePhoto = viewModel.previewPhotoOf(group);
    final coverPhoto = viewModel.coverPhotoOf(group);
    final draft = group.drafts[PlatformKind.pinterest];
    final account = viewModel.resolvedAccountOf(group, PlatformKind.pinterest);
    final standard =
        account?.standardAccess ?? viewModel.settings.pinterestStandardAccess;
    final board = viewModel.boardById(draft?.boardId, accountId: account?.id);
    final allPhotos = draft?.pinterestAllPhotos == true;
    final displayPhoto = allPhotos ? activePhoto : coverPhoto;
    if (displayPhoto == null) return const SizedBox.shrink();

    final index = photos.indexOf(activePhoto ?? displayPhoto);
    final related = viewModel.relatedAssetsForBoard(board.id);

    final badgeLabel = draft?.enabled != true
        ? l10n.previewOffBadge
        : displayPhoto.isVideo
        ? l10n.videoPin
        : (allPhotos
              ? l10n.previewPinOfTotal(index + 1, photos.length)
              : l10n.previewPinCoverOnly);
    final badgeTone = draft?.enabled != true
        ? FpStatusTone.warning
        : FpStatusTone.neutral;

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    platformIcon(PlatformKind.pinterest),
                    size: 16,
                    color: scheme.onSurface,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      board.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
              FpStatusBadge(
                key: const Key('badge_preview_pin_tier'),
                label: standard
                    ? l10n.settingsStatusStandard
                    : l10n.settingsStatusTrial,
                tone: standard ? FpStatusTone.neutral : FpStatusTone.warning,
                showDot: false,
              ),
              if (!displayPhoto.isVideo || draft?.enabled != true)
                FpStatusBadge(
                  label: badgeLabel,
                  tone: badgeTone,
                  showDot: false,
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (viewModel.videoOf(group) case final clip?)
            _VideoProof(media: clip, platform: PlatformKind.pinterest)
          else
            ClipRRect(
              borderRadius: AppRadii.lgBorder,
              child: AspectRatio(
                aspectRatio: displayPhoto.width > 0 && displayPhoto.height > 0
                    ? (displayPhoto.width / displayPhoto.height).clamp(0.6, 1.8)
                    : 4 / 3,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MediaThumbnailImage(
                      media: displayPhoto,
                      fit: BoxFit.cover,
                      preferFullRes: true,
                    ),
                    if (viewModel.effectiveWatermarkFor(group).isEnabled)
                      WatermarkOverlay(
                        config: viewModel.effectiveWatermarkFor(group),
                      ),
                  ],
                ),
              ),
            ),
          if (allPhotos && photos.length > 1) ...<Widget>[
            const SizedBox(height: 8),
            _PhotoPager(
              photos: photos,
              activeIndex: index,
              onStep: viewModel.stepPreviewPhoto,
              onSelect: (id) => viewModel.selectPhoto(group.id, id),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            draft?.title ?? '',
            style: textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            draft?.caption ?? '',
            style: textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (draft != null && draft.hashtags.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              draft.hashtags.join(' '),
              style: textTheme.bodySmall?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          const SizedBox(height: 14),
          _ProofAuthorRow(
            viewModel: viewModel,
            group: group,
            platform: PlatformKind.pinterest,
            onMenuStateChanged: onMenuStateChanged,
            name: account?.routingLabel ?? l10n.previewAccountStudio,
            subtitle: formatGroupTime(l10n, group),
            isDisabled: false,
          ),
          if (viewModel.isDemoWorkspace) ...<Widget>[
            const SizedBox(height: 14),
            Text(
              l10n.previewMoreFromBoard(board.name),
              style: textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                for (var i = 0; i < related.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: AppRadii.mdBorder,
                      child: SizedBox(
                        height: 112,
                        child: Image.asset(
                          related[i],
                          fit: BoxFit.cover,
                          excludeFromSemantics: true,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ] else if (board.description.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Text(
              board.description.trim(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _VideoProof extends StatelessWidget {
  const _VideoProof({
    required this.media,
    required this.platform,
    this.showGuide = false,
  });
  final MediaItem media;
  final PlatformKind platform;
  final bool showGuide;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scheme = context.colorScheme;
    final reel = platform == PlatformKind.instagram;
    final ratio =
        media.video?.effectiveAspectRatio(media.width, media.height) ?? 16 / 9;
    return ClipRRect(
      key: Key('video_preview_${platform.name}'),
      borderRadius: AppRadii.mdBorder,
      child: AspectRatio(
        aspectRatio: reel ? 9 / 16 : ratio.clamp(9 / 16, 2.0),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: scheme.surfaceContainerHighest,
              child: MediaThumbnailImage(
                media: media,
                fit: reel ? BoxFit.cover : BoxFit.contain,
              ),
            ),
            if (reel && showGuide)
              LayoutBuilder(
                key: const Key('reels_safe_zone'),
                builder: (context, size) {
                  final top = size.maxHeight * .14;
                  final bottom = size.maxHeight * .25;
                  final right = size.maxWidth * .17;
                  final shade = ColoredBox(
                    color: scheme.scrim.withValues(alpha: .5),
                  );
                  return Stack(
                    children: [
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: top,
                        child: shade,
                      ),
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        height: bottom,
                        child: shade,
                      ),
                      Positioned(
                        top: top,
                        bottom: bottom,
                        right: 0,
                        width: right,
                        child: shade,
                      ),
                      Positioned(
                        top: top,
                        bottom: bottom,
                        left: 0,
                        right: right,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: scheme.primaryContainer.withValues(
                                alpha: .95,
                              ),
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            Center(
              child: CircleAvatar(
                radius: 23,
                backgroundColor: scheme.surface.withValues(alpha: .85),
                foregroundColor: scheme.onSurface,
                child: const Icon(Icons.play_arrow_rounded, size: 32),
              ),
            ),
            Positioned(
              left: 10,
              right: 10,
              top: 10,
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  FpStatusBadge(
                    label: videoTime(media.video?.durationMs ?? 0),
                    icon: Icons.videocam_outlined,
                  ),
                  FpStatusBadge(
                    showDot: false,
                    label: switch (platform) {
                      PlatformKind.telegram => l.videoStreaming,
                      PlatformKind.instagram => l.videoReels,
                      PlatformKind.pinterest => l.videoPin,
                    },
                  ),
                ],
              ),
            ),
            if (reel)
              Positioned(
                bottom: 16,
                right: 10,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.surface.withValues(alpha: .75),
                    borderRadius: AppRadii.pillBorder,
                  ),
                  child: const Padding(
                    padding: EdgeInsets.all(8),
                    child: Column(
                      spacing: 12,
                      children: [
                        Icon(Icons.favorite_border),
                        Icon(Icons.chat_bubble_outline),
                        Icon(Icons.send_outlined),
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

class _PhotoPager extends StatelessWidget {
  const _PhotoPager({
    required this.photos,
    required this.activeIndex,
    required this.onStep,
    required this.onSelect,
  });

  final List<MediaItem> photos;
  final int activeIndex;
  final ValueChanged<int> onStep;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        IconButton(
          key: const Key('btn_prev_photo'),
          visualDensity: VisualDensity.compact,
          tooltip: l10n.previewPrevPhoto,
          onPressed: () => onStep(-1),
          icon: const Icon(Icons.chevron_left_rounded, size: 20),
        ),
        Flexible(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (var i = 0; i < photos.length; i++)
                  _PagerDot(
                    active: i == activeIndex,
                    tooltip: l10n.previewPhotoTooltip(i + 1),
                    onTap: () => onSelect(photos[i].id),
                  ),
              ],
            ),
          ),
        ),
        IconButton(
          key: const Key('btn_next_photo'),
          visualDensity: VisualDensity.compact,
          tooltip: l10n.previewNextPhoto,
          onPressed: () => onStep(1),
          icon: const Icon(Icons.chevron_right_rounded, size: 20),
        ),
      ],
    );
  }
}

class _TelegramAlbumTile extends StatefulWidget {
  final WatermarkConfig watermark;
  const _TelegramAlbumTile({
    required this.watermark,
    required this.photo,
    required this.isSelected,
    required this.onTap,
  });

  final MediaItem photo;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  State<_TelegramAlbumTile> createState() => _TelegramAlbumTileState();
}

class _TelegramAlbumTileState extends State<_TelegramAlbumTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final showRing = widget.isSelected || _focused;
    return Semantics(
      container: true,
      button: true,
      selected: widget.isSelected,
      label: widget.photo.fileName,
      child: Material(
        color: scheme.surfaceContainerHigh,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          onFocusChange: (focused) {
            if (_focused != focused) setState(() => _focused = focused);
          },
          child: ExcludeSemantics(
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                MediaThumbnailImage(
                  media: widget.photo,
                  fit: BoxFit.cover,
                  preferFullRes: true,
                ),
                if (widget.watermark.isEnabled)
                  WatermarkOverlay(config: widget.watermark),
                if (showRing)
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: scheme.primary,
                          width: _focused ? 3.0 : 2.5,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PagerDot extends StatefulWidget {
  const _PagerDot({
    required this.active,
    required this.tooltip,
    required this.onTap,
  });

  final bool active;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_PagerDot> createState() => _PagerDotState();
}

class _PagerDotState extends State<_PagerDot> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Semantics(
      container: true,
      button: true,
      selected: widget.active,
      label: widget.tooltip,
      child: Tooltip(
        message: widget.tooltip,
        excludeFromSemantics: true,
        child: InkWell(
          onTap: widget.onTap,
          onFocusChange: (focused) {
            if (_focused != focused) setState(() => _focused = focused);
          },
          customBorder: const CircleBorder(),
          child: ExcludeSemantics(
            child: SizedBox(
              width: 28,
              height: 28,
              child: Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: _focused
                        ? Border.all(color: scheme.primary, width: 2)
                        : null,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: AnimatedContainer(
                      duration: AppMotion.duration(context, AppMotion.fast),
                      width: widget.active ? 9 : 6,
                      height: widget.active ? 9 : 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: widget.active ? scheme.primary : scheme.outline,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _truncateInstagramCaption(String caption, int limit) {
  final lines = caption.split('\n');
  final clippedLines = lines.length > 2 ? lines.take(2).join('\n') : caption;
  if (clippedLines.length <= limit) return clippedLines.trimRight();
  final slice = String.fromCharCodes(clippedLines.runes.take(limit));
  final lastSpace = slice.lastIndexOf(' ');
  return (lastSpace > limit ~/ 2 ? slice.substring(0, lastSpace) : slice)
      .trimRight();
}
