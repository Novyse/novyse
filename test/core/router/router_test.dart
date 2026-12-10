import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/auth/onboarding_manager.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/router/router.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/pages/onboarding/welcome.dart';
import 'package:novyse/pages/update_required.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<GoRouter> _pump(WidgetTester tester, {required bool loggedIn}) async {
  final container = ProviderContainer(
    overrides: [
      authProvider.overrideWith((ref) => OnboardingManager(loggedIn)),
    ],
  );
  addTearDown(container.dispose);

  final router = container.read(routerProvider);
  addTearDown(router.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        localizationsDelegates: localizationsDelegates,
        supportedLocales: supportedLocales,
        locale: const Locale('en'),
        routerConfig: router,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  return router;
}

String _path(GoRouter router) =>
    router.routerDelegate.currentConfiguration.uri.path;

Future<void> _go(WidgetTester tester, GoRouter router, String location) async {
  router.go(location);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    db = AppDatabase.instance;
  });

  const connectivity = MethodChannel('dev.fluttercommunity.plus/connectivity');
  const connectivityStatus = MethodChannel(
    'dev.fluttercommunity.plus/connectivity_status',
  );

  setUp(() async {
    await db.initialize(inMemory: true);
    // The auth pages read the network store, which asks connectivity_plus.
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      connectivity,
      (call) async => <String>['wifi'],
    );
    messenger.setMockMethodCallHandler(
      connectivityStatus,
      (call) async => null,
    );
  });

  tearDown(() async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(connectivity, null);
    messenger.setMockMethodCallHandler(connectivityStatus, null);
    if (db.isOpen) await db.close();
  });

  testWidgets('a guest starts on the welcome page', (tester) async {
    final router = await _pump(tester, loggedIn: false);

    expect(_path(router), '/welcome');
    expect(find.byType(WelcomePage), findsOneWidget);
  });

  testWidgets('a guest on a private path is sent to welcome', (tester) async {
    final router = await _pump(tester, loggedIn: false);

    await _go(tester, router, '/chats');

    expect(_path(router), '/welcome');
  });

  testWidgets('a logged in user leaves the auth pages', (tester) async {
    final router = await _pump(tester, loggedIn: true);

    await _go(tester, router, '/login');
    expect(_path(router), '/chats');

    await _go(tester, router, '/signup');
    expect(_path(router), '/chats');

    // The auth pages were built and replaced: unmount so their timers are
    // cancelled, then wait in real time for any async timer they started.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('the login page receives the signed-up marker', (tester) async {
    final router = await _pump(tester, loggedIn: false);

    await _go(tester, router, '/login?signedup=true&username=bob');

    expect(_path(router), '/login');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the update page bypasses the guard for a guest', (tester) async {
    final router = await _pump(tester, loggedIn: false);

    await _go(tester, router, '/updateRequired?minVersion=1.2.3');

    expect(_path(router), '/updateRequired');
    expect(find.byType(UpdateRequiredPage), findsOneWidget);
  });

  testWidgets('a chat path without a sub is normalised to zero', (
    tester,
  ) async {
    final router = await _pump(tester, loggedIn: true);

    await _go(tester, router, '/chats/abc');

    expect(_path(router), '/chats/abc/0');
  });

  testWidgets('the overview path is normalised to sub zero', (tester) async {
    final router = await _pump(tester, loggedIn: true);

    await _go(tester, router, '/chats/abc/overview');

    expect(_path(router), '/chats/abc/0/overview');
  });

  testWidgets('a chat path keeps its query string', (tester) async {
    final router = await _pump(tester, loggedIn: true);

    await _go(tester, router, '/chats/abc?message=5');

    expect(
      router.routerDelegate.currentConfiguration.uri.toString(),
      '/chats/abc/0?message=5',
    );
  });
}
