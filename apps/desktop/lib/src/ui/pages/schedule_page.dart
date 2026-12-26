import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../state/history_controller.dart';
import '../../state/schedule_controller.dart';
import '../../state/studio_view_model.dart';
import '../dialogs/schedule_post_dialog.dart';
import '../l10n_helpers.dart';
import '../studio/media_thumbnail_image.dart';
import 'history_lightbox_dialog.dart';

enum _Filter { all, scheduled, missed, history }

class SchedulePage extends StatefulWidget {
  const SchedulePage({super.key, required this.viewModel});
  final StudioViewModel viewModel;

  @override
  State<SchedulePage> createState() => SchedulePageState();
}

class SchedulePageState extends State<SchedulePage> {
  ScheduleController get _controller => widget.viewModel.scheduleController;
  DateTime? _day;
  _Filter _filter = _Filter.all;
  String? _selected;
  final _cursor = GlobalKey();
  final _agendaFocus = FocusNode(skipTraversal: true);

  @override
  void dispose() {
    _agendaFocus.dispose();
    super.dispose();
  }

  void _applyFilter(VoidCallback update) {
    setState(() {
      _selected = null;
      update();
    });
    _agendaFocus.requestFocus();
  }

  List<ScheduledPost> get _visible {
    final posts = _controller.posts;
    final days = _day == null
        ? posts
        : SchedulePlanner.forLocalDay(posts, _day!);
    return days
        .where(
          (p) => switch (_filter) {
            _Filter.all => true,
            _Filter.scheduled =>
              p.status == ScheduledPostStatus.scheduled ||
                  p.status == ScheduledPostStatus.running,
            _Filter.missed => p.status == ScheduledPostStatus.missed,
            _Filter.history => p.isTerminal,
          },
        )
        .toList();
  }

