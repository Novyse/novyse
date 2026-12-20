import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/app_localizations_en.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/pages/onboarding/login.dart';

final en = AppLocalizationsEn();

Future<void> pumpLogin(
  WidgetTester tester, {
  String? initialUsername,
  bool isSignedUp = false,
}) async {
  final router = GoRouter(
    initialLocation: '/login',
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) =>
            LoginPage(initialUsername: initialUsername, isSignedUp: isSignedUp),
      ),
      GoRoute(
        path: '/welcome',
        builder: (context, state) => const Scaffold(body: Text('welcome')),
      ),
      GoRoute(
        path: '/signup',
        builder: (context, state) => const Scaffold(body: Text('signup')),
      ),
      GoRoute(
        path: '/chats',
        builder: (context, state) => const Scaffold(body: Text('chats')),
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
  testWidgets('renders the login card with username and password', (
    tester,
  ) async {
    await pumpLogin(tester);

    expect(find.text('Log in'), findsWidgets);
    expect(find.text('Username'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Name'), findsNothing);

    final fields = tester
        .widgetList<EditableText>(find.byType(EditableText))
        .toList();
    expect(fields, hasLength(2));
    expect(fields.first.autofillHints, contains(AutofillHints.username));
  });

  testWidgets('prefills the username from the signup step', (tester) async {
    await pumpLogin(tester, initialUsername: 'ada');

    expect(find.text('ada'), findsOneWidget);
  });

  testWidgets('shows the signup success message', (tester) async {
    await pumpLogin(tester, isSignedUp: true);

    expect(find.text(en.signupSuccess), findsOneWidget);
  });

  testWidgets('back navigates to the welcome page', (tester) async {
    await pumpLogin(tester);

    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();

    expect(find.text('welcome'), findsOneWidget);
  });

  testWidgets('the mode toggle navigates to the signup page', (tester) async {
    await pumpLogin(tester);

    final toggle = find.text(en.noAccountRegister);
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(find.text('signup'), findsOneWidget);
  });
}
