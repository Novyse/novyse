import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/comms/screen_share_quality_fields.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppLocalizations l10n;

  setUpAll(() async {
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });

  Widget host({
    required ValueChanged<String> onModeChanged,
    ValueChanged<String>? onQualityChanged,
    ValueChanged<String>? onFpsChanged,
    ValueChanged<int>? onBitrateChanged,
    ValueChanged<bool>? onSimulcastChanged,
    String mode = 'auto',
    String customQuality = '1080p',
    String customFps = '30',
    int? bitrateKbps,
    bool isPremium = false,
    bool simulcast = false,
  }) {
    return MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: ScreenShareQualityFields(
          mode: mode,
          customQuality: customQuality,
          customFps: customFps,
          bitrateKbps: bitrateKbps,
          isPremium: isPremium,
          simulcast: simulcast,
          onModeChanged: onModeChanged,
          onQualityChanged: onQualityChanged ?? (_) {},
          onFpsChanged: onFpsChanged ?? (_) {},
          onBitrateChanged: onBitrateChanged,
          onSimulcastChanged: onSimulcastChanged,
        ),
      ),
    );
  }

  testWidgets('renders the mode selector', (tester) async {
    String? mode;
    await tester.pumpWidget(host(onModeChanged: (v) => mode = v));
    await tester.pumpAndSettle();
    expect(find.text(l10n.settingsItemShareQualityTitle), findsOneWidget);
    expect(mode, isNull);
  });

  testWidgets('custom mode reveals the quality and fps selectors', (tester) async {
    await tester.pumpWidget(
      host(mode: 'custom', onModeChanged: (_) {}),
    );
    await tester.pumpAndSettle();
    expect(find.text(l10n.settingsItemShareCustomQualityTitle), findsOneWidget);
    expect(find.text(l10n.settingsItemShareCustomFpsTitle), findsOneWidget);
  });

  testWidgets('simulcast checkbox toggles the callback', (tester) async {
    bool? value;
    await tester.pumpWidget(
      host(
        mode: 'custom',
        onModeChanged: (_) {},
        onSimulcastChanged: (v) => value = v,
        simulcast: false,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(value, isTrue);
  });
}
