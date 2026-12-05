import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/button/app_button.dart';
import 'package:novyse/ui/components/datetime/datetime_picker.dart';
import 'package:novyse/ui/components/datetime/datetime_picker_overlay.dart';

void main() {
  final l10n = lookupAppL10n(const Locale('en'));
  DateTime? picked;
  var opened = 0;

  Future<void> pump(
    WidgetTester tester, {
    DatetimePickerMode mode = DatetimePickerMode.dateTime,
    DateTime? initialDateTime,
    String? subtitle,
  }) async {
    picked = null;
    opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  opened++;
                  picked = await showDatetimePickerOverlay(
                    context: context,
                    mode: mode,
                    initialDateTime: initialDateTime,
                    subtitle: subtitle,
                    title: 'Pick',
                    confirmLabel: 'OK',
                    cancelLabel: 'No',
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('opens the picker with the given title', (tester) async {
    await pump(tester);

    expect(opened, 1);
    expect(find.byType(DatetimePicker), findsOneWidget);
    expect(find.text('Pick'), findsWidgets);
  });

  testWidgets('shows a live preview of the initial value', (tester) async {
    await pump(tester, initialDateTime: DateTime(2026, 3, 9, 14, 30));

    // 'EEEE d MMMM y · HH:mm', capitalized.
    expect(find.textContaining('9 March 2026'), findsOneWidget);
    expect(find.textContaining('14:30'), findsOneWidget);
  });

  testWidgets('the date-only mode formats without the time', (tester) async {
    await pump(
      tester,
      mode: DatetimePickerMode.date,
      initialDateTime: DateTime(2026, 3, 9, 14, 30),
    );

    expect(find.textContaining('9 March 2026'), findsOneWidget);
    expect(find.textContaining('14:30'), findsNothing);
  });

  testWidgets('the time-only mode formats without the date', (tester) async {
    await pump(
      tester,
      mode: DatetimePickerMode.time,
      initialDateTime: DateTime(2026, 3, 9, 14, 30),
    );

    expect(find.text('14:30'), findsOneWidget);
    expect(find.textContaining('March'), findsNothing);
  });

  testWidgets('confirming returns the current selection', (tester) async {
    await pump(tester, initialDateTime: DateTime(2026, 3, 9, 14, 30));

    await tester.tap(find.widgetWithText(AppButton, 'OK'));
    await tester.pumpAndSettle();

    expect(picked, isNotNull);
    expect(picked!.year, 2026);
    expect(picked!.month, 3);
    expect(picked!.day, 9);
  });

  testWidgets('cancelling returns nothing', (tester) async {
    await pump(tester);

    await tester.tap(find.widgetWithText(AppButton, 'No'));
    await tester.pumpAndSettle();

    expect(picked, isNull);
    expect(find.byType(DatetimePicker), findsNothing);
  });

  testWidgets('the confirm and cancel labels are the ones passed in', (
    tester,
  ) async {
    await pump(tester);

    expect(find.widgetWithText(AppButton, 'OK'), findsOneWidget);
    expect(find.widgetWithText(AppButton, 'No'), findsOneWidget);
    expect(find.widgetWithText(AppButton, l10n.cancel), findsNothing);
  });

  testWidgets('a subtitle is shown next to the title', (tester) async {
    await pump(tester, subtitle: 'When should it start?');

    expect(find.text('When should it start?'), findsOneWidget);
  });
}
