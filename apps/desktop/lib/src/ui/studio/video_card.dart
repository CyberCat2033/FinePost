import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';

import '../../state/studio_view_model.dart';
import '../l10n_helpers.dart';
import 'media_thumbnail_image.dart';

class UnifiedVideoCard extends StatelessWidget {
  const UnifiedVideoCard({
    super.key,
    required this.viewModel,
    required this.media,
    required this.onInspect,
  });
  final StudioViewModel viewModel;
  final MediaItem media;
  final VoidCallback onInspect;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final vm = viewModel;
    final group = vm.activeGroup;
    final video = media.video;
    final checks = {
      for (final p in PlatformKind.values) p: vm.videoValidation(group, p),
    };
    final telegram = checks[PlatformKind.telegram]!;
    final oversized = telegram.issues.contains(VideoIssue.telegramOver50MiB);
    final missingMetadata = telegram.issues.contains(
      VideoIssue.missingMetadata,
    );
    final warnings = <String>{
      for (final entry in checks.entries)
        if (!entry.value.isEligible)
          for (final issue in entry.value.issues)
            if (issue == VideoIssue.missingMetadata ||
                issue == VideoIssue.telegramOver50MiB)
              videoIssueMessage(l, entry.key, issue)
            else
              '${platformLabel(l, entry.key)} · ${videoIssueMessage(l, entry.key, issue)}',
    };
    final gps = video?.hasGpsMetadata == true;
    final width =
        video?.effectiveWidth(media.width, media.height) ?? media.width;
    final height =
        video?.effectiveHeight(media.width, media.height) ?? media.height;
    final codec = switch (video?.videoCodec) {
      'h264' => 'H.264',
      'h265' || 'hevc' => 'H.265',
      final name => name?.toUpperCase(),
    };
    final details = Column(
      spacing: 6,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          [
            if (width > 0 && height > 0) '$width×$height',
            ?codec,
            ?video?.audioCodec?.toUpperCase(),
          ].join(' · '),
          style: context.textTheme.titleSmall,
        ),
        Text(
          [
            if (video?.fps case final fps?)
              l.videoFps(fps.toStringAsFixed(fps % 1 == 0 ? 0 : 2)),
            formatFileSizeMb(l, media.fileSizeBytes),
          ].join(' · '),
          style: context.textTheme.bodyMedium,
        ),
        if (!missingMetadata)
          FpStatusBadge(
            label: !gps
                ? l.videoGpsAbsent
                : group.stripGps
                ? l.exifGpsStripped
                : l.videoGpsPresent,
            tone: gps && !group.stripGps
                ? FpStatusTone.warning
                : FpStatusTone.neutral,
            icon: gps && !group.stripGps
                ? Icons.location_on_outlined
                : Icons.location_off_outlined,
          ),
        FilledButton.tonalIcon(
          key: const Key('video_inspector_open'),
          clipBehavior: Clip.antiAlias,
          onPressed: onInspect,
          icon: const Icon(Icons.tune_rounded),
          label: Text(l.videoInspector),
        ),
      ],
    );
    final poster = FpSelectableTile(
      padding: EdgeInsets.zero,
      borderRadius: AppRadii.mdBorder,
      tooltip: l.videoCover,
      semanticLabel: l.videoCover,
      onTap: onInspect,
      child: SizedBox(
        width: 106,
        height: 148,
        child: Stack(
          fit: StackFit.expand,
          children: [
            MediaThumbnailImage(media: media, fit: BoxFit.cover),
            Positioned(
              left: 5,
              right: 5,
              bottom: 6,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: FpStatusBadge(
                    label: videoTime(video?.durationMs ?? 0),
                    icon: Icons.play_arrow_rounded,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final skip =
        oversized &&
        !telegram.isEligible &&
        group.drafts[PlatformKind.telegram]?.enabled == true;
    return FpSurfaceCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          LayoutBuilder(
            builder: (context, constraints) =>
                constraints.maxWidth < 330 ||
                    MediaQuery.textScalerOf(context).scale(14) > 20
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [poster, details],
                  )
                : Row(
                    spacing: 14,
                    children: [
                      poster,
                      Expanded(child: details),
                    ],
                  ),
          ),
          const Divider(height: 1),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final entry in checks.entries)
                FpStatusBadge(
                  key: Key('video_check_${entry.key.name}'),
                  icon: entry.value.isEligible
                      ? Icons.check_rounded
                      : Icons.warning_amber_rounded,
                  tone: entry.value.isEligible
                      ? FpStatusTone.ok
                      : FpStatusTone.warning,
                  label: switch (entry.key) {
                    PlatformKind.telegram =>
                      entry.value.requiresTranscode
                          ? l.videoTranscoding
                          : oversized
                          ? l.videoTooLarge
                          : l.videoTg,
                    PlatformKind.instagram => l.videoReels,
                    PlatformKind.pinterest => l.videoPin,
                  },
                ),
            ],
          ),
          for (final warning in warnings)
            Text(
              warning,
              style: context.textTheme.bodySmall?.copyWith(
                color: context.colorScheme.error,
              ),
            ),
          if (skip)
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                OutlinedButton(
                  onPressed: () => vm.updateVideoExportSettings(
                    vm.settings.videoExport.copyWith(
                      autoTranscodeTelegramOver50Mb: true,
                    ),
                  ),
                  child: Text(l.videoAuto),
                ),
                TextButton(
                  onPressed: vm.isPublishingActiveGroup
                      ? null
                      : () => vm.togglePlatform(PlatformKind.telegram),
                  child: Text(l.videoSkipTg),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
