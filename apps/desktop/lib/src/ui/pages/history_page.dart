import 'dart:math' as math;

import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../state/history_controller.dart';
import '../../state/studio_view_model.dart';
import '../l10n_helpers.dart';
import '../studio/media_thumbnail_image.dart';
import 'history_inspector_drawer.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, required this.viewModel});
  final StudioViewModel viewModel;
  @override
  State<HistoryPage> createState() => HistoryPageState();
}

class HistoryPageState extends State<HistoryPage> {
  HistoryController get history => widget.viewModel.historyController;
  final _grid = FocusNode(skipTraversal: true);
  final _search = FocusNode();
  late final _query = TextEditingController(text: history.searchQuery);
  final _scroll = ScrollController();
  final _controls = GlobalKey();
  int _columns = 1;
  double _stride = 0;

  @override
  void dispose() {
    _grid.dispose();
    _search.dispose();
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _top() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _close() {
    history.closeDrawer();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _grid.requestFocus();
    });
  }

  String? get _visibleId {
    final visible = history.filteredRuns;
    return visible.any((r) => r.id == history.selectedRunId)
        ? history.selectedRunId
        : visible.firstOrNull?.id;
  }

  void _openResult() {
    final id = _visibleId;
    if (id != null) history.openDrawer(id);
  }

  void _focusResults(bool fromBottom) {
    final runs = history.filteredRuns;
    if (runs.isEmpty) return;
    history.selectRun(fromBottom ? runs.last.id : runs.first.id);
    _grid.requestFocus();
    _scroll.jumpTo(fromBottom ? _scroll.position.maxScrollExtent : 0);
  }

  bool handleKey(
    LogicalKeyboardKey key, {
    required bool repeat,
    required bool shellFocused,
  }) {
    if (key == LogicalKeyboardKey.escape) {
      if (history.isDrawerOpen) {
        _close();
      } else if (_search.hasFocus || _query.text.isNotEmpty) {
        _query.clear();
        history.setSearchQuery('');
        _grid.requestFocus();
      } else {
        return false;
      }
      return true;
    }
    if (_search.hasFocus) return false;
    if (key == LogicalKeyboardKey.slash && !repeat) {
      if (history.isDrawerOpen) history.closeDrawer();
      _top();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _search.requestFocus();
        _query.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _query.text.length,
        );
      });
      WidgetsBinding.instance.ensureVisualUpdate();
      return true;
    }
    final id = _visibleId;
    if (id == null) return false;
    if (!repeat) {
      final platform = switch (key) {
        LogicalKeyboardKey.digit1 ||
        LogicalKeyboardKey.numpad1 => PlatformKind.telegram,
        LogicalKeyboardKey.digit2 ||
        LogicalKeyboardKey.numpad2 => PlatformKind.instagram,
        LogicalKeyboardKey.digit3 ||
        LogicalKeyboardKey.numpad3 => PlatformKind.pinterest,
        _ => null,
      };
      if (platform != null) {
        if (!history.isDrawerOpen) history.openDrawer(id);
        history.selectPlatformTab(platform);
        return true;
      }
      if (key == LogicalKeyboardKey.keyR) {
        if (!history.isDrawerOpen) history.openDrawer(id);
        history.refreshStats(id);
        return true;
      }
    }
    if (history.isDrawerOpen &&
        key != LogicalKeyboardKey.keyJ &&
        key != LogicalKeyboardKey.keyK) {
      return false;
    }
    final delta = switch (key) {
      LogicalKeyboardKey.keyJ ||
      LogicalKeyboardKey.arrowDown ||
      LogicalKeyboardKey.arrowRight => 1,
      LogicalKeyboardKey.keyK ||
      LogicalKeyboardKey.arrowUp ||
      LogicalKeyboardKey.arrowLeft => -1,
      _ => 0,
    };
    if (delta != 0) {
      history.moveSelection(delta);
      if (!history.isDrawerOpen) _grid.requestFocus();
      final index = history.filteredRuns.indexWhere(
        (r) => r.id == history.selectedRunId,
      );
      final pos = _scroll.position;
      final top =
          (_controls.currentContext?.size?.height ?? 0) +
          (index ~/ _columns) * _stride;
      final bottom = top + _stride;
      if (top < pos.pixels || bottom > pos.pixels + pos.viewportDimension) {
        final offset = top < pos.pixels || _stride >= pos.viewportDimension
            ? top
            : bottom - pos.viewportDimension;
        _scroll.jumpTo(offset.clamp(0, pos.maxScrollExtent));
      }
      return true;
    }
    if ((key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter) &&
        !repeat &&
        (_grid.hasPrimaryFocus ||
            shellFocused ||
            FocusManager.instance.primaryFocus?.context
                    ?.findAncestorWidgetOfExactType<_ArchiveCard>() !=
                null)) {
      history.openDrawer(id);
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: history,
    builder: (context, _) {
      final l = context.l10n;
      final runs = history.filteredRuns;
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final run = history.selectedRun;
      final open = history.isDrawerOpen && run != null;
      return LayoutBuilder(
        builder: (context, box) {
          _columns = scale >= 1.8 || box.maxWidth < 640
              ? 1
              : box.maxWidth < 1120
              ? 2
              : box.maxWidth < 1450
              ? 3
              : 4;
          const gap = 14.0;
          final width = (box.maxWidth - 40 - (_columns - 1) * gap) / _columns;
          final destinationRows = runs.fold<int>(
            0,
            (maxRows, run) => math.max(
              maxRows,
              run.targets.values
                  .where(
                    (t) =>
                        historyDestination(
                          context.l10n,
                          t,
                          history.snapshotFor(run.id)?.targets[t.platform],
                        ) !=
                        null,
                  )
                  .length,
            ),
          );
          final height =
              width * 2 / 3 + 58 + (62 + 18 * destinationRows) * scale;
          _stride = height + gap;
          return Stack(
            fit: StackFit.expand,
            children: [
              ExcludeFocus(
                excluding: open,
                child: ExcludeSemantics(
                  excluding: open,
                  child: Focus(
                    focusNode: _grid,
                    autofocus: true,
                    child: CustomScrollView(
                      key: const Key('history_list'),
                      controller: _scroll,
                      slivers: [
                        SliverToBoxAdapter(
                          child: Padding(
                            key: _controls,
                            padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
                            child: _bar(context, runs.length),
                          ),
                        ),
                        if (runs.isEmpty)
                          SliverToBoxAdapter(
                            child: Column(
                              children: [
                                Text(
                                  l.historyEmpty,
                                  style: context.textTheme.titleMedium,
                                ),
                                TextButton(
                                  onPressed: () {
                                    _query.clear();
                                    history.clearFilters();
                                    _top();
                                  },
                                  child: Text(l.historyClear),
                                ),
                              ],
                            ),
                          ),
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                          sliver: SliverGrid.builder(
                            key: const Key('history_grid'),
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: _columns,
                                  mainAxisExtent: height,
                                  crossAxisSpacing: gap,
                                  mainAxisSpacing: gap,
                                ),
                            itemCount: runs.length,
                            itemBuilder: (context, index) => _ArchiveCard(
                              key: ValueKey('history_card_${runs[index].id}'),
                              run: runs[index],
                              history: history,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (open)
                ModalBarrier(
                  color: context.colorScheme.scrim.withValues(alpha: 0.44),
                  semanticsLabel: l.actionClose,
                  onDismiss: _close,
                ),
              Align(
                alignment: Alignment.centerRight,
                child: AnimatedSwitcher(
                  duration: AppMotion.duration(context, AppMotion.medium),
                  switchInCurve: AppMotion.emphasized,
                  switchOutCurve: AppMotion.emphasized,
                  transitionBuilder: (child, animation) => SlideTransition(
                    position: Tween(
                      begin: const Offset(1, 0),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                  child: open
                      ? SizedBox(
                          width: math.min(740, box.maxWidth * 0.92),
                          height: box.maxHeight,
                          child: HistoryInspectorDrawer(
                            viewModel: widget.viewModel,
                            run: run,
                            onClose: _close,
                          ),
                        )
                      : null,
                ),
              ),
            ],
          );
        },
      );
    },
  );

  Widget _bar(BuildContext context, int count) {
    final l = context.l10n;
    Widget chip(
      String key,
      String label,
      bool selected,
      VoidCallback onSelect,
    ) => ChoiceChip(
      key: Key(key),
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      onSelected: (_) {
        onSelect();
        _top();
      },
    );
    return Wrap(
      spacing: 14,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(l.historyPosts, style: context.textTheme.titleLarge),
            ),
            const SizedBox(width: 8),
            FpStatusBadge(label: '$count', showDot: false),
          ],
        ),
        SizedBox(
          width: 250,
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.enter): _openResult,
              const SingleActivator(LogicalKeyboardKey.numpadEnter):
                  _openResult,
              const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                  _focusResults(false),
              const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                  _focusResults(true),
            },
            child: TextField(
              key: const Key('history_search'),
              onSubmitted: (_) => _openResult(),
              focusNode: _search,
              controller: _query,
              decoration: InputDecoration(
                isDense: true,
                hintText: l.historySearch,
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: l.historyClear,
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _query.clear();
                          history.setSearchQuery('');
                          _top();
                        },
                      ),
                border: const OutlineInputBorder(
                  borderRadius: AppRadii.pillBorder,
                ),
              ),
              onChanged: (q) {
                history.setSearchQuery(q);
                _top();
              },
            ),
          ),
        ),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final filter in HistoryStatusFilter.values)
              chip(
                'history_status_${filter.name}',
                switch (filter) {
                  HistoryStatusFilter.all => l.historyAll,
                  HistoryStatusFilter.published => l.statusPublished,
                  HistoryStatusFilter.issues => l.historyIssues,
                },
                history.statusFilter == filter,
                () => history.setStatusFilter(filter),
              ),
          ],
        ),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            chip(
              'history_platform_all',
              l.historyAll,
              history.platformFilter == null,
              () => history.setPlatformFilter(null),
            ),
            for (final p in PlatformKind.values)
              chip(
                'history_platform_${p.name}',
                platformLabel(l, p),
                history.platformFilter == p,
                () => history.setPlatformFilter(
                  history.platformFilter == p ? null : p,
                ),
              ),
          ],
        ),
        if (history.isDemo)
          FilterChip(
            key: const Key('history_demo_private'),
            avatar: Icon(platformIcon(PlatformKind.telegram), size: 16),
            showCheckmark: false,
            visualDensity: VisualDensity.compact,
            selected: history.demoPrivateTelegram,
            label: Text(
              history.demoPrivateTelegram ? l.historyPrivate : l.historyPublic,
            ),
            onSelected: history.setDemoPrivateTelegram,
          ),
      ],
    );
  }
}

