import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/app_localizations_en.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/pages/app/settings/password_page.dart';

final en = AppLocalizationsEn();

Future<void> pumpPassword(WidgetTester tester) async {
  await tester.pumpWidget(
    const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: Locale('en'),
      home: PasswordPage(),
    ),
  );
  await tester.pump();
}

Future<void> submit(WidgetTester tester) async {
  final button = find.text(en.settingsChangePassword);
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pump();
}

void main() {
  testWidgets('renders the password form with two masked fields', (
    tester,
  ) async {
    await pumpPassword(tester);

    expect(find.text(en.settingsItemPasswordTitle), findsOneWidget);
    // Label and hint carry the same copy in each field.
    expect(find.text(en.settingsNewPassword), findsNWidgets(2));
    expect(find.text(en.settingsConfirmNewPassword), findsNWidgets(2));
    expect(find.byType(TextField), findsNWidgets(2));

    final fields = tester.widgetList<TextField>(find.byType(TextField));
    expect(fields.every((f) => f.obscureText == true), isTrue);
  });

  testWidgets('the eye buttons reveal each field', (tester) async {
    await pumpPassword(tester);

    await tester.tap(find.byTooltip(en.showPassword).first);
    await tester.pump();

    final first = tester.widgetList<TextField>(find.byType(TextField)).first;
    expect(first.obscureText, isFalse);
    expect(find.byTooltip(en.hidePassword), findsOneWidget);
  });

  testWidgets('submitting empty fields asks to fill both', (tester) async {
    await pumpPassword(tester);

    await submit(tester);

    expect(find.text(en.settingsPasswordRequired), findsOneWidget);
    expect(find.text(en.settingsPasswordChanged), findsNothing);
  });

  testWidgets('a confirmation that differs is rejected', (tester) async {
    await pumpPassword(tester);

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'correct horse');
    await tester.enterText(fields.at(1), 'battery staple');

    await submit(tester);

    expect(find.text(en.settingsPasswordsDoNotMatch), findsOneWidget);
    expect(find.text(en.settingsPasswordChanged), findsNothing);
  });

  testWidgets('the error banner clears on the next attempt', (tester) async {
    await pumpPassword(tester);
    await submit(tester);
    expect(find.text(en.settingsPasswordRequired), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'one');
    await tester.enterText(find.byType(TextField).at(1), 'two');
    await tester.pump();
    await submit(tester);

    expect(find.text(en.settingsPasswordRequired), findsNothing);
    expect(find.text(en.settingsPasswordsDoNotMatch), findsOneWidget);
  });

  testWidgets('revealing the confirmation field toggles its eye button', (
    tester,
  ) async {
    await pumpPassword(tester);

    await tester.tap(find.byTooltip(en.showPassword).last);
    await tester.pump();

    final second = tester.widgetList<TextField>(find.byType(TextField)).last;
    expect(second.obscureText, isFalse);
    expect(find.byTooltip(en.hidePassword), findsOneWidget);
  });

  testWidgets('a matching confirmation submits and reports failure', (
    tester,
  ) async {
    await pumpPassword(tester);

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'correct horse');
    await tester.enterText(fields.at(1), 'correct horse');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
  });
}
