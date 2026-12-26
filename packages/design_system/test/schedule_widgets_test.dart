import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child, {double scale = 1, bool reduced = false}) =>
    MaterialApp(
      theme: AppTheme.create(
        brightness: Brightness.light,
        canvasMode: ThemeCanvasMode.neutral,
      ),
      home: Scaffold(
        body: MediaQuery(
          data: MediaQueryData(
            textScaler: TextScaler.linear(scale),
            disableAnimations: reduced,
          ),
          child: Center(child: SizedBox(width: 280, child: child)),
        ),
      ),
    );

void main() {
  final today = DateTime(2026, 12, 26);
  final selected = DateTime(2026, 12, 31);
  FpMiniCalendar calendar(List<DateTime> result) => FpMiniCalendar(
    selectedDate: selected,
    today: today,
    onDateSelected: result.add,
    countsForDay: (day) =>
        day == today ? (scheduled: 3, missed: 1) : (scheduled: 0, missed: 0),
  );

  testWidgets('Monday-first grid, selected date, today and both indicators', (
    tester,
  ) async {
    await tester.pumpWidget(_host(calendar([])));
    expect(find.text('December 2026'), findsOneWidget);
    expect(
      tester.getCenter(find.text('Tue')).dx,
      tester.getCenter(find.text('1')).dx,
    );
    expect(
      find.bySemanticsLabel(RegExp('Today, .*26.*, 3 scheduled, 1 missed')),
      findsOneWidget,
    );
    final tiles = tester.widgetList<FpSelectableTile>(
      find.byType(FpSelectableTile),
    );
    expect(tiles, hasLength(31));
    expect(
      tiles.singleWhere((tile) => tile.selected).semanticLabel,
      contains('31'),
    );
    final scheme = Theme.of(
      tester.element(find.byType(FpMiniCalendar)),
    ).colorScheme;
    final dots = tester
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .map((box) => box.decoration)
        .whereType<BoxDecoration>()
        .where((box) => box.shape == BoxShape.circle)
        .map((box) => box.color);
    expect(dots, containsAll([scheme.primary, scheme.error]));
  });

  testWidgets(
    'month controls browse without selection, Today and tiles select',
    (tester) async {
      final result = <DateTime>[];
      await tester.pumpWidget(_host(calendar(result)));
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
      expect(find.text('January 2027'), findsOneWidget);
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      expect(find.text('December 2026'), findsOneWidget);
      expect(result, isEmpty);
      await tester.tap(find.text('8'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      expect(result, [DateTime(2026, 12, 8), today]);
      expect(find.text('December 2026'), findsOneWidget);
    },
  );

  testWidgets(
    'Tab enters the grid once, arrows cross years and Enter/Space activate',
    (tester) async {
      final result = <DateTime>[];
      await tester.pumpWidget(_host(calendar(result)));
      Future<void> press(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
      }

      for (var i = 0; i < 4; i++) {
        await press(LogicalKeyboardKey.tab);
      }
      await press(LogicalKeyboardKey.arrowRight);
      expect(find.text('January 2027'), findsOneWidget);
      await press(LogicalKeyboardKey.arrowDown);
      expect(result, isEmpty);
      await press(LogicalKeyboardKey.enter);
      await press(LogicalKeyboardKey.keyK);
      await press(LogicalKeyboardKey.keyH);
      await press(LogicalKeyboardKey.space);
      expect(result, [DateTime(2027, 1, 8), selected]);
    },
  );

  testWidgets(
    'external month changes and leap day use supplied localized labels',
    (tester) async {
      final result = <DateTime>[];
      await tester.pumpWidget(_host(calendar(result)));
      await tester.tap(find.text('8'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        _host(
          FpMiniCalendar(
            selectedDate: DateTime(2028, 2, 29),
            onDateSelected: result.add,
            weekdayLabels: const ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'],
            dayLabelBuilder: (date, scheduled, missed) =>
                'Day ${date.day} ($scheduled/$missed)',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Вт'), findsOneWidget);
      expect(find.text('February 2028'), findsOneWidget);
      expect(find.bySemanticsLabel('Day 29 (0/0)'), findsOneWidget);
      expect(find.text('30'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(result.last, DateTime(2028, 2, 29));
    },
  );

  testWidgets('six weeks at 2x fit a narrow column with reduced motion', (
    tester,
  ) async {
    final result = <DateTime>[];
    await tester.pumpWidget(_host(calendar(result), scale: 2, reduced: true));
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.text('November 2026'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('30'));
    await tester.pumpAndSettle();
    expect(result, [DateTime(2026, 11, 30)]);
    final animated = find.descendant(
      of: find.byType(FpSelectableTile),
      matching: find.byType(AnimatedContainer),
    );
    expect(
      tester
          .widgetList<AnimatedContainer>(animated)
          .every((tile) => tile.duration == Duration.zero),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });
}
