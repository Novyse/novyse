import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/comms/comms_controller.dart';
import 'package:novyse/core/comms/comms_state.dart';
import 'package:novyse/core/comms/devices/comms_devices_controller.dart';
import 'package:novyse/core/comms/devices/comms_devices_state.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/settings/settings_controller.dart';
import 'package:novyse/ui/components/comms/comms_volume_control.dart';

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

void main() {
  final l10n = lookupAppL10n(const Locale('en'));

  Widget app({
    required Map<String, double> volumes,
    String volKey = 'u1_s1',
  }) {
    return ProviderScope(
      overrides: [
        settingsControllerProvider.overrideWith(_StubSettings.new),
        commsDevicesProvider.overrideWith(_StubDevices.new),
        commsProvider.overrideWith(
          () => _Comms(CommsState(remoteVolumes: volumes)),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: ThemeData(brightness: Brightness.dark),
        home: Scaffold(body: CommsVolumeControl(volKey: volKey)),
      ),
    );
  }

  testWidgets('shows the stored volume as a percentage', (tester) async {
    await tester.pumpWidget(app(volumes: const {'u1_s1': 0.5}));
    await tester.pump();

    expect(find.text(l10n.commsVolume), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
  });

  testWidgets('an unknown key falls back to unity gain', (tester) async {
    await tester.pumpWidget(app(volumes: const {'other': 0.2}));
    await tester.pump();

    expect(find.text('100%'), findsOneWidget);
  });

  testWidgets('a muted track shows zero percent', (tester) async {
    await tester.pumpWidget(app(volumes: const {'u1_s1': 0}));
    await tester.pump();

    expect(find.text('0%'), findsOneWidget);
  });
}
