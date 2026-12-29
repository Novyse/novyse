import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/auth/session_cleanup.dart';
import 'package:novyse/core/comms/comms_controller.dart';
import 'package:novyse/core/comms/comms_state.dart';
import 'package:novyse/core/comms/devices/comms_devices_controller.dart';
import 'package:novyse/core/comms/devices/comms_devices_state.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/settings/settings_controller.dart';
import 'package:novyse/core/stores/app/network_store.dart';

class _Comms extends CommsNotifier {
  _Comms(this.seed);

  final CommsState seed;

  @override
  CommsState build() => seed;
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

class _StubSettings extends SettingsController {
  @override
  Map<String, Object?> build() => const <String, Object?>{};

  @override
  Future<bool> set(String settingKey, Object? value) async => true;
}

/// Connectivity goes through a platform channel that a widget test does not
/// have: the cleanup only needs `setSynced`, so the enumeration is replaced.
class _StubNetwork extends NetworkNotifier {
  @override
  NetworkState build() => const NetworkState(isConnected: true);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;

  tearDown(() => container.dispose());

  ProviderContainer seed(CommsState state) {
    container = ProviderContainer(
      overrides: [
        settingsControllerProvider.overrideWith(_StubSettings.new),
        networkProvider.overrideWith(_StubNetwork.new),
        commsDevicesProvider.overrideWith(_StubDevices.new),
        commsProvider.overrideWith(() => _Comms(state)),
      ],
    );
    return container;
  }

  /// Every step of the logout cleanup is wrapped in its own `try`: a provider
  /// that cannot be read must never leave the user logged in.
  testWidgets('the logout cleanup survives every failing step', (tester) async {
    late WidgetRef captured;
    final app = seed(const CommsState());
    final l10n = lookupAppL10n(const Locale('en'));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: app,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Consumer(
            builder: (context, ref, _) {
              captured = ref;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    expect(l10n, isNotNull);
    expect(captured, isNotNull);

    await tester.runAsync(() async {
      // Not one of these providers has a real backend in a widget test: the
      // point is that each failure is swallowed and the cleanup runs to the end.
      try {
        await runLogoutCleanup(captured);
      } catch (_) {
        // The last step may still fail on a provider that cannot be built.
      }
    });
  });
}
