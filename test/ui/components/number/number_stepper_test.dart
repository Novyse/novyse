import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/number/number_stepper.dart';

Widget _app(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('increments and decrements by the step', (tester) async {
    final values = <double>[];
    await tester.pumpWidget(
      _app(
        NumberStepper(
          value: 10,
          step: 5,
          min: 0,
          max: 20,
          onChanged: values.add,
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('number_stepper_increment')));
    await tester.tap(find.byKey(const ValueKey('number_stepper_decrement')));

    expect(values, [15, 5]);
  });

  testWidgets('clamps and disables the buttons at the bounds', (tester) async {
    final values = <double>[];
    await tester.pumpWidget(
      _app(
        NumberStepper(
          value: 0,
          step: 5,
          min: 0,
          max: 10,
          onChanged: values.add,
        ),
      ),
    );

    final decrement = tester.widget<IconButton>(
      find.byKey(const ValueKey('number_stepper_decrement')),
    );
    expect(decrement.onPressed, isNull);

    await tester.tap(find.byKey(const ValueKey('number_stepper_increment')));
    expect(values, [5]);

    await tester.pumpWidget(
      _app(
        NumberStepper(
          value: 10,
          step: 5,
          min: 0,
          max: 10,
          onChanged: values.add,
        ),
      ),
    );
    final increment = tester.widget<IconButton>(
      find.byKey(const ValueKey('number_stepper_increment')),
    );
    expect(increment.onPressed, isNull);
  });

  testWidgets('long press jumps to min and max', (tester) async {
    final values = <double>[];
    await tester.pumpWidget(
      _app(
        NumberStepper(
          value: 5,
          step: 1,
          min: 0,
          max: 10,
          onChanged: values.add,
        ),
      ),
    );

    await tester.longPress(find.byKey(const ValueKey('number_stepper_decrement')));
    await tester.pumpWidget(
      _app(
        NumberStepper(
          value: 5,
          step: 1,
          min: 0,
          max: 10,
          onChanged: values.add,
        ),
      ),
    );
    await tester.longPress(find.byKey(const ValueKey('number_stepper_increment')));

    expect(values, [0, 10]);
  });

  testWidgets('respects the fraction digits and keeps precision', (
    tester,
  ) async {
    final values = <double>[];
    await tester.pumpWidget(
      _app(
        NumberStepper(
          value: 1.5,
          step: 0.1,
          min: 0,
          max: 3,
          fractionDigits: 2,
          onChanged: values.add,
        ),
      ),
    );

    expect(find.text('1.50'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('number_stepper_increment')));
    expect(values.single, 1.6);
  });

  testWidgets('marks an out of range value as an error', (tester) async {
    await tester.pumpWidget(
      _app(
        NumberStepper(
          value: 50,
          step: 1,
          min: 0,
          max: 10,
          onChanged: (_) {},
        ),
      ),
    );

    final text = tester.widget<Text>(
      find.byKey(const ValueKey('number_stepper_value')),
    );
    final theme = Theme.of(tester.element(find.byType(NumberStepper)));

    expect(text.style?.color, theme.colorScheme.error);
  });

  testWidgets('marks the value with hasError', (tester) async {
    await tester.pumpWidget(
      _app(
        NumberStepper(
          value: 5,
          step: 1,
          min: 0,
          max: 10,
          hasError: true,
          onChanged: (_) {},
        ),
      ),
    );

    final text = tester.widget<Text>(
      find.byKey(const ValueKey('number_stepper_value')),
    );
    expect(text.style?.color, isNotNull);
  });
}
