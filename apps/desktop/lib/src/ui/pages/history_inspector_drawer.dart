import 'dart:io';

import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../state/history_controller.dart';
import '../../state/studio_view_model.dart';
import '../dialogs/retry_dialog.dart';
import '../l10n_helpers.dart';
import '../studio/media_thumbnail_image.dart';
import 'history_lightbox_dialog.dart';

class HistoryInspectorDrawer extends StatelessWidget {
  const HistoryInspectorDrawer({
    super.key,
    required this.viewModel,
    required this.run,
    required this.onClose,
  });
  final StudioViewModel viewModel;
  final PublishRun run;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final h = viewModel.historyController;
    final latest =
        h.latestMetricsByRun[run.id] ?? const <PlatformMetricsSnapshot>[];
    final synced = latest
        .map((m) => m.capturedAt)
        .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
    final target = run.targets[h.activePlatformTab];
    final metric = latest
        .where((m) => m.platform == h.activePlatformTab)
        .firstOrNull;
    final snapshot = h.snapshotFor(run.id);
    final busy = h.refreshingRunIds.contains(run.id);
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final text = context.textTheme;
    final status = historyStatus(l, run);
    return Material(
      color: context.colorScheme.surface,
      elevation: 8,
      clipBehavior: Clip.antiAlias,
      borderRadius: const BorderRadius.horizontal(left: Radius.circular(24)),
      child: FocusScope(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        run.groupTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleLarge,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('history_close'),
                    autofocus: true,
                    tooltip: l.actionClose,
                    onPressed: onClose,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                primary: false,
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          historyDate(l, run.createdAt),
                          style: text.bodySmall,
                        ),
                        status,
                        Text(
                          run.photoCount == 0
                              ? l.historyText
                              : l.historyPhotos(run.photoCount),
                          style: text.bodySmall,
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          key: const Key('history_refresh'),
                          onPressed:
                              busy || !run.targets.values.any(hasPublishedPost)
                              ? null
                              : () => h.refreshStats(run.id),
                          icon: busy
                              ? SizedBox.square(
                                  dimension: 18,
                                  child: FpCircularProgress(
                                    semanticsLabel: l.historyRefresh,
                                  ),
                                )
                              : const Icon(Icons.refresh),
                          label: Text(l.historyRefresh),
                        ),
                        OutlinedButton.icon(
                          key: const Key('history_duplicate'),
                          onPressed: snapshot == null
                              ? null
                              : () => viewModel.duplicateHistoryRunToStudio(
                                  run.id,
                                ),
                          icon: const Icon(Icons.copy_outlined),
                          label: Text(l.historyDuplicate),
                        ),
                        if (run.targets.values.any((t) => t.status.canRetry))
                          OutlinedButton(
                            onPressed: () => retryFailed(
                              context,
                              viewModel,
                              historyRun: run,
                            ),
                            child: Text(l.historyRetry),
                          ),
                      ],
                    ),
                    if (h.inspectorErrorSafe case final error?)
                      _ErrorBanner(message: historyAnalyticsMessage(l, error)),
                    _Overview(history: h, run: run, latest: latest),
                    Text(
                      '${l.historyLastSynced} · ${synced == null ? '—' : historyDate(l, synced)}',
                      style: text.bodySmall?.copyWith(
                        color: context.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    FpSegmentedPill<PlatformKind>(
                      key: const Key('history_tabs'),
                      expand: true,
                      compact: scale > 1.3,
                      selected: h.activePlatformTab,
                      onSelected: h.selectPlatformTab,
                      items: [
                        for (final p in PlatformKind.values)
                          FpSegmentItem(
                            value: p,
                            label: platformLabel(l, p),
                            icon: scale > 1.3 ? null : platformIcon(p),
                            enabled: run.targets.containsKey(p),
                            tooltip: '${platformLabel(l, p)} (${p.index + 1})',
                          ),
                      ],
                    ),
                    if (h.isLoading(run.id))
                      const Center(child: FpCircularProgress())
                    else if (target != null)
                      LayoutBuilder(
                        builder: (context, box) {
                          final post = _SnapshotCard(
                            run: run,
                            target: target,
                            snapshot: snapshot,
                            demo: h.isDemo,
                            private: h.demoPrivateTelegram,
                          );
                          final stats = _PlatformMetrics(
                            target: target,
                            metric: metric,
                          );
                          return box.maxWidth / scale < 600
                              ? Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  spacing: 12,
                                  children: [post, stats],
                                )
                              : Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  spacing: 12,
                                  children: [
                                    Expanded(flex: 6, child: post),
                                    Expanded(flex: 5, child: stats),
                                  ],
                                );
                        },
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({
    required this.history,
    required this.run,
    required this.latest,
  });
  final HistoryController history;
  final PublishRun run;
  final List<PlatformMetricsSnapshot> latest;
  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final format = NumberFormat.decimalPattern(l.localeName);
    final metric = history.activeChartMetric;
    final labels = {
      HistoryChartMetric.views: l.historyViews,
      HistoryChartMetric.likes: l.historyLikes,
      HistoryChartMetric.saves: l.historySaves,
      HistoryChartMetric.interactions: l.historyInteractions,
    };
    String number(int? v) => v == null ? '—' : format.format(v);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final width =
                box.maxWidth * 14 / MediaQuery.textScalerOf(context).scale(14);
            final columns = width >= 640
                ? 4
                : width >= 300
                ? 2
                : 1;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in labels.keys)
                  SizedBox(
                    width: (box.maxWidth + 8) / columns - 8,
                    child: Tooltip(
                      message: labels[m],
                      child: FpMetricTile(
                        key: Key('history_metric_${m.name}'),
                        label: labels[m]!,
                        value: number(historyTotal(latest, m)),
                        selected: m == metric,
                        onTap: () => history.selectChartMetric(m),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        FpSurfaceCard(
          padding: const EdgeInsets.all(8),
          child: FpTrendChart(
            key: ValueKey(metric),
            height: 138,
            semanticsLabel: labels[metric],
            emptyLabel: l.historyEmptyChart,
            points: [
              for (final (date, value) in history.trendFor(run.id, metric))
                FpTrendPoint(
                  label: historyDate(l, date),
                  value: value?.toDouble(),
                  formattedValue: number(value),
                  tooltip:
                      '${labels[metric]} · ${number(value)} · ${historyDate(l, date)}',
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SnapshotCard extends StatelessWidget {
  const _SnapshotCard({
    required this.run,
    required this.target,
    required this.snapshot,
    required this.demo,
    required this.private,
  });
  final PublishRun run;
  final PublishTargetState target;
  final PublishedPostSnapshot? snapshot;
  final bool demo;
  final bool private;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final platform = target.platform;
    final draft = snapshot?.targets[platform];
    final media = snapshot?.media ?? const <PublishedMediaSnapshot>[];
    final cover = historyCover(run, media);
    final frames =
        platform == PlatformKind.pinterest &&
            draft?.pinterestAllPhotos != true &&
            cover != null
        ? [cover]
        : media;
    final url = private && platform == PlatformKind.telegram
        ? target.remoteUrl?.replaceFirst('/finepost_demo/', '/c/1987654321/')
        : target.remoteUrl;
    final legacy = snapshot == null;
    return FpSurfaceCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text(
            legacy
                ? l.historyLegacy
                : hasPublishedPost(target)
                ? l.historySnapshot
                : l.historyAttempt,
            style: context.textTheme.titleSmall,
          ),
          if (historyDestination(l, target, draft) case final destination?)
            Text(destination, style: context.textTheme.labelLarge),
          if (legacy)
            Text(
              run.photoCount == 0
                  ? l.groupTooltipTextOnly(run.groupTitle)
                  : l.groupTooltip(run.groupTitle, run.photoCount),
            ),
          if (frames.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              primary: false,
              child: Row(
                spacing: 6,
                children: [
                  for (final (index, frame) in frames.indexed)
                    SizedBox(
                      width: 82,
                      height: 66,
                      child: FpSelectableTile(
                        key: Key('history_frame_$index'),
                        padding: const EdgeInsets.all(2),
                        semanticLabel: l.previewPhotoTooltip(index + 1),
                        tooltip: frame.fileName,
                        onTap: () => showGeneralDialog<void>(
                          context: context,
                          barrierDismissible: true,
                          barrierLabel: l.actionClose,
                          barrierColor: context.colorScheme.scrim.withValues(
                            alpha: 0.44,
                          ),
                          transitionDuration:
                              MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : AppMotion.fast,
                          transitionBuilder: (context, animation, _, child) {
                            if (MediaQuery.disableAnimationsOf(context)) {
                              return child;
                            }
                            final curved = animation.drive(
                              CurveTween(curve: AppMotion.standard),
                            );
                            return FadeTransition(
                              opacity: curved,
                              child: ScaleTransition(
                                scale: Tween(
                                  begin: 0.96,
                                  end: 1.0,
                                ).animate(curved),
                                child: child,
                              ),
                            );
                          },
                          pageBuilder: (_, _, _) => HistoryLightboxDialog(
                            frames: frames,
                            index: index,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: AppRadii.mdBorder,
                          child: MediaThumbnailImage(
                            media: historyPhoto(frame),
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          if (draft != null) ...[
            if (draft.title.isNotEmpty)
              SelectableText(draft.title, style: context.textTheme.titleMedium),
            if (draft.boardName != null || draft.boardId != null)
              SelectableText(
                [
                  l.pinBoardSemantics,
                  ?draft.boardName,
                  ?draft.boardId,
                ].join(' · '),
              ),
            if (draft.caption.isNotEmpty) SelectableText(draft.caption),
            if (draft.hashtags.isNotEmpty)
              SelectableText(
                draft.hashtags
                    .map((tag) => tag.startsWith('#') ? tag : '#$tag')
                    .join(' '),
                style: context.textTheme.bodyMedium?.copyWith(
                  color: context.colorScheme.primary,
                ),
              ),
          ],
          if (platform == PlatformKind.telegram)
            Align(
              alignment: Alignment.centerLeft,
              child: FpStatusBadge(
                label:
                    '${l.historyOriginals} · ${_delivery(context, target.commentStatus)}',
                tone: switch (target.commentStatus) {
                  CommentDeliveryStatus.failed => FpStatusTone.error,
                  CommentDeliveryStatus.delivered => FpStatusTone.ok,
                  _ => FpStatusTone.neutral,
                },
              ),
            ),
          if (target.effectiveRemotePostIds.isNotEmpty)
            SelectableText(
              '${l.historyRemote} · ${target.effectiveRemotePostIds.join(', ')}',
              style: context.textTheme.bodySmall,
            ),
          if (url != null && url.isNotEmpty) ...[
            SelectableText(url, style: context.textTheme.bodySmall),
            Wrap(
              spacing: 6,
              children: [
                TextButton.icon(
                  icon: const Icon(Icons.link),
                  label: Text(l.historyCopy),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: url));
                    if (context.mounted) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text(l.historyCopied)));
                    }
                  },
                ),
                if (!demo && _allowedLink(url, platform))
                  IconButton(
                    tooltip: l.historyOpen,
                    icon: const Icon(Icons.open_in_new),
                    onPressed: () => _openLink(context, url),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  bool _allowedLink(String url, PlatformKind platform) {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return false;
    }
    final host = switch (platform) {
      PlatformKind.telegram => 't.me',
      PlatformKind.instagram => 'instagram.com',
      PlatformKind.pinterest => 'pinterest.com',
    };
    return uri.host == host || uri.host == 'www.$host';
  }

  Future<void> _openLink(BuildContext context, String url) async {
    try {
      final command = Platform.isWindows
          ? 'rundll32.exe'
          : Platform.isMacOS
          ? 'open'
          : 'xdg-open';
      final result = await Process.run(command, [
        if (Platform.isWindows) 'url.dll,FileProtocolHandler',
        url,
      ]).timeout(const Duration(seconds: 8));
      if (result.exitCode == 0) return;
    } catch (_) {}
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.historyLinkError)));
    }
  }
}

String _delivery(BuildContext context, CommentDeliveryStatus status) =>
    switch (status) {
      CommentDeliveryStatus.delivered => context.l10n.historyDelivered,
      CommentDeliveryStatus.failed => context.l10n.statusFailed,
      CommentDeliveryStatus.notApplicable => context.l10n.previewOffBadge,
      CommentDeliveryStatus.pending => context.l10n.historyPending,
    };

class _PlatformMetrics extends StatelessWidget {
  const _PlatformMetrics({required this.target, required this.metric});
  final PublishTargetState target;
  final PlatformMetricsSnapshot? metric;
  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = metric;
    final format = NumberFormat.decimalPattern(l.localeName);
    final availability = target.isSandboxTier
        ? MetricAvailability.sandbox
        : m?.availability;
    final rows = switch (target.platform) {
      PlatformKind.telegram => {
        l.historyPostViews: m?.views,
        l.historySubscribers: m?.subscribers,
      },
      PlatformKind.instagram => {
        l.historyViews: m?.views,
        l.historyReach: m?.reach,
        l.historyLikes: m?.likes,
        l.historyComments: m?.comments,
        l.historySaves: m?.saves,
        l.historyShares: m?.shares,
      },
      PlatformKind.pinterest => {
        l.historyImpressions: m?.views,
        l.historySaves: m?.saves,
        l.historyClicks: m?.clicks,
        l.historyOutbound: m?.outboundClicks,
      },
    };
    final isTg = target.platform == PlatformKind.telegram;
    final error = [
      if (target.status.canRetry) ...[
        ?target.errorCode,
        ?publishErrorMessage(l, target.errorCode) ?? target.errorMessageSafe,
      ],
      if (availability == MetricAvailability.failed)
        historyAnalyticsMessage(
          l,
          m?.errorCode ?? m?.noteSafe ?? 'analytics_refresh_failed',
        ),
    ].join(' · ');
    final warning = switch (availability) {
      MetricAvailability.sandbox => l.historySandbox,

      MetricAvailability.unsupported =>
        isTg &&
                (m?.noteSafe == null ||
                    m?.noteSafe == 'tg_private_views_unavailable')
            ? l.historyNoViews
            : l.historyUnsupported,
      _ => null,
    };
    return FpSurfaceCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text(
            l.historyMetrics(platformLabel(l, target.platform)),
            style: context.textTheme.titleSmall,
          ),
          if (target.status.canRetry ||
              availability == MetricAvailability.failed)
            _ErrorBanner(message: error.isEmpty ? l.statusFailed : error),
          if (availability == MetricAvailability.permissionDenied)
            Text(l.historyPermission, style: context.textTheme.bodySmall)
          else if (warning != null)
            Align(
              alignment: Alignment.centerLeft,
              child: Tooltip(
                message: warning,
                child: FpStatusBadge(
                  label: warning,
                  tone: FpStatusTone.warning,
                ),
              ),
            ),
          if (hasPublishedPost(target) &&
              (availability == null ||
                  availability == MetricAvailability.notSynced))
            Text(l.historyNotSynced),
          for (final row in rows.entries)
            Row(
              children: [
                Expanded(
                  child: Text(row.key, style: context.textTheme.bodyMedium),
                ),
                Flexible(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      row.value == null ? '—' : format.format(row.value),
                      style: context.textTheme.titleSmall,
                    ),
                  ),
                ),
              ],
            ),
          if (isTg)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              children: [
                Text(l.historyOriginals),
                Text(_delivery(context, target.commentStatus)),
              ],
            ),
          if (availability != MetricAvailability.failed)
            for (final code in {?m?.noteSafe, ?m?.errorCode})
              if (historyAnalyticsMessage(l, code) != warning)
                Text(
                  historyAnalyticsMessage(l, code),
                  style: context.textTheme.bodySmall,
                ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});
  final String message;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: context.colorScheme.errorContainer,
        borderRadius: AppRadii.mdBorder,
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          SecretSanitizer.redact(message),
          style: context.textTheme.bodyMedium?.copyWith(
            color: context.colorScheme.onErrorContainer,
          ),
        ),
      ),
    ),
  );
}
