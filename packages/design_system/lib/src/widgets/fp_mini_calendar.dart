import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_radii.dart';
import 'fp_selectable_tile.dart';

/// Monday-first month picker. Counts are requested for local calendar dates.
class FpMiniCalendar extends StatefulWidget {
  const FpMiniCalendar({
    super.key,
    required this.selectedDate,
    required this.onDateSelected,
    this.today,
    this.weekdayLabels = const [
      'Mon',
      'Tue',
      'Wed',
      'Thu',
      'Fri',
      'Sat',
      'Sun',
    ],
    this.countsForDay,
    this.dayLabelBuilder,
  }) : assert(weekdayLabels.length == 7);

  final DateTime selectedDate;
  final ValueChanged<DateTime> onDateSelected;
  final DateTime? today;
  final List<String> weekdayLabels;
  final ({int scheduled, int missed}) Function(DateTime day)? countsForDay;
  final String Function(DateTime day, int scheduled, int missed)?
  dayLabelBuilder;

  @override
  State<FpMiniCalendar> createState() => _FpMiniCalendarState();
}

class _FpMiniCalendarState extends State<FpMiniCalendar> {
  late DateTime _cursor = DateUtils.dateOnly(widget.selectedDate);
  final _days = List.generate(31, (_) => FocusNode());

  @override
  void didUpdateWidget(FpMiniCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!DateUtils.isSameDay(widget.selectedDate, oldWidget.selectedDate)) {
      final hadFocus = _days[_cursor.day - 1].hasFocus;
      _cursor = DateUtils.dateOnly(widget.selectedDate);
      if (hadFocus) _focusCursor();
    }
  }

  @override
  void dispose() {
    for (final node in _days) {
      node.dispose();
    }
    super.dispose();
  }

  void _move(DateTime day, {bool focus = true}) {
    setState(() => _cursor = day);
    if (focus) _focusCursor();
  }

  void _focusCursor() {
    // Crossing a month boundary can mount the destination on the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _days[_cursor.day - 1].requestFocus();
    });
  }

  void _select(DateTime day) {
    _move(day);
    widget.onDateSelected(day);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final right = Directionality.of(context) == TextDirection.rtl ? -1 : 1;
    final delta = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.keyH => -right,
      LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.keyL => right,
      LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.keyK => -7,
      LogicalKeyboardKey.arrowDown || LogicalKeyboardKey.keyJ => 7,
      _ => 0,
    };
    if (delta == 0) return KeyEventResult.ignored;
    _move(DateUtils.addDaysToDate(_cursor, delta));
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = MaterialLocalizations.of(context);
    final today = DateUtils.dateOnly(widget.today ?? DateTime.now());
    final first = DateTime(_cursor.year, _cursor.month);
    final offset = first.weekday - DateTime.monday;
    final length = DateUtils.getDaysInMonth(first.year, first.month);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              strings.formatMonthYear(first),
              style: theme.textTheme.titleSmall,
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: strings.previousMonthTooltip,
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => _move(
                    DateUtils.addMonthsToMonthDate(first, -1),
                    focus: false,
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: strings.nextMonthTooltip,
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => _move(
                    DateUtils.addMonthsToMonthDate(first, 1),
                    focus: false,
                  ),
                ),
              ],
            ),
            ActionChip(
              label: Text(strings.currentDateLabel),
              clipBehavior: Clip.antiAlias,
              onPressed: () => _select(today),
            ),
          ],
        ),
        Row(
          children: [
            for (final label in widget.weekdayLabels)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        Focus(
          canRequestFocus: false,
          onKeyEvent: _onKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var start = 1 - offset; start <= length; start += 7)
                Row(
                  children: [
                    for (var day = start; day < start + 7; day++)
                      Expanded(
                        child: day < 1 || day > length
                            ? const SizedBox.shrink()
                            : _tile(
                                DateTime(first.year, first.month, day),
                                today,
                              ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _tile(DateTime date, DateTime today) {
    final scheme = Theme.of(context).colorScheme;
    final strings = MaterialLocalizations.of(context);
    final isToday = DateUtils.isSameDay(date, today);
    final selected = DateUtils.isSameDay(date, widget.selectedDate);
    final counts = widget.countsForDay?.call(date) ?? (scheduled: 0, missed: 0);
    final label =
        widget.dayLabelBuilder?.call(date, counts.scheduled, counts.missed) ??
        '${strings.formatFullDate(date)}, ${counts.scheduled} scheduled, ${counts.missed} missed';
    final node = _days[date.day - 1]..skipTraversal = date.day != _cursor.day;
    return Padding(
      padding: const EdgeInsets.all(1),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: AppRadii.smBorder,
          border: isToday
              ? Border.all(color: scheme.primary, width: 1.5)
              : null,
        ),
        child: FpSelectableTile(
          borderRadius: AppRadii.smBorder,
          padding: const EdgeInsets.symmetric(vertical: 4),
          selected: selected,
          semanticLabel: isToday
              ? '${strings.currentDateLabel}, $label'
              : label,
          focusNode: node,
          onTap: () => _select(date),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  strings.formatDecimal(date.day),
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: selected
                        ? scheme.onPrimaryContainer
                        : scheme.onSurface,
                  ),
                ),
              ),
              SizedBox(
                height: 7,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (counts.scheduled > 0) _dot(scheme.primary),
                    if (counts.missed > 0) _dot(scheme.error),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dot(Color color) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 1),
    child: DecoratedBox(
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
      child: const SizedBox.square(dimension: 5),
    ),
  );
}
