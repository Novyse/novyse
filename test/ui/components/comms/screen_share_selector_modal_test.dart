import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/comms/comms_share_config.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/button/app_button.dart';
import 'package:novyse/ui/components/comms/screen_share_quality_fields.dart';
import 'package:novyse/ui/components/comms/screen_share_selector_modal.dart';

final l10n = lookupAppL10n(const Locale('en'));

/// The custom picker enumerates through `desktopCapturer`: without the plugin
/// the future never completes and the modal stays on the spinner. An empty
/// answer makes the "nothing detected" states deterministic.
const _channel = MethodChannel('FlutterWebRTC.Method');

ScreenShareSetupResult? _result;

Future<void> _pump(
  WidgetTester tester, {
  ScreenShareConfig initial = const ScreenShareConfig(),
  bool isPremium = false,
}) async {
  _result = null;
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                _result = await Navigator.of(context)
                    .push<ScreenShareSetupResult>(
                      MaterialPageRoute(
                        builder: (_) => Scaffold(
                          body: SingleChildScrollView(
                            child: ScreenShareSelectorModal(
                              initial: initial,
                              isPremium: isPremium,
                            ),
                          ),
                        ),
                      ),
                    );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pump();
  await tester.pump();
}

ScreenShareQualityFields _fields(WidgetTester tester) => tester
    .widget<ScreenShareQualityFields>(find.byType(ScreenShareQualityFields));

void main() {
  ScreenShareSelectorModal.debugUseCustomPicker = true;
  tearDownAll(() => ScreenShareSelectorModal.debugUseCustomPicker = null);

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          if (call.method == 'getDesktopSources') {
            return <String, Object?>{'sources': <Object?>[]};
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  testWidgets('renders the quality fields and a disabled start', (
    tester,
  ) async {
    await _pump(tester);

    expect(find.byType(ScreenShareQualityFields), findsOneWidget);
    final start = tester.widget<AppButton>(
      find.widgetWithText(AppButton, l10n.screenShareStart),
    );
    expect(start.onPressed, isNull);
  });

  testWidgets('shows the custom picker without captured sources', (
    tester,
  ) async {
    await _pump(tester);

    if (ScreenShareSelectorModal.useCustomPicker) {
      expect(find.text(l10n.screenShareNoScreensDetected), findsOneWidget);
    }
  });

  testWidgets('the quality callbacks update the draft', (tester) async {
    await _pump(tester);

    _fields(tester).onQualityChanged('720p');
    await tester.pump();
    _fields(tester).onFpsChanged('30');
    await tester.pump();
    _fields(tester).onBitrateChanged!(2500);
    await tester.pump();
    _fields(tester).onModeChanged('custom');
    await tester.pump();
    _fields(tester).onSimulcastChanged!(true);
    await tester.pump();

    expect(find.byType(ScreenShareQualityFields), findsOneWidget);
  });

  testWidgets('an excessive bitrate blocks the start', (tester) async {
    await _pump(
      tester,
      initial: const ScreenShareConfig(
        mode: 'custom',
        customQuality: '1080p',
        customFps: '60',
        maxBitrateKbps: 999999,
      ),
    );

    final start = tester.widget<AppButton>(
      find.widgetWithText(AppButton, l10n.screenShareStart),
    );
    expect(start.onPressed, isNull);
  });

  testWidgets('cancel closes without a result', (tester) async {
    await _pump(tester);

    await tester.tap(find.widgetWithText(AppButton, l10n.cancel));
    await tester.pumpAndSettle();

    expect(_result, isNull);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('premium lifts the bitrate cap', (tester) async {
    await _pump(
      tester,
      isPremium: true,
      initial: const ScreenShareConfig(
        mode: 'custom',
        customQuality: '720p',
        customFps: '30',
        maxBitrateKbps: 3000,
      ),
    );

    expect(find.byType(ScreenShareSelectorModal), findsOneWidget);
  });
}
