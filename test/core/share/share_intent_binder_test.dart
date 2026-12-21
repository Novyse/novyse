import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/router/router.dart';
import 'package:novyse/core/share/incoming_share_store.dart';
import 'package:novyse/core/share/share_intent_binder.dart';
import 'package:novyse/core/utils/platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const messagesChannel = MethodChannel('receive_sharing_intent/messages');
  const eventsChannelName = 'receive_sharing_intent/events-media';
  const eventsChannel = MethodChannel(eventsChannelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  String? initialResponse;
  Object? initialError;
  bool resetThrows = false;
  int resetCalls = 0;
  int eventListens = 0;

  GoRouter buildRouter({String initial = '/welcome'}) {
    final router = GoRouter(
      initialLocation: initial,
      routes: [
        GoRoute(
          path: '/welcome',
          builder: (context, state) =>
              const ShareIntentBinder(child: Scaffold(body: Text('welcome page'))),
        ),
        GoRoute(
          path: '/chats',
          builder: (context, state) =>
              const ShareIntentBinder(child: Scaffold(body: Text('chats page'))),
        ),
        GoRoute(
          path: '/chats/:chatUUID/:subID',
          builder: (context, state) =>
              const ShareIntentBinder(child: Scaffold(body: Text('detail page'))),
        ),
      ],
    );
    addTearDown(router.dispose);
    return router;
  }

  Future<ProviderContainer> pumpBinder(
    WidgetTester tester, {
    String initialLocation = '/welcome',
  }) async {
    final router = buildRouter(initial: initialLocation);
    final container = ProviderContainer(
      overrides: [routerProvider.overrideWithValue(router)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> emitMedia(
    WidgetTester tester,
    List<Map<String, Object?>> media,
  ) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      eventsChannelName,
      const StandardMethodCodec().encodeSuccessEnvelope(jsonEncode(media)),
      (_) {},
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  setUp(() {
    debugOverridePlatform = AppPlatform.mobile;
    initialResponse = null;
    initialError = null;
    resetThrows = false;
    resetCalls = 0;
    eventListens = 0;

    messenger.setMockMethodCallHandler(messagesChannel, (call) async {
      if (call.method == 'getInitialMedia') {
        if (initialError != null) throw initialError!;
        return initialResponse;
      }
      if (call.method == 'reset') {
        resetCalls++;
        if (resetThrows) throw PlatformException(code: 'reset-failed');
        initialResponse = null;
        return null;
      }
      return null;
    });
    messenger.setMockMethodCallHandler(eventsChannel, (call) async {
      if (call.method == 'listen') eventListens++;
      return null;
    });
  });

  tearDown(() {
    debugOverridePlatform = null;
    messenger.setMockMethodCallHandler(messagesChannel, null);
    messenger.setMockMethodCallHandler(eventsChannel, null);
  });

  testWidgets('renders child on desktop without touching the plugin', (
    tester,
  ) async {
    debugOverridePlatform = null;
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: ShareIntentBinder(child: Text('hi')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('hi'), findsOneWidget);
    expect(resetCalls, 0);
    expect(eventListens, 0);
  });

  testWidgets('cold start stores the shared text and opens the chat list', (
    tester,
  ) async {
    initialResponse = jsonEncode([
      {'path': 'shared text', 'type': 'text'},
    ]);

    final container = await pumpBinder(tester);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    final pending = container.read(incomingShareProvider);
    expect(pending.text, 'shared text');
    expect(pending.files, isEmpty);
    expect(resetCalls, greaterThanOrEqualTo(1));
    expect(find.text('chats page'), findsOneWidget);
    expect(eventListens, greaterThanOrEqualTo(1));
  });

  testWidgets('warm start shares, ignores empty payloads and survives errors', (
    tester,
  ) async {
    final container = await pumpBinder(tester);
    expect(find.text('welcome page'), findsOneWidget);
    expect(container.read(incomingShareProvider).isEmpty, isTrue);

    await emitMedia(tester, [
      {'path': 'warm text', 'type': 'text'},
    ]);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(container.read(incomingShareProvider).text, 'warm text');
    expect(find.text('chats page'), findsOneWidget);
    final resetsAfterWarm = resetCalls;

    await emitMedia(tester, const []);
    expect(resetCalls, resetsAfterWarm);
    expect(container.read(incomingShareProvider).text, 'warm text');

    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      eventsChannelName,
      const StandardMethodCodec().encodeErrorEnvelope(
        code: 'stream-failed',
        message: 'boom',
      ),
      (_) {},
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(container.read(incomingShareProvider).text, 'warm text');
  });

  testWidgets('a failing initial read still starts the warm listener', (
    tester,
  ) async {
    initialError = PlatformException(code: 'initial-failed');
    final container = await pumpBinder(tester);
    await tester.pump(const Duration(milliseconds: 50));

    expect(container.read(incomingShareProvider).isEmpty, isTrue);
    expect(find.text('welcome page'), findsOneWidget);
    expect(eventListens, greaterThanOrEqualTo(1));

    await emitMedia(tester, [
      {'path': 'from stream', 'type': 'text'},
    ]);
    expect(container.read(incomingShareProvider).text, 'from stream');
  });

  testWidgets('a failing reset aborts the cold share but keeps listening', (
    tester,
  ) async {
    initialResponse = jsonEncode([
      {'path': 'never stored', 'type': 'text'},
    ]);
    resetThrows = true;

    final container = await pumpBinder(tester);
    await tester.pump(const Duration(milliseconds: 50));

    expect(container.read(incomingShareProvider).isEmpty, isTrue);
    expect(find.text('welcome page'), findsOneWidget);
    expect(eventListens, greaterThanOrEqualTo(1));
  });

  testWidgets('a share received inside a chat returns to the chat list', (
    tester,
  ) async {
    initialResponse = jsonEncode([
      {'path': 'https://example.test/item', 'type': 'url'},
    ]);

    final container = await pumpBinder(tester, initialLocation: '/chats/chat-1/2');
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    expect(
      container.read(incomingShareProvider).text,
      'https://example.test/item',
    );
    expect(find.text('chats page'), findsOneWidget);
  });

  testWidgets('a share on the chat list keeps the current route', (
    tester,
  ) async {
    initialResponse = jsonEncode([
      {'path': 'stays', 'type': 'text'},
    ]);

    final container = await pumpBinder(tester, initialLocation: '/chats');
    await tester.pump(const Duration(milliseconds: 50));

    expect(container.read(incomingShareProvider).text, 'stays');
    expect(find.text('chats page'), findsOneWidget);
  });
}
