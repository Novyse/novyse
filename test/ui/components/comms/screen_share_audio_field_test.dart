import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/comms/audio/share_audio.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/comms/screen_share_audio_field.dart';

final l10n = lookupAppL10n(const Locale('en'));

const _desktop = ScreenShareAudioCapabilities(
  desktop: true,
  perApp: true,
  excludesSelf: true,
);

bool _value = false;

Future<void> _pump(
  WidgetTester tester, {
  required bool enabled,
  bool desktop = true,
  ScreenShareAudioCapabilities? capabilities = _desktop,
}) async {
  _value = enabled;
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(
        body: ScreenShareAudioField(
          enabled: enabled,
          desktop: desktop,
          capabilities: capabilities,
          onChanged: (value) => _value = value,
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('desktop display explains what it captures when enabled', (
    tester,
  ) async {
    await _pump(tester, enabled: true);

    expect(find.text(l10n.screenShareIncludeAudio), findsOneWidget);
    expect(
      find.text(l10n.screenShareAudioDesktopExcludingSelf),
      findsOneWidget,
    );
  });

  testWidgets('hint follows the source: window means its application', (
    tester,
  ) async {
    await _pump(tester, enabled: true, desktop: false);

    expect(find.text(l10n.screenShareAudioApplicationOnly), findsOneWidget);
  });

  testWidgets('no hint while the choice is off', (tester) async {
    await _pump(tester, enabled: false);

    expect(find.text(l10n.screenShareIncludeAudio), findsOneWidget);
    expect(find.text(l10n.screenShareAudioDesktopExcludingSelf), findsNothing);

    await tester.tap(find.byType(Checkbox));
    expect(_value, isTrue);
  });

  testWidgets('hides itself when the platform cannot capture audio', (
    tester,
  ) async {
    await _pump(
      tester,
      enabled: true,
      capabilities: const ScreenShareAudioCapabilities(note: 'no backend'),
    );

    expect(find.byType(Checkbox), findsNothing);
  });

  testWidgets('shows the checkbox while the capabilities are unknown', (
    tester,
  ) async {
    await _pump(tester, enabled: false, capabilities: null);

    expect(find.byType(Checkbox), findsOneWidget);
    expect(find.text(l10n.screenShareAudioDesktopExcludingSelf), findsNothing);
  });
}
