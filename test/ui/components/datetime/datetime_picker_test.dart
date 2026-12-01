import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/datetime/datetime_picker.dart';

Widget _wrap(Widget child) => MaterialApp(
  locale: const Locale('en'),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets('date mode shows day, month and year wheels', (tester) async {
    await tester.pumpWidget(
      _wrap(
        DatetimePicker(
          mode: DatetimePickerMode.date,
          initialDateTime: DateTime(2024, 1, 31, 10, 30),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ListWheelScrollView), findsNWidgets(3));
    expect(find.text('31'), findsWidgets);
    expect(find.text('January'), findsWidgets);
  });

  testWidgets('time mode shows hour and minute wheels', (tester) async {
    await tester.pumpWidget(
      _wrap(
        DatetimePicker(
          mode: DatetimePickerMode.time,
          initialDateTime: DateTime(2024, 1, 31, 10, 30),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ListWheelScrollView), findsNWidgets(2));
    expect(find.text('10'), findsWidgets);
    expect(find.text('30'), findsWidgets);
  });

  testWidgets('dateTime mode shows five wheels and a divider', (tester) async {
    await tester.pumpWidget(
      _wrap(
        DatetimePicker(
          mode: DatetimePickerMode.dateTime,
          initialDateTime: DateTime(2024, 3, 5, 8, 15),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ListWheelScrollView), findsNWidgets(5));
    expect(find.text(':'), findsOneWidget);
  });

  testWidgets('scrolling the day wheel emits the new date', (tester) async {
    DateTime? changed;
    await tester.pumpWidget(
      _wrap(
        DatetimePicker(
          mode: DatetimePickerMode.date,
          initialDateTime: DateTime(2024, 3, 5),
          onChanged: (value) => changed = value,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(
      find.byType(ListWheelScrollView).at(0),
      const Offset(0, -48),
    );
    await tester.pumpAndSettle();

    expect(changed, DateTime(2024, 3, 6));
  });

  testWidgets('scrolling the hour wheel emits the new time', (tester) async {
    DateTime? changed;
    await tester.pumpWidget(
      _wrap(
        DatetimePicker(
          mode: DatetimePickerMode.time,
          initialDateTime: DateTime(2024, 3, 5, 10, 30),
          onChanged: (value) => changed = value,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(
      find.byType(ListWheelScrollView).at(0),
      const Offset(0, -48),
    );
    await tester.pumpAndSettle();

    expect(changed, DateTime(2024, 3, 5, 11, 30));
  });

  testWidgets('clamps the day when the month changes', (tester) async {
    DateTime? changed;
    await tester.pumpWidget(
      _wrap(
        DatetimePicker(
          mode: DatetimePickerMode.date,
          initialDateTime: DateTime(2024, 1, 31),
          onChanged: (value) => changed = value,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(
      find.byType(ListWheelScrollView).at(1),
      const Offset(0, -48),
    );
    await tester.pumpAndSettle();

    expect(changed, DateTime(2024, 2, 29));
    expect(find.text('29'), findsWidgets);
  });

  testWidgets('keeps the day valid moving to a shorter month', (tester) async {
    DateTime? changed;
    await tester.pumpWidget(
      _wrap(
        DatetimePicker(
          mode: DatetimePickerMode.date,
          initialDateTime: DateTime(2023, 1, 31),
          onChanged: (value) => changed = value,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(
      find.byType(ListWheelScrollView).at(1),
      const Offset(0, -48),
    );
    await tester.pumpAndSettle();

    expect(changed, DateTime(2023, 2, 28));
  });

  testWidgets('clamps the initial year into the allowed window', (
    tester,
  ) async {
    final now = DateTime.now().year;
    await tester.pumpWidget(
      _wrap(
        DatetimePicker(
          mode: DatetimePickerMode.date,
          initialDateTime: DateTime(now - 20, 6, 15),
          yearsBack: 2,
          yearsForward: 2,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('${now - 2}'), findsWidgets);
    expect(find.text('${now - 20}'), findsNothing);
  });

  testWidgets('scrolling the year wheel emits the new year', (tester) async {
    final now = DateTime.now().year;
    DateTime? changed;
    await tester.pumpWidget(
      _wrap(
        DatetimePicker(
          mode: DatetimePickerMode.date,
          initialDateTime: DateTime(now, 6, 15),
          yearsBack: 1,
          yearsForward: 1,
          onChanged: (value) => changed = value,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(
      find.byType(ListWheelScrollView).at(2),
      const Offset(0, -48),
    );
    await tester.pumpAndSettle();

    expect(changed!.year, now + 1);
  });

  testWidgets('truncates month names on narrow screens', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(
        DatetimePicker(
          mode: DatetimePickerMode.date,
          initialDateTime: DateTime(2024, 1, 10),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Jan'), findsWidgets);
    expect(find.text('January'), findsNothing);
  });

  testWidgets('honours itemExtent and visibleItems', (tester) async {
    await tester.pumpWidget(
      _wrap(
        DatetimePicker(
          mode: DatetimePickerMode.time,
          initialDateTime: DateTime(2024, 1, 1, 12, 0),
          itemExtent: 40,
          visibleItems: 3,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final wheel = tester.widget<ListWheelScrollView>(
      find.byType(ListWheelScrollView).first,
    );
    expect(wheel.itemExtent, 40);
    expect(tester.takeException(), isNull);
  });

  testWidgets('works without an onChanged callback', (tester) async {
    await tester.pumpWidget(
      _wrap(
        DatetimePicker(
          mode: DatetimePickerMode.dateTime,
          initialDateTime: DateTime(2024, 5, 5, 5, 5),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(
      find.byType(ListWheelScrollView).at(0),
      const Offset(0, -48),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('defaults to now when no date is given', (tester) async {
    final now = DateTime.now();
    await tester.pumpWidget(_wrap(const DatetimePicker()));
    await tester.pumpAndSettle();

    expect(find.text(now.year.toString()), findsWidgets);
    expect(find.byType(ListWheelScrollView), findsNWidgets(5));
  });
}
