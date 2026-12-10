import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/comms/comms_controller.dart';
import 'package:novyse/core/comms/comms_state.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/plugins/activity_controller.dart';
import 'package:novyse/ui/components/comms/comms_more_options_sheet.dart';

class _FakeComms extends CommsNotifier {
  _FakeComms(this.seed);

  final CommsState seed;
  int toggles = 0;

  @override
  CommsState build() => seed;

  @override
  Future<void> toggleAudioOutput() async => toggles++;
}

class _FakeActivity extends ActivityController {
  _FakeActivity(this.seed);

  final ActivitiesState seed;

  @override
  ActivitiesState build() => seed;
}

Future<_FakeComms> _pump(
  WidgetTester tester, {
  bool audioOutput = true,
  bool readOnly = false,
}) async {
  final comms = _FakeComms(
    CommsState(connected: true, isAudioOutputEnabled: audioOutput),
  );

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        commsProvider.overrideWith(() => comms),
        activityControllerProvider.overrideWith(
          () => _FakeActivity(ActivitiesState(readOnly: readOnly)),
        ),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: CommsMoreOptionsSheet()),
      ),
    ),
  );
  await tester.pump();
  return comms;
}

AppLocalizations _l10n(WidgetTester tester) =>
    AppLocalizations.of(tester.element(find.byType(CommsMoreOptionsSheet)))!;

void main() {
  testWidgets('offers deafen, activities and settings', (tester) async {
    await _pump(tester);
    final l10n = _l10n(tester);

    expect(find.text(l10n.commsDeafen), findsOneWidget);
    expect(find.text(l10n.activitiesOpenStore), findsOneWidget);
    expect(find.text(l10n.settings), findsOneWidget);
  });

  testWidgets('shows the undeafen label while muted', (tester) async {
    await _pump(tester, audioOutput: false);
    final l10n = _l10n(tester);

    expect(find.text(l10n.commsUndeafen), findsOneWidget);
    expect(find.text(l10n.commsDeafen), findsNothing);
  });

  testWidgets('the deafen tile calls the controller', (tester) async {
    final comms = await _pump(tester);
    final l10n = _l10n(tester);

    await tester.tap(find.text(l10n.commsDeafen));
    await tester.pump();

    expect(comms.toggles, 1);
  });

  testWidgets('hides the activities tile in read-only mode', (tester) async {
    await _pump(tester, readOnly: true);
    final l10n = _l10n(tester);

    expect(find.text(l10n.commsDeafen), findsOneWidget);
    expect(find.text(l10n.activitiesOpenStore), findsNothing);
    expect(find.text(l10n.settings), findsOneWidget);
  });
}