class _ArchiveCard extends StatefulWidget {
  const _ArchiveCard({super.key, required this.run, required this.history});
  final PublishRun run;
  final HistoryController history;

  @override
  State<_ArchiveCard> createState() => _ArchiveCardState();
}

class _ArchiveCardState extends State<_ArchiveCard> {
  @override
  void initState() {
    super.initState();
    if (widget.run.photoCount > 0) widget.history.loadSnapshot(widget.run.id);
  }

  @override
  Widget build(BuildContext context) {
    final history = widget.history;
    final run = widget.run;
    final l = context.l10n;
    final scheme = context.colorScheme;
    final text = context.textTheme;
    final metrics = history.latestMetricsByRun[run.id] ?? const [];
    final views = historyTotal(metrics, HistoryChartMetric.views);
    final exposure = views == null
        ? '—'
        : l.historyExposure(
            (NumberFormat.compact(
              locale: l.localeName,
            )..maximumFractionDigits = 1).format(views),
          );
    final date = historyDate(l, run.createdAt);
    final count = historyMediaLabel(l, run, history.snapshotFor(run.id));
    final selected = history.selectedRunId == run.id;
    final status = historyStatus(l, run);
    final destinations = [
      for (final t in run.targets.values)
        ?historyDestination(
          l,
          t,
          history.snapshotFor(run.id)?.targets[t.platform],
        ),
    ];
    return MouseRegion(
      onHover: (e) {
        if (e.delta != Offset.zero) history.selectRun(run.id);
      },
      child: FpSurfaceCard(
        borderColor: selected ? scheme.primary : null,
        child: FpSelectableTile(
          selected: selected,
          padding: const EdgeInsets.all(2),
          semanticLabel: [
            run.groupTitle,
            count,
            date,
            status.label,
            for (final p in run.targets.keys) platformLabel(l, p),
            ...destinations,
            exposure,
          ].join(' · '),
          onFocusChanged: (focus) {
            if (focus) history.selectRun(run.id);
          },
          onTap: () => history.openDrawer(run.id),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 1.5,
                child: ClipRRect(
                  borderRadius: AppRadii.mdBorder,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (run.photoCount > 0)
                        MediaThumbnailImage(
                          media: MediaItem(
                            id: run.id,
                            sourcePath: '',
                            fileName: '',
                            thumbnailPath: run.coverPreviewPath,
                            artAssetPath: run.coverArtAssetPath,
                          ),
                          fit: BoxFit.cover,
                          cacheWidth: 600,
                        )
                      else
                        ColoredBox(
                          color: scheme.tertiaryContainer,
                          child: Center(
                            child: Text(
                              l.historyTextSample,
                              style: text.displayLarge?.copyWith(
                                color: scheme.onTertiaryContainer,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        top: 10,
                        left: 10,
                        right: 10,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: FpStatusBadge(
                                label: count,
                                showDot: false,
                              ),
                            ),
                            Flexible(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: scheme.surface,
                                  borderRadius: AppRadii.pillBorder,
                                ),
                                child: status,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Text(
                        run.groupTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        date,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      if (destinations.isNotEmpty)
                        Column(
                          key: Key('history_destinations_${run.id}'),
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final destination in destinations)
                              Tooltip(
                                message: destination,
                                child: Text(
                                  destination,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: text.bodySmall,
                                ),
                              ),
                          ],
                        ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            flex: 6,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (final t in run.targets.values)
                                  Flexible(
                                    child: Padding(
                                      padding: const EdgeInsets.only(right: 4),
                                      child: Tooltip(
                                        message: t.isSandboxTier
                                            ? l.historySandbox
                                            : platformLabel(l, t.platform),
                                        child: FpStatusBadge(
                                          showDot: false,
                                          label: t.isSandboxTier
                                              ? l.historySandbox
                                              : switch (t.platform) {
                                                  PlatformKind.telegram =>
                                                    l.historyTargetTg,
                                                  PlatformKind.instagram =>
                                                    l.historyTargetIg,
                                                  PlatformKind.pinterest =>
                                                    l.historyPin,
                                                },
                                          tone: t.status.canRetry
                                              ? FpStatusTone.error
                                              : t.isSandboxTier ||
                                                    metrics.any(
                                                      (m) =>
                                                          m.platform ==
                                                              t.platform &&
                                                          m.availability ==
                                                              MetricAvailability
                                                                  .sandbox,
                                                    )
                                              ? FpStatusTone.warning
                                              : hasPublishedPost(t)
                                              ? FpStatusTone.ok
                                              : FpStatusTone.neutral,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Flexible(
                            flex: 5,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: FpStatusBadge(
                                label: exposure,
                                icon: Icons.visibility_outlined,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
