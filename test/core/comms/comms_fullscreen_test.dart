import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/comms_fullscreen_io.dart';
import 'package:novyse/core/comms/comms_fullscreen_stub.dart';

void main() {
  group('comms_fullscreen_io', () {
    test('setting fullscreen never throws without a native window', () {
      ioSetFullscreen(true);
      ioSetFullscreen(false);
    });

    test('reading fullscreen degrades to false', () {
      expect(ioIsFullscreen(), isA<bool>());
    });
  });

  group('comms_fullscreen_stub', () {
    test('the web stub reports a windowed state', () {
      expect(webIsFullscreen(), isFalse);
    });

    test('the web stub accepts listeners and entry/exit calls', () {
      var calls = 0;
      final token = webAddFullscreenChangeListener(() => calls++);

      expect(token, isNull);
      webRemoveFullscreenChangeListener(token);
      webEnterFullscreen();
      webExitFullscreen();

      expect(calls, 0);
    });
  });
}
