import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(
  Widget child, {
  Brightness brightness = Brightness.dark,
  double scale = 1,
  bool reduced = false,
}) {
  return MaterialApp(
    theme: AppTheme.create(
      brightness: brightness,
      canvasMode: ThemeCanvasMode.neutral,
    ),
    home: Scaffold(
      body: MediaQuery(
        data: MediaQueryData(
          textScaler: TextScaler.linear(scale),
          disableAnimations: reduced,
        ),
        child: Center(child: SizedBox(width: 148, child: child)),
      ),
    ),
  );
}

const _first = FpTrendPoint(label: 'Mon', value: 10, formattedValue: '10');
const _second = FpTrendPoint(label: 'Tue', value: 12, tooltip: 'Tuesday +2');
const _third = FpTrendPoint(label: 'Wed', value: 4800, formattedValue: '4.8K');
const _missing = FpTrendPoint(label: 'Thu', value: null);

FpTrendChart _chart(List<FpTrendPoint> points) => FpTrendChart(
  points: points,
  emptyLabel: 'No data',
  semanticsLabel: 'Views',
);

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('Metric content and unavailable value at 2x in $brightness', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const FpMetricTile(
            label: 'Comments / Shares',
            value: '4.8K',
            subtitle: 'Public embed',
            icon: Icons.visibility,
            tone: FpStatusTone.ok,
          ),
          brightness: brightness,
          scale: 2,
        ),
      );
      for (final content in ['Comments / Shares', '4.8K', 'Public embed']) {
        expect(find.text(content), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(
        _host(
          const FpMetricTile(label: 'Views', value: '—'),
          brightness: brightness,
        ),
      );
      expect(find.text('—'), findsOneWidget);
    });
  }

  testWidgets('Metric activates once per Enter, Space and tap', (tester) async {
    var count = 0;
    await tester.pumpWidget(
      _host(
        FpMetricTile(
          label: 'Views',
          value: '4.8K',
          selected: true,
          onTap: () => count++,
          semanticsLabel: 'Post views',
          icon: Icons.visibility,
        ),
        scale: 2,
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    for (final key in [LogicalKeyboardKey.enter, LogicalKeyboardKey.space]) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }
    expect(count, 2);
    await tester.tap(find.text('Views'));
    await tester.pumpAndSettle();
    expect(count, 3);
    expect(find.bySemanticsLabel('Post views'), findsOneWidget);
  });

  testWidgets('Empty and unavailable series show the empty label', (
    tester,
  ) async {
    for (final points in [
      <FpTrendPoint>[],
      [_missing, _missing],
      [const FpTrendPoint(label: 'Mon', value: double.nan)],
    ]) {
      await tester.pumpWidget(_host(_chart(points)));
      expect(find.text('No data'), findsOneWidget);
    }
  });

  testWidgets('Arrow keys visit gaps in chronological order', (tester) async {
    await tester.pumpWidget(
      _host(
        _chart(const [
          _first,
          FpTrendPoint(label: 'Tue', value: 20, formattedValue: '20'),
          FpTrendPoint(label: 'Wed', value: null),
          FpTrendPoint(label: 'Thu', value: 40, formattedValue: '40'),
        ]),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Thu · 40'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(find.text('Wed · —'), findsOneWidget);
    expect(find.textContaining('null'), findsNothing);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Views')).value,
      'Wed · — (3/4)',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(find.text('Tue · 20'), findsOneWidget);
  });

  testWidgets('Trailing gap is selectable after the latest reading', (
    tester,
  ) async {
    await tester.pumpWidget(_host(_chart([_first, _missing]), reduced: true));
    expect(find.text('Mon · 10'), findsOneWidget);
    await tester.tapAt(
      tester.getRect(find.byType(FpTrendChart)).centerRight -
          const Offset(20, 0),
    );
    await tester.pump();
    expect(find.text('Thu · —'), findsOneWidget);
  });

  testWidgets('Single reading and flat series paint at 2x', (tester) async {
    await tester.pumpWidget(_host(_chart([_missing, _first]), scale: 2));
    await tester.pumpAndSettle();
    expect(find.text('Mon · 10'), findsOneWidget);
    await tester.pumpWidget(
      _host(
        _chart([
          _first,
          const FpTrendPoint(
            label: 'Very long date label',
            value: 10,
            formattedValue: '10',
          ),
        ]),
        scale: 2,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Very long date label · 10'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Arrow keys update readout and accessible value without motion', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(_chart([_first, _second, _third]), reduced: true, scale: 2),
    );
    expect(find.text('Wed · 4.8K'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(find.text('Tuesday +2'), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Views')).value,
      'Tuesday +2 (2/3)',
    );
    expect(tester.binding.transientCallbackCount, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(find.text('Wed · 4.8K'), findsOneWidget);
  });

  testWidgets('Hover and tap pick nearest snapshot', (tester) async {
    await tester.pumpWidget(_host(_chart([_first, _second, _third])));
    await tester.pumpAndSettle();
    final rect = tester.getRect(find.byType(FpTrendChart));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    addTearDown(mouse.removePointer);
    await mouse.moveTo(rect.centerLeft + const Offset(20, 0));
    await tester.pumpAndSettle();
    expect(find.text('Mon · 10'), findsOneWidget);
    await tester.tapAt(rect.center);
    await tester.pumpAndSettle();
    expect(find.text('Tuesday +2'), findsOneWidget);
  });
}
