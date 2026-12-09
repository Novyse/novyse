import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/comms/audio/share_audio.dart';
import 'package:novyse/core/comms/comms_controller.dart';
import 'package:novyse/core/comms/comms_share_config.dart';
import 'package:novyse/core/comms/comms_state.dart';
import 'package:novyse/core/l10n/app_localizations_en.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/button/app_button.dart';
import 'package:novyse/ui/components/comms/screen_share_actions.dart';
import 'package:novyse/ui/components/comms/screen_share_edit_modal.dart';
import 'package:novyse/ui/components/comms/screen_share_selector_modal.dart';

final en = AppLocalizationsEn();

class _Comms extends CommsNotifier {
  int startCalls = 0;
  int stopCalls = 0;
  int switchCalls = 0;
  int audioCalls = 0;

  @override
  CommsState build() => const CommsState();

  @override
  Future<String?> startScreenShare({
    String? sourceId,
    required ScreenShareConfig config,
    bool captureScreenAudio = true,
    ScreenShareAudioTarget? audioTarget,
  }) async {
    startCalls++;
    return null;
  }

  @override
  Future<void> stopScreenShare([String? trackSid]) async {
    stopCalls++;
  }

  @override
  Future<bool> switchScreenShareSource(
    String trackSid,
    String newSourceId,
  ) async {
    switchCalls++;
    return false;
  }

  @override
  Future<bool> setScreenShareAudio(
    String trackSid,
    bool enabled, {
    ScreenShareAudioTarget? target,
  }) async {
    audioCalls++;
    return false;
  }
}

Future<ProviderContainer> pumpFlow(
  WidgetTester tester, {
  required void Function(BuildContext context, WidgetRef ref) onPressed,
}) async {
  final container = ProviderContainer(
    overrides: [commsProvider.overrideWith(() => _Comms())],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => Center(
              child: TextButton(
                onPressed: () => onPressed(context, ref),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  return container;
}

void main() {
  const channel = MethodChannel('FlutterWebRTC.Method');

  /// The picker is taller than the test viewport: invoke the action directly
  /// instead of tapping a button that sits below the fold.
  Future<void> press(WidgetTester tester, String label) async {
    final button = tester.widget<AppButton>(
      find.widgetWithText(AppButton, label),
    );
    expect(button.onPressed, isNotNull, reason: '$label is disabled');
    button.onPressed!();
    await tester.pumpAndSettle();
  }

  final thumbnail = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
  );

  setUp(() {
    // The custom picker needs a source to select before Start is enabled.
    ScreenShareSelectorModal.debugUseCustomPicker = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getDesktopSources') {
            return <String, Object?>{
              'sources': <Object?>[
                {
                  'id': 'screen-1',
                  'name': 'Screen 1',
                  'type': 'screen',
                  'thumbnailSize': {
                    'width': 320,
                    'height': 180,
                    'scaleFactor': 1.0,
                  },
                  'thumbnail': thumbnail,
                },
              ],
            };
          }
          return null;
        });
  });

  tearDown(() {
    ScreenShareSelectorModal.debugUseCustomPicker = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  testWidgets('cancelling the setup flow starts nothing', (tester) async {
    final container = await pumpFlow(
      tester,
      onPressed: (context, ref) => ScreenShareActions.startShareFlow(
        context,
        ref,
        initial: const ScreenShareConfig(),
      ),
    );

    expect(find.byType(ScreenShareSelectorModal), findsOneWidget);

    await press(tester, en.cancel);

    final comms = container.read(commsProvider.notifier) as _Comms;
    expect(comms.startCalls, 0);
    expect(comms.stopCalls, 0);
    expect(comms.switchCalls, 0);
    expect(comms.audioCalls, 0);
    expect(find.byType(ScreenShareSelectorModal), findsNothing);
  });

  testWidgets('starting the setup flow publishes the chosen source', (
    tester,
  ) async {
    final container = await pumpFlow(
      tester,
      onPressed: (context, ref) => ScreenShareActions.startShareFlow(
        context,
        ref,
        initial: const ScreenShareConfig(),
      ),
    );

    await press(tester, en.screenShareStart);

    final comms = container.read(commsProvider.notifier) as _Comms;
    expect(comms.startCalls, 1);
    expect(find.byType(ScreenShareSelectorModal), findsNothing);
  });

  testWidgets('cancelling the edit flow changes nothing', (tester) async {
    final container = await pumpFlow(
      tester,
      onPressed: (context, ref) =>
          ScreenShareActions.editShareFlow(context, ref, 'TR_1'),
    );

    expect(find.byType(ScreenShareEditModal), findsOneWidget);

    await press(tester, en.cancel);

    final comms = container.read(commsProvider.notifier) as _Comms;
    expect(comms.stopCalls, 0);
    expect(comms.switchCalls, 0);
    expect(comms.audioCalls, 0);
    expect(find.byType(ScreenShareEditModal), findsNothing);
  });

  testWidgets('applying the edit flow without changes touches nothing', (
    tester,
  ) async {
    final container = await pumpFlow(
      tester,
      onPressed: (context, ref) =>
          ScreenShareActions.editShareFlow(context, ref, 'TR_1'),
    );

    await press(tester, en.screenShareApply);

    final comms = container.read(commsProvider.notifier) as _Comms;
    expect(comms.startCalls, 0);
    expect(comms.stopCalls, 0);
    expect(comms.switchCalls, 0);
    expect(comms.audioCalls, 0);
    expect(find.byType(ScreenShareEditModal), findsNothing);
  });
}
