import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/onboarding/onboarding_primary_button.dart';
import 'package:novyse/ui/components/onboarding/onboarding_secondary_button.dart';
import 'package:novyse/ui/components/onboarding/onboarding_text_field.dart';

Widget host(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: SizedBox(width: 360, child: child))),
);

void main() {
  group('OnboardingPrimaryButton', () {
    testWidgets('shows the label and forwards taps', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          OnboardingPrimaryButton(
            label: 'Continue',
            onPressed: () => taps++,
          ),
        ),
      );

      expect(find.text('Continue'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      expect(taps, 1);
    });

    testWidgets('shows a spinner and blocks taps while loading', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          OnboardingPrimaryButton(
            label: 'Continue',
            isLoading: true,
            onPressed: () => taps++,
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Continue'), findsNothing);

      await tester.tap(find.byType(FilledButton), warnIfMissed: false);
      expect(taps, 0);
    });
  });

  group('OnboardingSecondaryButton', () {
    testWidgets('shows the label and forwards taps', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          OnboardingSecondaryButton(
            label: 'Sign up',
            onPressed: () => taps++,
          ),
        ),
      );

      expect(find.text('Sign up'), findsOneWidget);
      await tester.tap(find.text('Sign up'));
      expect(taps, 1);
    });

    testWidgets('shows a spinner while loading', (tester) async {
      await tester.pumpWidget(
        host(
          const OnboardingSecondaryButton(
            label: 'Sign up',
            isLoading: true,
            onPressed: null,
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    });
  });

  group('OnboardingTextField', () {
    testWidgets('renders label, hint and forwards changes', (tester) async {
      String? changed;
      await tester.pumpWidget(
        host(
          OnboardingTextField(
            label: 'Email',
            hint: 'you@example.com',
            onChanged: (value) => changed = value,
          ),
        ),
      );

      expect(find.text('Email'), findsOneWidget);
      expect(find.text('you@example.com'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField), 'ada@example.com');

      expect(changed, 'ada@example.com');
    });

    testWidgets('toggles the password visibility', (tester) async {
      await tester.pumpWidget(
        host(
          const OnboardingTextField(
            label: 'Password',
            hint: 'secret',
            obscureText: true,
          ),
        ),
      );

      expect(
        tester.widget<EditableText>(find.byType(EditableText)).obscureText,
        isTrue,
      );

      await tester.tap(find.byType(IconButton));
      await tester.pump();

      expect(
        tester.widget<EditableText>(find.byType(EditableText)).obscureText,
        isFalse,
      );
    });

    testWidgets('validates and shows the error', (tester) async {
      final formKey = GlobalKey<FormState>();
      await tester.pumpWidget(
        host(
          Form(
            key: formKey,
            child: OnboardingTextField(
              label: 'Email',
              hint: 'you@example.com',
              validator: (value) =>
                  (value == null || value.isEmpty) ? 'Required' : null,
            ),
          ),
        ),
      );

      expect(formKey.currentState!.validate(), isFalse);
      await tester.pump();

      expect(find.text('Required'), findsOneWidget);
    });

    testWidgets('rebuilds the live suffix without recreating the field', (
      tester,
    ) async {
      final notifier = ValueNotifier<int>(0);
      addTearDown(notifier.dispose);

      await tester.pumpWidget(
        host(
          OnboardingTextField(
            label: 'Handle',
            hint: 'ada',
            liveSuffix: notifier,
            liveSuffixBuilder: () => const Icon(Icons.check),
          ),
        ),
      );

      final field = tester.widget<TextFormField>(find.byType(TextFormField));
      expect(find.byIcon(Icons.check), findsOneWidget);

      notifier.value = 1;
      await tester.pump();

      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(
        identical(
          tester.widget<TextFormField>(find.byType(TextFormField)),
          field,
        ),
        isTrue,
      );
    });

    testWidgets('supports a custom suffix icon', (tester) async {
      await tester.pumpWidget(
        host(
          const OnboardingTextField(
            label: 'Bio',
            hint: 'Write something',
            suffixIcon: Icon(Icons.tag),
          ),
        ),
      );

      expect(find.byIcon(Icons.tag), findsOneWidget);
    });
  });
}
