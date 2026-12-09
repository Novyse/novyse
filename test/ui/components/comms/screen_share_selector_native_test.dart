import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/comms/comms_share_config.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/button/app_button.dart';
import 'package:novyse/ui/components/comms/screen_share_selector_modal.dart';

/// The native-picker flow (Wayland portal, web, mobile) has no source list:
/// the preview starts empty and the only way forward is the OS picker.
void main() {
  final l10n = lookupAppL10n(const Locale('en'));

  const channel = MethodChannel('FlutterWebRTC.Method');

  setUp(() {
    ScreenShareSelectorModal.debugUseCustomPicker = false;
    // No compositor in the test host: the capture request must fail at once
    // instead of waiting for a picker that will never answer.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getDisplayMedia') {
            throw PlatformException(code: 'CANCELLED');
          }
          return null;
        });
  });

  tearDown(() {
    ScreenShareSelectorModal.debugUseCustomPicker = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  testWidgets('offers the picker and survives a failed capture', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('en'),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ScreenShareSelectorModal(
              initial: ScreenShareConfig(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text(l10n.screenSharePreview), findsOneWidget);
    expect(find.text(l10n.screenSharePickSource), findsOneWidget);

    // No native capture backend in the test host: the attempt must end in the
    // retry state, not in an exception.
    await tester.tap(find.text(l10n.screenSharePickSource));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text(l10n.screenShareCaptureFailed), findsOneWidget);
    expect(find.text(l10n.screenShareRetry), findsOneWidget);

    // Start stays disabled until a capture exists.
    final start = tester.widget<AppButton>(
      find.widgetWithText(AppButton, l10n.screenShareStart),
    );
    expect(start.onPressed, isNull);
  });
}
