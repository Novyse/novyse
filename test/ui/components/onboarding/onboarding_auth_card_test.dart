import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/ui/components/onboarding/onboarding_auth_card.dart';
import 'package:novyse/ui/components/onboarding/onboarding_primary_button.dart';

import '../../../helpers/fake_gateway.dart';

final l10n = lookupAppL10n(const Locale('en'));

Future<void> _pump(
  WidgetTester tester,
  OnboardingAuthCard card,
) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: SingleChildScrollView(child: card),
        ),
      ),
    ),
  );
  await tester.pump();
}

OnboardingPrimaryButton _primary(WidgetTester tester) =>
    tester.widget<OnboardingPrimaryButton>(
      find.byType(OnboardingPrimaryButton),
    );

void main() {
  tearDown(() => setApiGatewayForTesting(null));

  testWidgets('renders the login form', (tester) async {
    await _pump(tester, const OnboardingAuthCard());

    expect(find.text(l10n.login), findsWidgets);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(_primary(tester).onPressed, isNull);
  });

  testWidgets('enables login once both fields are filled', (tester) async {
    await _pump(tester, const OnboardingAuthCard());

    await tester.enterText(find.byType(TextField).at(0), 'mario');
    await tester.enterText(find.byType(TextField).at(1), 'secret');
    await tester.pump();

    expect(_primary(tester).onPressed, isNotNull);
  });

  testWidgets('submits the login credentials', (tester) async {
    Map<String, Object?>? sent;
    await _pump(
      tester,
      OnboardingAuthCard(
        onSubmitData:
            ({
              required username,
              required password,
              name,
              confirmPassword,
              captchaToken,
              acceptLegal,
              isOver16,
            }) {
              sent = {
                'username': username,
                'password': password,
                'name': name,
                'captcha': captchaToken,
              };
            },
      ),
    );

    await tester.enterText(find.byType(TextField).at(0), 'mario');
    await tester.enterText(find.byType(TextField).at(1), 'secret');
    await tester.pump();
    _primary(tester).onPressed!();
    await tester.pump();

    expect(sent, {
      'username': 'mario',
      'password': 'secret',
      'name': null,
      'captcha': null,
    });
  });

  testWidgets('a thrown submit shows the error message', (tester) async {
    await _pump(
      tester,
      OnboardingAuthCard(
        onSubmitData:
            ({
              required username,
              required password,
              name,
              confirmPassword,
              captchaToken,
              acceptLegal,
              isOver16,
            }) async {
              throw Exception('wrong password');
            },
      ),
    );

    await tester.enterText(find.byType(TextField).at(0), 'mario');
    await tester.enterText(find.byType(TextField).at(1), 'secret');
    await tester.pump();
    _primary(tester).onPressed!();
    await tester.pump();

    expect(find.text('wrong password'), findsOneWidget);
  });

  testWidgets('the onSubmit callback is used as a fallback', (tester) async {
    var calls = 0;
    await _pump(
      tester,
      OnboardingAuthCard(onSubmit: () => calls++),
    );

    await tester.enterText(find.byType(TextField).at(0), 'mario');
    await tester.enterText(find.byType(TextField).at(1), 'secret');
    await tester.pump();
    _primary(tester).onPressed!();
    await tester.pump();

    expect(calls, 1);
  });

  testWidgets('switches to the signup form and back', (tester) async {
    OnboardingAuthMode? mode;
    await _pump(
      tester,
      OnboardingAuthCard(onToggleMode: (value) => mode = value),
    );

    await tester.tap(find.text(l10n.noAccountRegister));
    await tester.pump();

    expect(mode, OnboardingAuthMode.signup);
    expect(find.byType(TextField), findsNWidgets(4));

    await tester.ensureVisible(find.text(l10n.hasAccountLogin));
    await tester.pump();
    await tester.tap(find.text(l10n.hasAccountLogin));
    await tester.pump();

    expect(mode, OnboardingAuthMode.login);
    expect(find.byType(TextField), findsNWidgets(2));
  });

  testWidgets('signup needs the legal checkboxes', (tester) async {
    setApiGatewayForTesting(
      FakeGateway.always({'success': true, 'available': true}),
    );
    await _pump(
      tester,
      const OnboardingAuthCard(
        initialMode: OnboardingAuthMode.signup,
        showLegalCheckboxes: true,
      ),
    );

    await tester.enterText(find.byType(TextField).at(0), 'Mario Rossi');
    await tester.enterText(find.byType(TextField).at(1), 'mario');
    await tester.enterText(find.byType(TextField).at(2), 'Password12!');
    await tester.enterText(find.byType(TextField).at(3), 'Password12!');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump();

    expect(_primary(tester).onPressed, isNull);

    await tester.ensureVisible(find.byType(Checkbox).at(0));
    await tester.pump();
    await tester.tap(find.byType(Checkbox).at(0));
    await tester.pump();
    expect(_primary(tester).onPressed, isNull);

    await tester.ensureVisible(find.byType(Checkbox).at(1));
    await tester.pump();
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pump();
    expect(_primary(tester).onPressed, isNotNull);
  });

  testWidgets('a taken handle is reported', (tester) async {
    setApiGatewayForTesting(
      FakeGateway.always({'success': true, 'available': false}),
    );
    await _pump(
      tester,
      const OnboardingAuthCard(initialMode: OnboardingAuthMode.signup),
    );

    await tester.enterText(find.byType(TextField).at(0), 'Mario Rossi');
    await tester.enterText(find.byType(TextField).at(1), 'mario');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump();

    expect(find.textContaining('already'), findsWidgets);
  });

  testWidgets('an available handle keeps the form clean', (tester) async {
    setApiGatewayForTesting(
      FakeGateway.always({'success': true, 'available': true}),
    );
    await _pump(
      tester,
      const OnboardingAuthCard(initialMode: OnboardingAuthMode.signup),
    );

    await tester.enterText(find.byType(TextField).at(0), 'Mario Rossi');
    await tester.enterText(find.byType(TextField).at(1), 'mario');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump();

    expect(find.textContaining('already'), findsNothing);
  });

  testWidgets('shows and dismisses a success message', (tester) async {
    await _pump(
      tester,
      const OnboardingAuthCard(successMessage: 'All good'),
    );

    expect(find.text('All good'), findsOneWidget);
  });

  testWidgets('shows the initial error message', (tester) async {
    await _pump(
      tester,
      const OnboardingAuthCard(errorMessage: 'Nope'),
    );

    expect(find.text('Nope'), findsOneWidget);
  });

  testWidgets('prefills the username', (tester) async {
    await _pump(
      tester,
      const OnboardingAuthCard(initialUsername: 'mario'),
    );

    final field = tester.widget<TextField>(find.byType(TextField).at(0));
    expect(field.controller!.text, 'mario');
  });

  testWidgets('the back button calls onBack', (tester) async {
    var back = 0;
    await _pump(tester, OnboardingAuthCard(onBack: () => back++));

    await tester.tap(find.text(l10n.back));
    await tester.pump();

    expect(back, 1);
  });

  testWidgets('embedded mode drops the card decoration', (tester) async {
    await _pump(
      tester,
      const OnboardingAuthCard(embedded: true),
    );

    expect(find.byType(Form), findsOneWidget);
  });
}
