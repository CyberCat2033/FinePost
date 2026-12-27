import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';

import '../../state/studio_view_model.dart';
import '../l10n_helpers.dart';
import 'media_thumbnail_image.dart';
import 'media_tool_controls.dart';

enum MediaToolTab { culls, watermark }

// A modal route traps focus and handles Escape without changing shell bindings.
// Limit its painted surface to the editor so the live proof remains visible.
Future<void> showMediaTools(
  BuildContext editor,
  StudioViewModel vm,
  MediaToolTab tab,
) => showStudioDrawer(editor, MediaToolsDrawer(viewModel: vm, initialTab: tab));

Future<void> showStudioDrawer(
  BuildContext editor,
  Widget drawer, {
  double? rightPanelWidth,
}) async {
  final box = rightPanelWidth == null
      ? editor.findRenderObject()! as RenderBox
      : null;
  final duration = AppMotion.duration(editor, AppMotion.medium);
  await showGeneralDialog<void>(
    context: editor,
    barrierDismissible: true,
    barrierLabel: editor.l10n.actionClose,
    barrierColor: editor.colorScheme.scrim.withValues(alpha: 0.08),
    transitionDuration: duration,
    pageBuilder: (context, animation, _) => LayoutBuilder(
      builder: (context, constraints) {
        if (box != null && !box.attached) return const SizedBox.shrink();
        final viewport = Offset.zero & constraints.biggest;
        final rect = box == null
            ? Rect.fromLTRB(
                (viewport.width - rightPanelWidth!).clamp(0, viewport.width),
                0,
                viewport.width,
                viewport.height,
              )
            : (box.localToGlobal(Offset.zero) & box.size).intersect(viewport);
        return Stack(
          children: [
            Positioned.fromRect(
              rect: rect,
              child: ClipRect(
                child: SlideTransition(
                  position: Tween(begin: const Offset(1, 0), end: Offset.zero)
                      .chain(CurveTween(curve: AppMotion.emphasized))
                      .animate(animation),
                  child: drawer,
                ),
              ),
            ),
          ],
        );
      },
    ),
    transitionBuilder: (_, _, _, child) => child,
  );
}

class MediaToolsDrawer extends StatefulWidget {
  const MediaToolsDrawer({
    super.key,
    required this.viewModel,
    required this.initialTab,
  });
  final StudioViewModel viewModel;
  final MediaToolTab initialTab;

  @override
  State<MediaToolsDrawer> createState() => _MediaToolsDrawerState();
}

