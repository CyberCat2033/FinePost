import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';

import '../../state/schedule_controller.dart';
import '../l10n_helpers.dart';

Future<void> showSchedulePostDialog(
  BuildContext context,
  ScheduleController controller, {
  PostGroup? group,
  ScheduledPost? post,
}) async {
  final duration = AppMotion.duration(context, AppMotion.medium);
  final saved = await showDialog<bool>(
    context: context,
    animationStyle: AnimationStyle(
      duration: duration,
      reverseDuration: duration,
      curve: AppMotion.standard,
    ),
    builder: (_) =>
        SchedulePostDialog(controller: controller, group: group, post: post),
  );
  if (saved == true && context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.l10n.scheduleSaved)));
  }
}

String scheduleErrorText(BuildContext context, ScheduleError error) {
  final l = context.l10n;
  return switch (error) {
    ScheduleError.past => l.schedulePast,
    ScheduleError.media => l.scheduleMedia,
    ScheduleError.videoEditFailed => l.videoEditFailed,
    ScheduleError.allCulled => l.allCulled,
    ScheduleError.invalidWatermark => l.invalidWatermark,
    ScheduleError.targets => l.scheduleInvalid,
    ScheduleError.storage => l.scheduleUnavailable,
    ScheduleError.busy => l.scheduleBusy,
  };
}

class ScheduleRoutes extends StatelessWidget {
  const ScheduleRoutes(this.targets, {super.key});
  final Iterable<PublishedTargetSnapshot> targets;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        for (final t in targets)
          Chip(
            avatar: Icon(platformIcon(t.platform), size: 16),
            label: Text(
              [
                platformLabel(l, t.platform),
                ...{?t.destinationLabel, ?t.destinationAddress},
                if (t.platform == PlatformKind.instagram &&
                    t.instagramAuthMode != null)
                  t.instagramAuthMode == InstagramAuthMode.instagramLogin
                      ? l.settingsIgModeLogin
                      : l.settingsIgModeUnified,
                if (t.platform == PlatformKind.pinterest) ...[
                  ?t.boardName,
                  ?t.boardId,
                  if (t.standardAccess != null)
                    t.standardAccess!
                        ? l.settingsPinTierStandard
                        : l.settingsPinTierTrial,
                ],
              ].join(' · '),
              style: context.textTheme.labelMedium,
            ),
          ),
      ],
    );
  }
}

class SchedulePostDialog extends StatefulWidget {
  const SchedulePostDialog({
    super.key,
    required this.controller,
    this.group,
    this.post,
  }) : assert((group == null) != (post == null));
  final ScheduleController controller;
  final PostGroup? group;
  final ScheduledPost? post;

  @override
  State<SchedulePostDialog> createState() => _SchedulePostDialogState();
}

class _SchedulePostDialogState extends State<SchedulePostDialog> {
  late DateTime _date;
  Map<PlatformKind, PublishedTargetSnapshot> _targets = const {};
  ScheduleError? _error;
  bool _saving = false;
  DateTime get _now => widget.controller.now().toLocal();

  @override
  void initState() {
    super.initState();
    final initial = widget.post?.scheduledAtUtc.toLocal();
    _date = initial != null && initial.isAfter(_now)
        ? initial
        : _now.add(const Duration(hours: 1));
    try {
      _targets =
          widget.post?.snapshot.targets ??
          widget.controller.targetsFor(widget.group!);
    } on ScheduleError catch (error) {
      _error = error;
    }
    _validate();
  }

  void _validate() {
    _error = null;
    if (!_date.isAfter(_now)) {
      _error = ScheduleError.past;
    } else if (widget.group case final group?) {
      try {
        widget.controller.planGroup(group, _date, expectedTargets: _targets);
      } on ScheduleError catch (error) {
        // A pending edit defers validation until scheduleGroup can await it.
        if (error != ScheduleError.busy) _error = error;
      }
    }
    if (!widget.controller.available) _error = ScheduleError.storage;
  }

  void _setDate(DateTime value) => setState(() {
    _date = DateTime(
      value.year,
      value.month,
      value.day,
      value.hour,
      value.minute,
    );
    _validate();
  });

  Future<void> _pickDay() async {
    final now = _now;
    final value = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 100),
    );
    if (value != null && mounted) {
      _setDate(
        DateTime(value.year, value.month, value.day, _date.hour, _date.minute),
      );
    }
  }

  Future<void> _pickTime() async {
    final value = await showTimePicker(
      context: context,
      initialEntryMode: MediaQuery.textScalerOf(context).scale(14) > 18
          ? TimePickerEntryMode.dial
          : TimePickerEntryMode.input,
      initialTime: TimeOfDay.fromDateTime(_date),
    );
    if (value != null && mounted) {
      _setDate(
        DateTime(_date.year, _date.month, _date.day, value.hour, value.minute),
      );
    }
  }

  Future<void> _submit() async {
    setState(_validate);
    if (_error != null || _saving) return;
    setState(() => _saving = true);
    try {
      if (widget.post case final post?) {
        await widget.controller.reschedule(post.id, _date);
      } else {
        await widget.controller.scheduleGroup(
          group: widget.group!,
          scheduledAtLocal: _date,
          expectedTargets: _targets,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } on ScheduleError catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final strings = MaterialLocalizations.of(context);
    final now = _now;
    final slots = {
      l.scheduleHour: now.add(const Duration(hours: 1)),
      l.scheduleMorning: DateTime(now.year, now.month, now.day + 1, 9),
      l.scheduleEvening: DateTime(now.year, now.month, now.day + 1, 18),
    };
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        key: const Key('schedule_dialog'),
        scrollable: true,
        clipBehavior: Clip.antiAlias,
        title: Text(
          widget.post == null ? l.schedulePost : l.scheduleReschedule,
        ),
        content: SizedBox(
          width: 560,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.post?.title ?? widget.group!.title,
                style: context.textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final slot in slots.entries)
                    ChoiceChip(
                      label: Text(slot.key),
                      clipBehavior: Clip.antiAlias,
                      selected:
                          DateUtils.isSameDay(_date, slot.value) &&
                          TimeOfDay.fromDateTime(_date) ==
                              TimeOfDay.fromDateTime(slot.value),
                      onSelected: _saving ? null : (_) => _setDate(slot.value),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    key: const Key('schedule_date'),
                    onPressed: _saving ? null : _pickDay,
                    icon: const Icon(Icons.calendar_today_outlined),
                    label: Text(strings.formatMediumDate(_date)),
                  ),
                  OutlinedButton.icon(
                    key: const Key('schedule_time'),
                    onPressed: _saving ? null : _pickTime,
                    icon: const Icon(Icons.access_time),
                    label: Text(TimeOfDay.fromDateTime(_date).format(context)),
                  ),
                  Text(_date.timeZoneName, style: context.textTheme.labelLarge),
                ],
              ),
              if (_error case final error?)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    scheduleErrorText(context, error),
                    style: context.textTheme.bodyMedium?.copyWith(
                      color: context.colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              Text(l.scheduleTargets, style: context.textTheme.titleSmall),
              ScheduleRoutes(_targets.values),
              const SizedBox(height: 12),
              Text(l.scheduleOffline, style: context.textTheme.bodySmall),
              if (_saving) const FpLinearProgress(),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: Text(l.actionCancel),
          ),
          FilledButton(
            key: const Key('schedule_confirm'),
            onPressed: _saving || _error != null ? null : _submit,
            child: Text(
              widget.post == null ? l.navSchedule : l.scheduleReschedule,
            ),
          ),
        ],
      ),
    );
  }
}
