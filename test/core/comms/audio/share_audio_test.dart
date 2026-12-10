import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/audio/share_audio.dart';
import 'package:novyse/core/comms/comms_share_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ShareAudio', () {
    test('is supported and available on desktop host', () {
      expect(ShareAudio.isSupported, isTrue);
      expect(ShareAudio.isAvailable, isTrue);
    });

    test('targetFor builds a desktop target for a screen share', () {
      final target = ShareAudio.targetFor(type: ScreenShareType.screen);
      expect(target, isNotNull);
      expect(ShareAudio.isDesktopTarget(target), isTrue);
      expect(ShareAudio.isApplication(target), isFalse);
    });

    test('targetFor builds a window target when a source id is given', () {
      final target = ShareAudio.targetFor(
        type: ScreenShareType.window,
        sourceId: 'win-1',
      );
      expect(target, isNotNull);
      expect(ShareAudio.isDesktopTarget(target), isFalse);
      expect(ShareAudio.isApplication(target), isFalse);
    });

    test('targetFor builds an app target when an appId is given', () {
      final target = ShareAudio.targetFor(
        type: ScreenShareType.window,
        sourceId: 'win-1',
        appId: 'app-1',
      );
      expect(target, isNotNull);
      expect(ShareAudio.isApplication(target), isTrue);
    });

    test('targetFor with no source id falls back to desktop', () {
      final target = ShareAudio.targetFor(type: ScreenShareType.window);
      expect(ShareAudio.isDesktopTarget(target), isTrue);
    });

    test('apps returns a list without throwing', () async {
      final apps = await ShareAudio.apps();
      expect(apps, isA<List>());
    });

    test('capabilities returns without throwing', () async {
      final caps = await ShareAudio.capabilities();
      expect(caps, isNotNull);
    });

    test('start returns null when track creation fails', () async {
      final target = ShareAudio.targetFor(type: ScreenShareType.screen);
      final track = await ShareAudio.start(target);
      // On the test host there is no audio backend, so no track is produced.
      expect(track, isNull);
    });

    test('stop is a no-op on null', () async {
      await ShareAudio.stop(null);
    });

    test('helpers return false on null', () {
      expect(ShareAudio.isApplication(null), isFalse);
      expect(ShareAudio.isDesktopTarget(null), isFalse);
    });
  });
}
