import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/ui/components/huge_icon.dart';
import 'package:novyse/ui/components/onboarding/onboarding_auth_card.dart';
import 'package:novyse/ui/components/onboarding/onboarding_primary_button.dart';

import '../../../helpers/fake_gateway.dart';

final l10n = lookupAppL10n(const Locale('en'));

Future<void> _pump(WidgetTester tester, OnboardingAuthCard card) async {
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

Finder _statusCloseIcon() => find.byWidgetPredicate(
  (widget) =>
      widget is AppHugeIcon &&
      widget.icon == HugeIcons.strokeRoundedCancel01,
);

void main() {
  tearDown(() => setApiGatewayForTesting(null));

  testWidgets('an invalid handle keeps the availability check idle', (
    tester,
  ) async {
    setApiGatewayForTesting(
      FakeGateway.always({'success': true, 'available': true}),
    );
    await _pump(
      tester,
      const OnboardingAuthCard(initialMode: OnboardingAuthMode.signup),
    );

    await tester.enterText(find.byType(TextField).at(1), 'x');
    await tester.pump(const Duration(milliseconds: 700));

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is AppHugeIcon &&
            widget.icon == HugeIcons.strokeRoundedCheckmarkCircle02,
      ),
      findsNothing,
    );
  });

  testWidgets('an offline availability check shows the error', (tester) async {
    setApiGatewayForTesting(FakeGateway.offline());
    await _pump(
      tester,
      const OnboardingAuthCard(initialMode: OnboardingAuthMode.signup),
    );

    await tester.enterText(find.byType(TextField).at(1), 'mario');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump();

    expect(find.text(l10n.availabilityError), findsOneWidget);
  });

  testWidgets('didUpdateWidget refreshes messages and prefilled username', (
    tester,
  ) async {
    await _pump(
      tester,
      const OnboardingAuthCard(
        successMessage: 'First success',
        errorMessage: 'First error',
        initialUsername: 'mario',
      ),
    );
    expect(find.text('First success'), findsOneWidget);
    expect(find.text('First error'), findsOneWidget);

    await _pump(
      tester,
      const OnboardingAuthCard(
        successMessage: 'Second success',
        errorMessage: 'Second error',
        initialUsername: 'luigi',
      ),
    );

    expect(find.text('First success'), findsNothing);
    expect(find.text('Second success'), findsOneWidget);
    expect(find.text('First error'), findsNothing);
    expect(find.text('Second error'), findsOneWidget);
    final username = tester.widget<TextField>(find.byType(TextField).at(0));
    expect(username.controller!.text, 'luigi');
  });

  testWidgets('a success message can be dismissed', (tester) async {
    await _pump(
      tester,
      const OnboardingAuthCard(successMessage: 'All good'),
    );

    expect(find.text('All good'), findsOneWidget);
    await tester.tap(_statusCloseIcon());
    await tester.pump();

    expect(find.text('All good'), findsNothing);
  });

  testWidgets('a submit error can be dismissed', (tester) async {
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

    await tester.tap(_statusCloseIcon());
    await tester.pump();
    expect(find.text('wrong password'), findsNothing);
  });

  testWidgets('the back button falls back to maybePop', (tester) async {
    await _pump(tester, const OnboardingAuthCard());

    await tester.tap(find.text(l10n.back));
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('signup passes the confirmation and submits with the keyboard', (
    tester,
  ) async {
    setApiGatewayForTesting(
      FakeGateway.always({'success': true, 'available': true}),
    );
    Map<String, Object?>? sent;
    await _pump(
      tester,
      OnboardingAuthCard(
        initialMode: OnboardingAuthMode.signup,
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
                'name': name,
                'username': username,
                'password': password,
                'confirm': confirmPassword,
                'acceptLegal': acceptLegal,
                'isOver16': isOver16,
              };
            },
      ),
    );

    await tester.enterText(find.byType(TextField).at(0), 'Mario Rossi');
    await tester.enterText(find.byType(TextField).at(1), 'mario');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump();
    await tester.enterText(find.byType(TextField).at(2), 'Password12!');
    await tester.enterText(find.byType(TextField).at(3), 'Password12!');
    await tester.pump();

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(sent, {
      'name': 'Mario Rossi',
      'username': 'mario',
      'password': 'Password12!',
      'confirm': 'Password12!',
      'acceptLegal': false,
      'isOver16': false,
    });
  });

  testWidgets('the privacy policy link opens the legal overlay', (
    tester,
  ) async {
    await _pump(
      tester,
      const OnboardingAuthCard(
        initialMode: OnboardingAuthMode.signup,
        showLegalCheckboxes: true,
      ),
    );

    await tester.ensureVisible(find.text(l10n.privacyPolicy));
    await tester.pump();
    await tester.tap(find.text(l10n.privacyPolicy));
    await tester.pump();

    expect(find.text(l10n.settingsItemPrivacyPolicyTitle), findsOneWidget);
  });

  testWidgets('the terms link opens the legal overlay', (tester) async {
    await _pump(
      tester,
      const OnboardingAuthCard(
        initialMode: OnboardingAuthMode.signup,
        showLegalCheckboxes: true,
      ),
    );

    await tester.ensureVisible(find.text(l10n.termsOfService));
    await tester.pump();
    await tester.tap(find.text(l10n.termsOfService));
    await tester.pump();

    expect(find.text(l10n.settingsItemTermsTitle), findsOneWidget);
  });

  testWidgets('the OPAQUE link launches the external site', (tester) async {
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call);
      return true;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );

    await _pump(tester, const OnboardingAuthCard());
    await tester.tap(find.text('OPAQUE'));
    await tester.pump();

    expect(calls, isNotEmpty);
  });
}
