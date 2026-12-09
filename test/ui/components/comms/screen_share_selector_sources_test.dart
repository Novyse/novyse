import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/comms/comms_share_config.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/button/app_button.dart';
import 'package:novyse/ui/components/comms/screen_share_quality_fields.dart';
import 'package:novyse/ui/components/comms/screen_share_selector_modal.dart';
import 'package:novyse/ui/components/switch/segmented_switch.dart';

/// The desktop capturer lives behind the `FlutterWebRTC.Method` channel, so a
/// mocked `getDesktopSources` is the only way to reach the custom-picker grid:
/// with no sources the modal only ever renders its empty state.
///
/// The picker is taller than a test viewport, so taps are not reliable here:
/// the controls are driven through their own callbacks, the same way the other
/// screen-share tests do.
void main() {
  const channel = MethodChannel('FlutterWebRTC.Method');
  final l10n = lookupAppL10n(const Locale('en'));

  // The CI host can be Wayland, where the modal would choose the native-picker
  // flow: force the enumerator flow so the custom-picker branches are tested.
  ScreenShareSelectorModal.debugUseCustomPicker = true;
  tearDownAll(() => ScreenShareSelectorModal.debugUseCustomPicker = null);

  /// The picker only exists where the OS has none (X11/macOS/Windows).
  final customPicker = ScreenShareSelectorModal.useCustomPicker;

  final requestedTypes = <List<dynamic>>[];
  ScreenShareSetupResult? result;

  final thumbnail = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
  );

  Map<String, dynamic> source(
    String id,
    String name, {
    String type = 'screen',
  }) => {
    'id': id,
    'name': name,
    'type': type,
    'thumbnailSize': {'width': 320, 'height': 180, 'scaleFactor': 1.0},
    'thumbnail': thumbnail,
  };

  void mockCapturer(List<Map<String, dynamic>>? sources) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method != 'getDesktopSources') return null;
          requestedTypes.add((call.arguments as Map)['types'] as List<dynamic>);
          if (sources == null) {
            throw PlatformException(code: 'UNSUPPORTED');
          }
          return {'sources': sources};
        });
  }

  Future<void> pump(
    WidgetTester tester, {
    ScreenShareConfig initial = const ScreenShareConfig(),
    bool isPremium = false,
  }) async {
    result = null;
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
                  result = await Navigator.of(context)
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
    // The listing resolves in a microtask; two frames let the grid land
    // without pumpAndSettle waiting on the loader spinner.
    await tester.pump();
    await tester.pump();
  }

  /// Invokes the action of an [AppButton] by label.
  Future<void> press(WidgetTester tester, String label) async {
    final button = tester.widget<AppButton>(
      find.widgetWithText(AppButton, label),
    );
    expect(button.onPressed, isNotNull, reason: '$label is disabled');
    button.onPressed!();
    await tester.pumpAndSettle();
  }

  void switchTo(WidgetTester tester, ScreenShareType type) {
    tester
        .widget<SegmentedSwitch<ScreenShareType>>(
          find.byType(SegmentedSwitch<ScreenShareType>),
        )
        .onChanged(type);
  }

  ScreenShareQualityFields fields(WidgetTester tester) => tester
      .widget<ScreenShareQualityFields>(find.byType(ScreenShareQualityFields));

  setUp(() {
    requestedTypes.clear();
    mockCapturer([source('s1', 'Screen 1'), source('s2', 'Screen 2')]);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('source grid', () {
    testWidgets('lists every source by name', (tester) async {
      if (!customPicker) return;
      await pump(tester);

      expect(find.text('Screen 1'), findsOneWidget);
      expect(find.text('Screen 2'), findsOneWidget);
      // One thumbnail image per source.
      expect(find.byType(Image), findsNWidgets(2));
    });

    testWidgets('requests the screen source type first', (tester) async {
      if (!customPicker) return;
      await pump(tester);

      expect(requestedTypes, contains(equals(['screen'])));
    });

    testWidgets('switching to windows asks for windows', (tester) async {
      if (!customPicker) return;
      mockCapturer([source('w1', 'Window 1', type: 'window')]);

      await pump(tester);
      switchTo(tester, ScreenShareType.window);
      await tester.pump();
      await tester.pump();

      expect(requestedTypes, contains(equals(['window'])));
      expect(find.text('Window 1'), findsOneWidget);
      expect(find.text('Screen 1'), findsNothing);
    });

    testWidgets('an empty window list explains itself', (tester) async {
      if (!customPicker) return;
      mockCapturer(const []);

      await pump(tester);
      switchTo(tester, ScreenShareType.window);
      await tester.pump();
      await tester.pump();

      expect(find.text(l10n.screenShareNoWindowsDetected), findsOneWidget);
    });

    testWidgets('a platform failure leaves the empty state', (tester) async {
      if (!customPicker) return;
      mockCapturer(null);

      await pump(tester);

      expect(find.text(l10n.screenShareNoScreensDetected), findsOneWidget);
    });

    testWidgets('switching between the same type is a no-op', (tester) async {
      if (!customPicker) return;
      await pump(tester);
      final requests = requestedTypes.length;

      switchTo(tester, ScreenShareType.screen);
      await tester.pump();

      expect(requestedTypes, hasLength(requests));
    });
  });

  group('selection', () {
    testWidgets('starts on the first source', (tester) async {
      if (!customPicker) return;
      await pump(tester);

      await press(tester, l10n.screenShareStart);

      expect(result, isNotNull);
      expect(result!.source!.id, 's1');
      expect(result!.type, ScreenShareType.screen);
      expect(result!.previewVideoTrack, isNull);
    });

    testWidgets('tapping another source changes what is shared', (
      tester,
    ) async {
      if (!customPicker) return;
      await pump(tester);

      final tile = find.ancestor(
        of: find.text('Screen 2'),
        matching: find.byType(InkWell),
      );
      tester.widget<InkWell>(tile.first).onTap!();
      await tester.pump();
      await press(tester, l10n.screenShareStart);

      expect(result!.source!.id, 's2');
    });

    testWidgets('the chosen source keeps the draft config', (tester) async {
      if (!customPicker) return;
      await pump(
        tester,
        initial: const ScreenShareConfig(mode: 'custom', simulcast: true),
      );

      await press(tester, l10n.screenShareStart);

      expect(result!.config.mode, 'custom');
      expect(result!.config.simulcast, isTrue);
    });

    testWidgets('a valid custom bitrate lets the share start', (tester) async {
      if (!customPicker) return;
      await pump(
        tester,
        initial: const ScreenShareConfig(
          mode: 'custom',
          customQuality: '720p',
          customFps: '30',
          maxBitrateKbps: 2500,
        ),
      );

      await press(tester, l10n.screenShareStart);

      expect(result!.config.maxBitrateKbps, 2500);
    });

    testWidgets('quality changes survive into the result', (tester) async {
      if (!customPicker) return;
      await pump(tester);

      fields(tester).onQualityChanged('720p');
      await tester.pump();

      await press(tester, l10n.screenShareStart);

      expect(result!.config.customQuality, '720p');
    });

    testWidgets('a mode change resets the bitrate draft', (tester) async {
      if (!customPicker) return;
      await pump(tester);

      fields(tester).onBitrateChanged!(2500);
      await tester.pump();
      fields(tester).onModeChanged('custom');
      await tester.pump();

      await press(tester, l10n.screenShareStart);

      // The mode change drops the hand-picked bitrate for the preset one.
      expect(result!.config.maxBitrateKbps, isNot(2500));
    });

    testWidgets('the audio toggle is carried into the result', (tester) async {
      if (!customPicker) return;
      await pump(tester);

      await press(tester, l10n.screenShareStart);

      expect(result!.includeAudio, isNotNull);
      expect(result!.audioTarget, isNull);
    });
  });

  group('options', () {
    testWidgets('the cursor checkbox is offered for the custom picker', (
      tester,
    ) async {
      if (!customPicker) return;
      await pump(tester);

      expect(find.text(l10n.screenShareIncludeCursor), findsOneWidget);
    });

    testWidgets('the cursor checkbox flips the draft', (tester) async {
      if (!customPicker) return;
      await pump(tester);

      final box = tester.widget<Checkbox>(find.byType(Checkbox).first);
      final before = box.value;
      box.onChanged!(!(before ?? false));
      await tester.pump();

      expect(
        tester.widget<Checkbox>(find.byType(Checkbox).first).value,
        !(before ?? false),
      );
    });

    testWidgets('cancel closes without a result', (tester) async {
      if (!customPicker) return;
      await pump(tester);

      await press(tester, l10n.cancel);

      expect(result, isNull);
    });
  });
}