  bool handleKey(LogicalKeyboardKey key, {required bool shellFocused}) {
    if (key == LogicalKeyboardKey.escape) {
      setState(() {
        _filter = _Filter.all;
        _day = null;
      });
      return true;
    }
    final delta = switch (key) {
      LogicalKeyboardKey.keyJ || LogicalKeyboardKey.arrowDown => 1,
      LogicalKeyboardKey.keyK || LogicalKeyboardKey.arrowUp => -1,
      _ => 0,
    };
    final enter =
        (shellFocused || _agendaFocus.hasPrimaryFocus) &&
        (key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter);
    if (!enter && delta == 0) return false;
    final posts = _visible;
    if (posts.isEmpty) return false;
    final index = posts.indexWhere((p) => p.id == _selected);
    final current = index < 0 ? 0 : index;
    if (enter) {
      _open(posts[current]);
    } else {
      setState(
        () =>
            _selected = posts[(current + delta).clamp(0, posts.length - 1)].id,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _cursor.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            alignment: 0.3,
            duration: AppMotion.duration(ctx, AppMotion.fast),
            curve: AppMotion.standard,
          );
        }
      });
    }
    return true;
  }

  void _open(ScheduledPost post) {
    if (post.canSchedule) {
      showSchedulePostDialog(context, _controller, post: post);
    } else if (post.lastRunId case final id?) {
      widget.viewModel.setNavigationPage(AppSection.history);
      widget.viewModel.historyController
        ..clearFilters()
        ..openDrawer(id);
    }
  }

  Future<void> _act(Future<void> Function() action) async {
    try {
      await action();
    } on ScheduleError catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(scheduleErrorText(context, error))),
        );
      }
    }
  }

  Widget _actions(ScheduledPost p, {bool banner = false}) {
    final l = context.l10n;
    final enabled = !_controller.busy(p.id);
    final style = banner
        ? TextButton.styleFrom(
            foregroundColor: context.colorScheme.onErrorContainer,
          )
        : null;
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (p.canSchedule) ...[
          FilledButton.tonalIcon(
            onPressed: enabled
                ? () => _act(() => _controller.publishNow(p.id))
                : null,
            icon: const Icon(Icons.send_outlined, size: 18),
            label: Text(l.scheduleNow),
          ),
          TextButton(
            style: style,
            onPressed: enabled ? () => _open(p) : null,
            child: Text(l.scheduleReschedule),
          ),
          TextButton(
            style: style,
            onPressed: enabled
                ? () => _act(() => _controller.cancel(p.id))
                : null,
            child: Text(l.actionCancel),
          ),
        ],
        if (p.lastRunId != null)
          TextButton.icon(
            onPressed: () => _open(p),
            icon: const Icon(Icons.history),
            label: Text(l.scheduleOpenHistory),
          ),
        if (p.isTerminal)
          TextButton(
            onPressed: enabled
                ? () => _act(() => _controller.delete(p.id))
                : null,
            child: Text(l.actionConfirmDelete),
          ),
      ],
    );
  }

  String _title(ScheduledPost p) => p.title.trim().isNotEmpty
      ? p.title
      : p.snapshot.targets[PlatformKind.telegram]?.caption ??
            context.l10n.historyText;

  String _time(ScheduledPost p) {
    final local = p.scheduledAtUtc.toLocal();
    return '${TimeOfDay.fromDateTime(local).format(context)} · ${local.timeZoneName}';
  }

  Widget _banner(List<ScheduledPost> missed) {
    final scheme = context.colorScheme;
    final text = context.textTheme;
    final strings = MaterialLocalizations.of(context);
    return Semantics(
      liveRegion: true,
      container: true,
      child: Card.filled(
        key: const Key('schedule_missed_banner'),
        margin: const EdgeInsets.only(bottom: 16),
        color: scheme.errorContainer,
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.notification_important_outlined,
                    color: scheme.onErrorContainer,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${context.l10n.scheduleMissed} · ${missed.length}',
                      style: text.titleMedium?.copyWith(
                        color: scheme.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                context.l10n.scheduleReview,
                style: text.bodyMedium?.copyWith(
                  color: scheme.onErrorContainer,
                ),
              ),
              for (final p in missed)
                Wrap(
                  spacing: 16,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${strings.formatMediumDate(p.scheduledAtUtc.toLocal())} · ${_time(p)}   ${_title(p)}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall?.copyWith(
                        color: scheme.onErrorContainer,
                      ),
                    ),
                    ScheduleRoutes(p.snapshot.targets.values),
                    _actions(p, banner: true),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _calendar() {
    final l = context.l10n;
    final strings = MaterialLocalizations.of(context);
    final counts = <DateTime, ({int scheduled, int missed})>{};
    for (final p in _controller.posts.where((p) => p.canSchedule)) {
      final day = DateUtils.dateOnly(p.scheduledAtUtc.toLocal());
      final before = counts[day] ?? (scheduled: 0, missed: 0);
      counts[day] = (
        scheduled:
            before.scheduled +
            (p.status == ScheduledPostStatus.scheduled ? 1 : 0),
        missed:
            before.missed + (p.status == ScheduledPostStatus.missed ? 1 : 0),
      );
    }
    return Card.filled(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      color: context.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            FpMiniCalendar(
              today: _controller.now().toLocal(),
              selectedDate: _day ?? _controller.now().toLocal(),
              weekdayLabels: [
                for (var i = 1; i <= 7; i++) strings.narrowWeekdays[i % 7],
              ],
              countsForDay: (day) => counts[day] ?? (scheduled: 0, missed: 0),
              dayLabelBuilder: (day, scheduled, missed) =>
                  '${strings.formatFullDate(day)}, ${l.scheduleCounts(scheduled, missed)}',
              onDateSelected: (day) => setState(() => _day = day),
            ),
            FilterChip(
              label: Text(l.scheduleAllDays),
              selected: _day == null,
              clipBehavior: Clip.antiAlias,
              onSelected: (_) => _applyFilter(() => _day = null),
            ),
            const Divider(),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final f in _Filter.values)
                  ChoiceChip(
                    clipBehavior: Clip.antiAlias,
                    selected: _filter == f,
                    onSelected: (_) => _applyFilter(() => _filter = f),
                    label: Text(switch (f) {
                      _Filter.all => l.historyAll,
                      _Filter.scheduled => l.scheduleScheduled,
                      _Filter.missed => l.scheduleMissed,
                      _Filter.history => l.navHistory,
                    }),
                  ),
              ],
            ),
            Text(
              l.scheduleOffline,
              style: context.textTheme.bodySmall?.copyWith(
                color: context.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _entry(ScheduledPost p, bool selected) {
    final l = context.l10n;
    final scheme = context.colorScheme;
    final text = context.textTheme;
    final cover = historyCover(
      null,
      p.snapshot.media,
      coverMediaId: p.snapshot.coverMediaId,
    );
    final error = p.errorMessageSafe == 'schedule_media_changed'
        ? l.scheduleMedia
        : publishErrorMessage(l, p.errorMessageSafe);
    final label = switch (p.status) {
      ScheduledPostStatus.missed => l.scheduleMissed,
      ScheduledPostStatus.scheduled => l.scheduleScheduled,
      ScheduledPostStatus.running => l.statusSending,
      ScheduledPostStatus.cancelled => l.scheduleCancelled,
      ScheduledPostStatus.failed => l.statusFailed,
      ScheduledPostStatus.published => l.statusPublished,
      ScheduledPostStatus.partiallyPublished => l.historyPartial,
    };
    void select() {
      if (!selected) setState(() => _selected = p.id);
    }

    return Card.outlined(
      key: ValueKey(p.id),
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: AppRadii.lgBorder,
        side: BorderSide(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 2 : 1,
        ),
      ),
      child: InkWell(
        onTap: () {
          select();
          _open(p);
        },
        onFocusChange: (focused) {
          if (focused) select();
        },
        onHover: (hover) {
          if (hover) select();
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              Row(
                key: selected ? _cursor : null,
                children: [
                  ClipRRect(
                    borderRadius: AppRadii.smBorder,
                    child: SizedBox.square(
                      dimension: 60,
                      child: cover == null
                          ? ColoredBox(
                              color: scheme.surfaceContainerHigh,
                              child: const Icon(Icons.article_outlined),
                            )
                          : MediaThumbnailImage(
                              media: historyPhoto(cover),
                              fit: BoxFit.cover,
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 10,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              _time(p),
                              style: text.titleSmall?.copyWith(
                                color: scheme.primary,
                              ),
                            ),
                            if (cover?.kind == MediaKind.video)
                              FpStatusBadge(
                                icon: Icons.play_arrow_rounded,
                                label: videoTime(cover?.durationMs ?? 0),
                              ),
                            FpStatusBadge(
                              label: label,
                              tone:
                                  p.status == ScheduledPostStatus.missed ||
                                      p.status == ScheduledPostStatus.failed
                                  ? FpStatusTone.error
                                  : FpStatusTone.neutral,
                            ),
                          ],
                        ),
                        Text(
                          _title(p),
                          style: text.titleMedium,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              ScheduleRoutes(p.snapshot.targets.values),
              if (error != null)
                Text(
                  error,
                  style: text.bodyMedium?.copyWith(color: scheme.error),
                ),
              _actions(p),
            ],
          ),
        ),
      ),
    );
  }

  Widget _agenda() {
    final l = context.l10n;
    final visible = _visible;
    final selected = visible.any((p) => p.id == _selected)
        ? _selected
        : visible.firstOrNull?.id;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Focus(
          focusNode: _agendaFocus,
          child: Text(l.scheduleAgenda, style: context.textTheme.titleLarge),
        ),
        if (visible.isEmpty)
          Card.filled(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                spacing: 12,
                children: [
                  const Icon(Icons.event_available_outlined, size: 36),
                  Text(l.scheduleEmpty, style: context.textTheme.titleMedium),
                  FilledButton.tonal(
                    onPressed: () =>
                        widget.viewModel.setNavigationPage(AppSection.studio),
                    child: Text(l.scheduleStudio),
                  ),
                ],
              ),
            ),
          ),
        for (final (i, p) in visible.indexed) ...[
          if (i == 0 ||
              !DateUtils.isSameDay(
                visible[i - 1].scheduledAtUtc.toLocal(),
                p.scheduledAtUtc.toLocal(),
              ))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Icon(
                    Icons.circle,
                    size: 10,
                    color: context.colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      MaterialLocalizations.of(
                        context,
                      ).formatFullDate(p.scheduledAtUtc.toLocal()),
                      style: context.textTheme.labelLarge,
                    ),
                  ),
                ],
              ),
            ),
          _entry(p, selected == p.id),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) => LayoutBuilder(
      builder: (context, constraints) {
        final missed = _controller.missedPosts;
        final vm = widget.viewModel;
        final l = context.l10n;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Text(l.scheduleQueue, style: context.textTheme.headlineSmall),
                  FilledButton.icon(
                    icon: const Icon(Icons.add),
                    onPressed:
                        vm.hasGroups &&
                            !vm.isPublishingActiveGroup &&
                            PublishStateMachine.eligibleTargets(
                              vm.activeGroup,
                            ).isNotEmpty
                        ? () => showSchedulePostDialog(
                            context,
                            _controller,
                            group: vm.activeGroup,
                          )
                        : null,
                    label: Text(l.schedulePost),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (!_controller.available && vm.isHydrated)
                Text(
                  l.scheduleUnavailable,
                  style: context.textTheme.bodyMedium?.copyWith(
                    color: context.colorScheme.error,
                  ),
                ),
              if (missed.isNotEmpty) _banner(missed),
              if (constraints.maxWidth < 980) ...[
                _calendar(),
                const SizedBox(height: 20),
                _agenda(),
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: (constraints.maxWidth * 0.3).clamp(320, 400),
                      child: _calendar(),
                    ),
                    const SizedBox(width: 20),
                    Expanded(child: _agenda()),
                  ],
                ),
            ],
          ),
        );
      },
    ),
  );
}
