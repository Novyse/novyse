import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/app_localizations_en.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/pages/onboarding/signup.dart';

final en = AppLocalizationsEn();

Future<void> pumpSignup(WidgetTester tester) async {
  final router = GoRouter(
    initialLocation: '/signup',
    routes: [
      GoRoute(path: '/signup', builder: (context, state) => const SignupPage()),
      GoRoute(
        path: '/welcome',
        builder: (context, state) => const Scaffold(body: Text('welcome')),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const Scaffold(body: Text('login')),
      ),
    ],
  );

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  testWidgets('renders the signup card', (tester) async {
    await pumpSignup(tester);

    expect(find.text(en.createAccount), findsOneWidget);
    expect(find.text(en.signupSubtitle), findsOneWidget);
    expect(find.text(en.confirmPassword), findsOneWidget);

    final fields = tester.widgetList<EditableText>(find.byType(EditableText));
    expect(fields, hasLength(4));
  });

  testWidgets('contains the legal and age consents', (tester) async {
    await pumpSignup(tester);

    expect(find.text(en.acceptLegal), findsOneWidget);
    expect(find.text(en.atLeastSixteen), findsOneWidget);
  });

  testWidgets('back navigates to the welcome page', (tester) async {
    await pumpSignup(tester);

    final back = find.text(en.back);
    await tester.ensureVisible(back);
    await tester.tap(back);
    await tester.pumpAndSettle();

    expect(find.text('welcome'), findsOneWidget);
  });

  testWidgets('the mode toggle navigates to the login page', (tester) async {
    await pumpSignup(tester);

    final toggle = find.text(en.hasAccountLogin);
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(find.text('login'), findsOneWidget);
  });
}
