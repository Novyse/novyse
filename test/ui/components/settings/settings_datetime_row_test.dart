import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/datetime/datetime_picker.dart';
import 'package:novyse/ui/components/settings/settings_datetime_row.dart';

Widget _row({
  ValueChanged<DateTime>? onChanged,
  DateTime? value,
}) {
  return MaterialApp(
    home: Scaffold(
      body: SettingsDatetimeRow(
        title: 'Birthday',
        mode: DatetimePickerMode.date,
        value: value,
        notSetLabel: 'Not set',
        onChanged: onChanged,
        confirmLabel: 'OK',
        cancelLabel: 'Cancel',
      ),
    ),
  );
}

void _bigWindow(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  test('formatSettingsDatetime matches the picker mode', () {
    final value = DateTime(1990, 4, 1, 15, 7);
    expect(
      formatSettingsDatetime(value, DatetimePickerMode.date),
      '01/04/1990',
    );
    expect(
      formatSettingsDatetime(value, DatetimePickerMode.time),
      '15:07',
    );
    expect(
      formatSettingsDatetime(value, DatetimePickerMode.dateTime),
      '01/04/1990 · 15:07',
    );
  });

  testWidgets('shows not-set text when value is null', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SettingsDatetimeRow(
            title: 'Birthday',
            mode: DatetimePickerMode.date,
            notSetLabel: 'Not set',
          ),
        ),
      ),
    );

    expect(find.text('Not set'), findsOneWidget);
    expect(find.byType(IconButton), findsNothing);
  });

  testWidgets('shows formatted value and clear button when set', (
    tester,
  ) async {
    var cleared = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsDatetimeRow(
            title: 'Birthday',
            mode: DatetimePickerMode.date,
            value: DateTime(1990, 4, 1),
            notSetLabel: 'Not set',
            clearTooltip: 'Remove',
            onCleared: () => cleared = true,
          ),
        ),
      ),
    );

    expect(find.text('01/04/1990'), findsOneWidget);
    expect(find.byType(IconButton), findsOneWidget);

    await tester.tap(find.byType(IconButton));
    await tester.pump();
    expect(cleared, isTrue);
  });

  testWidgets('a row without a callback does not open the picker', (
    tester,
  ) async {
    await tester.pumpWidget(_row());

    await tester.tap(find.text('Birthday'));
    await tester.pumpAndSettle();

    expect(find.byType(DatetimePicker), findsNothing);
  });

  testWidgets('cancelling the picker keeps the value unchanged', (
    tester,
  ) async {
    _bigWindow(tester);
    DateTime? changed;
    await tester.pumpWidget(
      _row(onChanged: (value) => changed = value, value: DateTime(1990, 4, 1)),
    );

    await tester.tap(find.text('Birthday'));
    await tester.pumpAndSettle();
    expect(find.byType(DatetimePicker), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.byType(DatetimePicker), findsNothing);
    expect(changed, isNull);
  });

  testWidgets('confirming the picker returns the selected value', (
    tester,
  ) async {
    _bigWindow(tester);
    DateTime? changed;
    await tester.pumpWidget(
      _row(onChanged: (value) => changed = value, value: DateTime(1990, 4, 1)),
    );

    await tester.tap(find.text('Birthday'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.byType(DatetimePicker), findsNothing);
    expect(changed, DateTime(1990, 4, 1));
  });

  testWidgets('picking a time without an initial value starts from now', (
    tester,
  ) async {
    _bigWindow(tester);
    DateTime? changed;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsDatetimeRow(
            title: 'Alarm',
            mode: DatetimePickerMode.time,
            notSetLabel: 'Not set',
            onChanged: (value) => changed = value,
            confirmLabel: 'OK',
            cancelLabel: 'Cancel',
          ),
        ),
      ),
    );

    await tester.tap(find.text('Alarm'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(changed, isNotNull);
    expect(changed!.year, DateTime.now().year);
  });
}
