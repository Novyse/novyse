import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/comms/comms_share_config.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/comms/screen_share_source_preview.dart';

class _FakeSource implements DesktopCapturerSource {
  _FakeSource(this.id);

  @override
  final String id;

  @override
  String get name => 'Source $id';

  @override
  Uint8List? get thumbnail => null;

  @override
  ThumbnailSize get thumbnailSize => ThumbnailSize(320, 180);

  @override
  SourceType get type => SourceType.Screen;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

typedef _CaptureCallback =
    void Function({
      required LocalVideoTrack? video,
      required List<LocalAudioTrack> audios,
      required bool loading,
      required bool failed,
    });

void main() {
  final l10n = lookupAppL10n(const Locale('en'));
  const channel = MethodChannel('FlutterWebRTC.Method');

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          throw PlatformException(code: 'UNSUPPORTED');
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> pumpPreview(
    WidgetTester tester, {
    DesktopCapturerSource? source,
    ScreenShareType type = ScreenShareType.screen,
    bool releaseOnDispose = true,
    _CaptureCallback? onChanged,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: ScreenShareSourcePreview(
            source: source,
            type: type,
            releaseOnDispose: releaseOnDispose,
            onCaptureChanged: onChanged,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('no source shows the empty label for each source type', (
    tester,
  ) async {
    final events = <({bool loading, bool failed})>[];
    await pumpPreview(
      tester,
      onChanged: ({
        required video,
        required audios,
        required loading,
        required failed,
      }) {
        events.add((loading: loading, failed: failed));
      },
    );

    expect(find.text(l10n.screenShareNoScreensDetected), findsOneWidget);
    expect(events, isNotEmpty);
    expect(events.last, (loading: false, failed: false));

    await pumpPreview(
      tester,
      type: ScreenShareType.window,
      onChanged: ({
        required video,
        required audios,
        required loading,
        required failed,
      }) {
        events.add((loading: loading, failed: failed));
      },
    );

    expect(find.text(l10n.screenShareNoWindowsDetected), findsOneWidget);
    expect(events.length, greaterThan(1));
    expect(events.last, (loading: false, failed: false));
  });

  testWidgets('handoff marks the preview as handed off', (tester) async {
    await pumpPreview(tester, releaseOnDispose: false);
    final dynamic state = tester.state(find.byType(ScreenShareSourcePreview));
    final dynamic handed = state.handoff();
    expect(handed.video, isNull);
    expect(handed.audios, isEmpty);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('a failing capture ends in the retry state', (tester) async {
    final events = <({bool loading, bool failed})>[];
    final source = _FakeSource('s1');
    await pumpPreview(
      tester,
      source: source,
      onChanged: ({
        required video,
        required audios,
        required loading,
        required failed,
      }) {
        events.add((loading: loading, failed: failed));
      },
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text(l10n.screenShareCaptureFailed), findsOneWidget);
    expect(events.any((e) => e.loading), isTrue);
    expect(events.last, (loading: false, failed: true));

    // Changing the selected source starts a new capture attempt.
    final before = events.length;
    await pumpPreview(
      tester,
      source: _FakeSource('s2'),
      onChanged: ({
        required video,
        required audios,
        required loading,
        required failed,
      }) {
        events.add((loading: loading, failed: failed));
      },
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(events.length, greaterThan(before));
    expect(events.last, (loading: false, failed: true));

    // Clearing the source returns to the empty state.
    await pumpPreview(
      tester,
      onChanged: ({
        required video,
        required audios,
        required loading,
        required failed,
      }) {
        events.add((loading: loading, failed: failed));
      },
    );
    expect(find.text(l10n.screenShareNoScreensDetected), findsOneWidget);
  });
}
