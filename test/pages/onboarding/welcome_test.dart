import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/pages/onboarding/welcome.dart';

void main() {
  group('WelcomePage', () {
    testWidgets('renders scan QR text and buttons in English', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            localizationsDelegates: localizationsDelegates,
            supportedLocales: supportedLocales,
            locale: Locale('en'),
            home: WelcomePage(),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Welcome'), findsOneWidget);
      expect(find.text('Scan the QR code to log in'), findsOneWidget);
      expect(find.text('Register'), findsOneWidget);
      expect(find.text('Log in'), findsOneWidget);
    });

    testWidgets('renders the compact layout on a narrow viewport', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(520, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            localizationsDelegates: localizationsDelegates,
            supportedLocales: supportedLocales,
            locale: Locale('en'),
            home: WelcomePage(),
          ),
        ),
      );

      await tester.pump();

      expect(find.text('Welcome'), findsOneWidget);
      expect(find.text('Register'), findsOneWidget);
      expect(find.text('Log in'), findsOneWidget);
      expect(find.text('Scan the QR code to log in'), findsNothing);
    });

    testWidgets('renders scan QR text and buttons in Italian', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            localizationsDelegates: localizationsDelegates,
            supportedLocales: supportedLocales,
            locale: Locale('it'),
            home: WelcomePage(),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Benvenuto'), findsOneWidget);
      expect(find.text('Scansiona il QR per accedere'), findsOneWidget);
      expect(find.text('Registrati'), findsOneWidget);
      expect(find.text('Accedi'), findsOneWidget);
    });

    testWidgets('compact layout buttons navigate to signup and login', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(520, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final router = _router();
      addTearDown(router.dispose);

      await tester.pumpWidget(_app(router));
      await tester.pump();

      await tester.tap(find.text('Register'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('signup page'), findsOneWidget);

      router.go('/');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Log in'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('login page'), findsOneWidget);
    });

    testWidgets('wide layout buttons navigate to signup and login', (
      tester,
    ) async {
      final router = _router();
      addTearDown(router.dispose);

      await tester.pumpWidget(_app(router));
      await tester.pump();

      await tester.tap(find.text('Register'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('signup page'), findsOneWidget);

      router.go('/');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Log in'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('login page'), findsOneWidget);
    });
  });
}

GoRouter _router() => GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(path: '/', builder: (context, state) => const WelcomePage()),
    GoRoute(
      path: '/signup',
      builder: (context, state) =>
          const Scaffold(body: Text('signup page')),
    ),
    GoRoute(
      path: '/login',
      builder: (context, state) => const Scaffold(body: Text('login page')),
    ),
  ],
);

Widget _app(GoRouter router) => ProviderScope(
  child: MaterialApp.router(
    routerConfig: router,
    localizationsDelegates: localizationsDelegates,
    supportedLocales: supportedLocales,
    locale: const Locale('en'),
  ),
);
