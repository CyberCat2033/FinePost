import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';

import '../../state/studio_view_model.dart';
import '../l10n_helpers.dart';
import 'caption_language_pills.dart';
import 'media_tool_controls.dart';
import 'media_tools_drawer.dart';

class CurationRibbon extends StatelessWidget {
  const CurationRibbon({
    super.key,
    required this.viewModel,
    required this.onOpen,
  });
  final StudioViewModel viewModel;
  final ValueChanged<MediaToolTab> onOpen;

  @override
  Widget build(BuildContext context) {
    final vm = viewModel;
    final l = context.l10n;
    final group = vm.activeGroup;
    final frames = vm.orderedPhotosOf(group);
    final culled = frames.where((m) => m.isCulled).length;
    late final analysis = vm.cullAnalysis;
    late final flagged = analysis.blurryIds
        .union(analysis.recommendedCullIds)
        .length;
    late final status = flagged + culled > 0
        ? l.cullSummary(flagged, culled)
        : frames.any((m) => m.sharpnessScore != null)
        ? l.sharpStatus
        : l.cullUnscored;
    final mark = vm.effectiveWatermarkFor(group);
    final markStatus = [
      watermarkModeLabel(context, mark.mode),
      if (mark.isEnabled) '${(mark.opacity * 100).round()}%',
      if (group.watermarkOverride != null) l.presetCustomLabel,
    ].join(' · ');
    String tag(PlatformKind p) => vm.effectiveLanguageFor(group, p).displayTag;
    final summary = frames.isEmpty
        ? tag(PlatformKind.telegram)
        : l.languageSummary(
            tag(PlatformKind.telegram),
            tag(PlatformKind.instagram),
            tag(PlatformKind.pinterest),
          );

    Widget pill(
      String id,
      IconData icon,
      String name,
      String value,
      VoidCallback open,
    ) => Tooltip(
      message: name,
      child: FilledButton.tonal(
        key: Key('ribbon_$id'),
        clipBehavior: Clip.antiAlias,
        style: FilledButton.styleFrom(
          backgroundColor: context.colorScheme.surfaceContainerHigh,
          foregroundColor: context.colorScheme.onSurface,
          minimumSize: const Size(0, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        ),
        onPressed: open,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 5,
          children: [
            Icon(icon, size: 16, color: context.colorScheme.primary),
            Flexible(child: Text(value, style: context.textTheme.labelMedium)),
          ],
        ),
      ),
    );
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (frames.isNotEmpty && vm.videoOf(group) == null) ...[
          pill(
            'culling',
            Icons.filter_center_focus,
            l.reviewCulls,
            '${l.cullingLabel} · $status',
            () => onOpen(MediaToolTab.culls),
          ),
          pill(
            'watermark',
            Icons.branding_watermark_outlined,
            l.watermarkStudio,
            '${l.watermarkLabel} · $markStatus',
            () => onOpen(MediaToolTab.watermark),
          ),
        ],
        pill(
          'languages',
          Icons.translate,
          l.captionLanguages,
          summary,
          () => showCaptionLanguages(context, vm),
        ),
      ],
    );
  }
}