class _MediaToolsDrawerState extends State<MediaToolsDrawer> {
  late MediaToolTab tab = widget.initialTab;

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    final l = context.l10n;
    return Material(
      color: context.colorScheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      borderRadius: AppRadii.mdBorder,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l.mediaTools,
                    style: context.textTheme.titleMedium,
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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final t in MediaToolTab.values)
                  ChoiceChip(
                    key: Key('media_tab_${t.name}'),
                    clipBehavior: Clip.antiAlias,
                    selected: tab == t,
                    onSelected: (_) => setState(() => tab = t),
                    label: Text(
                      t == MediaToolTab.culls
                          ? l.reviewCulls
                          : l.watermarkStudio,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const Divider(height: 1),
          Expanded(
            child: SingleChildScrollView(
              key: ValueKey(tab),
              padding: const EdgeInsets.all(16),
              child: ListenableBuilder(
                listenable: vm,
                builder: (context, _) {
                  final group = vm.activeGroup;
                  return tab == MediaToolTab.culls
                      ? _ReviewCulls(viewModel: vm)
                      : Column(
                          spacing: 12,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SwitchListTile(
                              key: const Key('use_default_watermark'),
                              contentPadding: EdgeInsets.zero,
                              title: Text(l.useSettingsDefault),
                              subtitle: Text(l.watermarkInherit),
                              value: group.watermarkOverride == null,
                              onChanged: vm.setUseGlobalDefault,
                            ),
                            WatermarkControls(
                              key: ValueKey(group.id),
                              config: vm.effectiveWatermarkFor(group),
                              onChanged: vm.setWatermarkOverride,
                            ),
                          ],
                        );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReviewCulls extends StatelessWidget {
  const _ReviewCulls({required this.viewModel});
  final StudioViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final vm = viewModel;
    final analysis = vm.cullAnalysis;
    final photos = vm.orderedPhotosOf(vm.activeGroup);
    final kept = activeMediaItems(photos);
    final clustered = analysis.clusters.expand((c) => c.mediaIds).toSet();
    final singles = kept.where((p) => !clustered.contains(p.id));
    final blurry = singles.where((p) => analysis.blurryIds.contains(p.id));
    final other = singles.where((p) => !analysis.blurryIds.contains(p.id));
    final excluded = photos.where((p) => p.isCulled);

    Widget heading(String text) =>
        Text(text, style: context.textTheme.titleSmall);
    Widget frame(MediaItem photo, [String? badge]) {
      final score = photo.sharpnessScore;
      return FpSurfaceCard(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 4,
          children: [
            Row(
              spacing: 10,
              children: [
                ClipRRect(
                  borderRadius: AppRadii.smBorder,
                  child: SizedBox(
                    width: 82,
                    height: 62,
                    child: Opacity(
                      opacity: photo.isCulled ? 0.45 : 1,
                      child: MediaThumbnailImage(
                        media: photo,
                        fit: BoxFit.cover,
                        cacheWidth: 200,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        photo.fileName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.labelLarge,
                      ),
                      if (score != null)
                        Text(
                          '${l.sharpnessLabel} · ${score.round()}/100',
                          style: context.textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
              ],
            ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: [
                if (badge != null)
                  Text(
                    badge,
                    style: context.textTheme.labelLarge?.copyWith(
                      color: context.colorScheme.primary,
                    ),
                  ),
                if (analysis.blurryIds.contains(photo.id))
                  Text(l.cullBlur, style: context.textTheme.labelMedium),
                FilledButton.tonal(
                  key: Key('cull_${photo.id}'),
                  onPressed: () => vm.toggleMediaCulled(photo.id),
                  child: Text(photo.isCulled ? l.keepAction : l.cullAction),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Column(
      spacing: 10,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(l.cullKept(kept.length, photos.length)),
        if (kept.isEmpty)
          Text(
            l.allCulled,
            style: context.textTheme.bodyMedium?.copyWith(
              color: context.colorScheme.error,
            ),
          ),
        Text(l.cullSafety, style: context.textTheme.bodySmall),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            FilledButton(
              key: const Key('apply_culls'),
              onPressed: analysis.recommendations.isEmpty
                  ? null
                  : vm.applyRecommendedCulls,
              child: Text(l.cullApply),
            ),
            OutlinedButton(
              key: const Key('restore_culls'),
              onPressed: excluded.isEmpty ? null : vm.restoreAllCulled,
              child: Text(l.cullRestore),
            ),
          ],
        ),
        CullingThresholds(viewModel: vm),
        if (blurry.isNotEmpty) heading(l.cullBlur),
        for (final photo in blurry) frame(photo),
        for (final (i, cluster) in analysis.clusters.indexed) ...[
          heading(l.cullBurst(i + 1)),
          for (final id in cluster.mediaIds)
            frame(
              vm.mediaById(id)!,
              id == cluster.bestMediaId ? l.cullBest : l.cullDuplicate,
            ),
        ],
        if (excluded.isNotEmpty) heading(l.culledBadge),
        for (final photo in excluded)
          frame(photo, switch (photo.cullReason) {
            CullReason.blurry => l.cullBlur,
            CullReason.burstDuplicate => l.cullDuplicate,
            _ => l.culledBadge,
          }),
        if (other.isNotEmpty) heading(l.cullOther),
        for (final photo in other) frame(photo),
      ],
    );
  }
}
