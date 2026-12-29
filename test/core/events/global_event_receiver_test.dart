import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/auth/onboarding_manager.dart';
import 'package:novyse/core/comms/comms_controller.dart';
import 'package:novyse/core/comms/comms_state.dart';
import 'package:novyse/core/comms/devices/comms_devices_controller.dart';
import 'package:novyse/core/comms/devices/comms_devices_state.dart';
import 'package:novyse/core/events/event_bus.dart';
import 'package:novyse/core/events/events.dart';
import 'package:novyse/core/events/global_event_receiver.dart';
import 'package:novyse/core/router/router.dart';
import 'package:novyse/core/settings/settings_controller.dart';
import 'package:novyse/core/stores/app/network_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuth extends OnboardingManager {
  _FakeAuth(super.initial);

  int logoutCalls = 0;

  @override
  Future<void> logout() async {
    logoutCalls++;
    state = false;
  }
}

class _StubSettings extends SettingsController {
  @override
  Map<String, Object?> build() => const <String, Object?>{};

  @override
  Future<bool> set(String settingKey, Object? value) async => true;
}

class _StubNetwork extends NetworkNotifier {
  @override
  NetworkState build() => const NetworkState(isConnected: true);
}

class _StubDevices extends CommsDevicesNotifier {
  @override
  CommsDevicesState build() => const CommsDevicesState();

  @override
  Stream<void> get deviceChanges => const Stream<void>.empty();

  @override
  Future<void> refresh() async {}

  @override
  Future<bool> setAudioInput(String id) async => true;

  @override
  Future<bool> setAudioOutput(String id) async => true;

  @override
  Future<bool> setVideoInput(String id) async => true;
}

class _Comms extends CommsNotifier {
  @override
  CommsState build() => const CommsState();
}

GoRouter _router({String initial = '/chats'}) {
  final router = GoRouter(
    initialLocation: initial,
    routes: [
      GoRoute(
        path: '/chats',
        builder: (context, state) => const Scaffold(body: Text('chats page')),
      ),
      GoRoute(
        path: '/welcome',
        builder: (context, state) =>
            const Scaffold(body: Text('welcome page')),
      ),
      GoRoute(
        path: '/updateRequired',
        builder: (context, state) => Scaffold(
          body: Text(
            'update:${state.uri.queryParameters['minVersion'] ?? ''}',
          ),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  return router;
}

Future<void> _pumpReceiver(
  WidgetTester tester, {
  required _FakeAuth auth,
  required GoRouter router,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith((ref) => auth),
        routerProvider.overrideWithValue(router),
        settingsControllerProvider.overrideWith(_StubSettings.new),
        networkProvider.overrideWith(_StubNetwork.new),
        commsDevicesProvider.overrideWith(_StubDevices.new),
        commsProvider.overrideWith(_Comms.new),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        builder: (context, child) =>
            GlobalEventReceiver(child: child ?? const SizedBox.shrink()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('renders child', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: GlobalEventReceiver(child: Text('hi')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('hi'), findsOneWidget);
  });

  testWidgets('logs out once per burst and ignores debounced duplicates', (
    tester,
  ) async {
    final auth = _FakeAuth(true);
    final router = _router();
    await _pumpReceiver(tester, auth: auth, router: router);
    expect(find.text('chats page'), findsOneWidget);

    eventBus
      ..emit(const InvalidSessionEvent(reason: 'expired'))
      ..emit(const InvalidSessionEvent(reason: 'expired'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    await tester.pumpAndSettle();

    expect(auth.logoutCalls, 1);
    expect(auth.state, isFalse);
    expect(find.text('welcome page'), findsOneWidget);

    // A duplicate right after logout is still inside the debounce window.
    eventBus.emit(const InvalidSessionEvent(reason: 'expired'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    await tester.pumpAndSettle();
    expect(auth.logoutCalls, 1);
  });

  testWidgets('an invalid session while logged out does nothing', (
    tester,
  ) async {
    final auth = _FakeAuth(false);
    final router = _router();
    await _pumpReceiver(tester, auth: auth, router: router);
    expect(find.text('chats page'), findsOneWidget);

    eventBus.emit(const InvalidSessionEvent());
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    await tester.pumpAndSettle();

    expect(auth.logoutCalls, 0);
    expect(find.text('chats page'), findsOneWidget);
  });

  testWidgets('client update required opens the update page', (tester) async {
    final auth = _FakeAuth(false);
    final router = _router();
    await _pumpReceiver(tester, auth: auth, router: router);

    eventBus.emit(const ClientUpdateRequiredEvent(minVersion: '2.0.0+1'));
    await tester.pumpAndSettle();
    expect(find.text('update:2.0.0+1'), findsOneWidget);

    eventBus.emit(const ClientUpdateRequiredEvent());
    await tester.pumpAndSettle();
    expect(find.text('update:'), findsOneWidget);
  });

  testWidgets('disposing the receiver stops listening', (tester) async {
    final auth = _FakeAuth(false);
    final router = _router();
    await _pumpReceiver(tester, auth: auth, router: router);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();

    eventBus.emit(const ClientUpdateRequiredEvent(minVersion: '9.9.9'));
    await tester.pumpAndSettle();
    expect(find.text('update:9.9.9'), findsNothing);
  });
}
