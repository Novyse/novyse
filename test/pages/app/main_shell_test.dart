import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/auth/onboarding_manager.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/router/router.dart';
import 'package:novyse/pages/app/adaptive.dart';
import 'package:novyse/pages/app/chat_list_page.dart';
import 'package:novyse/pages/app/main_shell.dart';
import 'package:novyse/ui/components/floating/floating_style.dart';
import 'package:novyse/ui/components/huge_icon.dart';
import 'package:novyse/ui/components/layout/pane_resizer.dart';

Future<GoRouter> _pumpApp(
  WidgetTester tester, {
  bool loggedIn = true,
  Size size = const Size(420, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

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

Finder _tabIcon(int index) => find
    .byWidgetPredicate(
      (widget) =>
          widget is AppHugeIcon && widget.size == FloatingConsts.tabIconSize,
    )
    .at(index);

Future<void> _systemBack(WidgetTester tester) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    SystemChannels.navigation.codec.encodeMethodCall(
      const MethodCall('popRoute'),
    ),
    (_) {},
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a logged in user starts on the chats tab', (tester) async {
    final router = await _pumpApp(tester);

    expect(find.byType(HomeShell), findsOneWidget);
    expect(find.byType(ChatListPage), findsOneWidget);
    expect(_path(router), '/chats');
  });

  testWidgets('the tab bar opens settings', (tester) async {
    final router = await _pumpApp(tester);

    await tester.tap(_tabIcon(1));
    await tester.pumpAndSettle();

    expect(_path(router), '/settings');
  });

  testWidgets('the tab bar opens the profile', (tester) async {
    final router = await _pumpApp(tester);

    await tester.tap(_tabIcon(2));
    await tester.pumpAndSettle();

    expect(_path(router), '/profile');
  });

  testWidgets('the tab bar comes back to chats', (tester) async {
    final router = await _pumpApp(tester);
    await tester.tap(_tabIcon(1));
    await tester.pumpAndSettle();

    await tester.tap(_tabIcon(0));
    await tester.pumpAndSettle();

    expect(_path(router), '/chats');
  });

  testWidgets('system back from a root tab returns to chats', (tester) async {
    final router = await _pumpApp(tester);
    await tester.tap(_tabIcon(2));
    await tester.pumpAndSettle();
    expect(_path(router), '/profile');

    await _systemBack(tester);

    expect(_path(router), '/chats');
  });

  testWidgets('system back on the chat tab does not change the route', (
    tester,
  ) async {
    final router = await _pumpApp(tester);

    await _systemBack(tester);

    expect(_path(router), '/chats');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the scope exposes the tab controller', (tester) async {
    await _pumpApp(tester);

    final controller = HomeTabControllerScope.maybeOf(
      tester.element(find.byType(HomeTabBarView)),
    );

    expect(controller, isNotNull);
    expect(controller!.length, 3);
    expect(controller.index, 0);
  });

  testWidgets('a wide layout shows the empty detail pane', (tester) async {
    await _pumpApp(tester, size: const Size(1400, 900));

    expect(find.byType(EmptyDetailPane), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(EmptyDetailPane),
        matching: find.byType(Text),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a wide layout resizes the master pane', (tester) async {
    await _pumpApp(tester, size: const Size(1400, 900));

    expect(tester.getSize(find.byType(HomeTabBarView)).width, kMasterPaneWidth);

    await tester.drag(find.byType(PaneResizer), const Offset(40, 0));
    await tester.pumpAndSettle();

    expect(tester.getSize(find.byType(HomeTabBarView)).width, closeTo(400, 1));
  });

  testWidgets('HomeShell.isWide follows the master-detail breakpoint', (
    tester,
  ) async {
    await _pumpApp(tester, size: const Size(1400, 900));
    final context = tester.element(find.byType(HomeShell));
    expect(HomeShell.isWide(context), isTrue);

    await _pumpApp(tester, size: const Size(420, 900));
    final narrow = tester.element(find.byType(HomeShell));
    expect(HomeShell.isWide(narrow), isFalse);
  });

  testWidgets('swiping to the next tab syncs the route', (tester) async {
    final router = await _pumpApp(tester);

    await tester.drag(find.byType(HomeTabBarView), const Offset(-400, 0));
    await tester.pumpAndSettle();

    expect(_path(router), '/settings');
  });

  testWidgets('a deep link to settings selects the settings tab', (
    tester,
  ) async {
    final router = await _pumpApp(tester);

    router.go('/settings');
    await tester.pumpAndSettle();

    final controller = HomeTabControllerScope.maybeOf(
      tester.element(find.byType(HomeTabBarView)),
    );
    expect(controller?.index, 1);
    expect(_path(router), '/settings');
  });
}
