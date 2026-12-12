import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/devices/comms_screenshare_android.dart';
import 'package:novyse/core/shortcuts/shortcuts.dart';

import 'package:novyse/core/shortcuts/shortcuts_service.dart';
import 'package:novyse/ui/components/window/desktop_tray_controller.dart';
import 'package:novyse/ui/components/window/desktop_window_controller.dart';

/// The desktop controllers step aside when there is no native window backend:
/// `FLUTTER_TEST` is set, so `isCustomChromeEnabled` is false, the tray and the
/// window manager are never touched and every operation degrades to a no-op.
/// These tests pin that contract — the code paths a headless test can reach.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DesktopWindowController without a native window', () {
    test('custom chrome is disabled in the test VM', () {
      expect(DesktopWindowController.isCustomChromeEnabled, isFalse);
    });

    test('init is a no-op', () async {
      await DesktopWindowController.init();
      await DesktopWindowController.init(startHidden: true);

      expect(DesktopWindowController.isMaximized, isFalse);
      expect(DesktopWindowController.isFullscreen, isFalse);
    });

    test('window operations never throw', () {
      expect(DesktopWindowController.minimize, returnsNormally);
      expect(DesktopWindowController.toggleMaximize, returnsNormally);
      expect(
        () => DesktopWindowController.toggleMaximize(maximized: true),
        returnsNormally,
      );
      expect(DesktopWindowController.showWindow, returnsNormally);
      expect(DesktopWindowController.toggleWindow, returnsNormally);
      expect(DesktopWindowController.startDragging, returnsNormally);
      expect(
        () => DesktopWindowController.setFullscreen(true),
        returnsNormally,
      );
      expect(
        () => DesktopWindowController.setFullscreen(false),
        returnsNormally,
      );
    });

    test('closing with no backend does not end the process', () {
      DesktopWindowController.resetForceQuitForTest();

      expect(() => DesktopWindowController.close(), returnsNormally);
      expect(
        () => DesktopWindowController.close(hideToTray: true),
        returnsNormally,
      );
    });

    test('quitApp marks the quit as forced', () {
      DesktopWindowController.resetForceQuitForTest();
      DesktopWindowController.quitApp();
      expect(() => DesktopWindowController.close(), returnsNormally);
    });

    test('listeners register and unregister without a window', () {
      final maximized = DesktopWindowController.addMaximizedListener((_) {});
      final fullscreen = DesktopWindowController.addFullscreenListener(
        (_) {},
      );

      expect(
        () => DesktopWindowController.removeMaximizedListener(maximized),
        returnsNormally,
      );
      expect(
        () => DesktopWindowController.removeFullscreenListener(fullscreen),
        returnsNormally,
      );

      // Removing nothing is a no-op, not an error.
      DesktopWindowController.removeMaximizedListener(null);
      DesktopWindowController.removeFullscreenListener(null);
    });
  });

  group('DesktopTrayController without a native tray', () {
    test('init leaves the tray uninitialized', () async {
      await DesktopTrayController.init();

      expect(DesktopTrayController.isInitialized, isFalse);
    });

    test('label, icon and dispose are safe without a tray', () async {
      expect(DesktopTrayController.refreshLabels, returnsNormally);
      expect(
        () => DesktopTrayController.setIconAsset('assets/images/tray.png'),
        returnsNormally,
      );

      await DesktopTrayController.dispose();
      await DesktopTrayController.dispose();

      expect(DesktopTrayController.isInitialized, isFalse);
    });
  });

  group('ShortcutsService without a native shortcut backend', () {
    test('is not supported in the test VM', () {
      expect(ShortcutsService.isSupported, isFalse);
    });

    test('start and stop do nothing when unsupported', () async {
      var fired = 0;
      await ShortcutsService.start(
        actions: {ShortcutActionId.toggleMic: () => fired++},
      );
      expect(fired, 0);

      await ShortcutsService.stop();
      await ShortcutsService.stop();
      expect(fired, 0);
    });
  });

  // `DesktopStartupController` is deliberately left out: enabling it writes an
  // autostart entry into the real `$HOME/.config/autostart`, so a test here
  // would touch the machine that runs it. Its read-only `isEnabled` is the only
  // safe probe and it depends on the launcher backend, not on this code.

  group('CommsScreenshareAndroid outside Android', () {
    test('projection is always ready', () async {
      expect(await CommsScreenshareAndroid.ensureProjectionReady(), isTrue);
      expect(
        await CommsScreenshareAndroid.ensureProjectionReady(isRetry: true),
        isTrue,
      );
    });

    test('teardown runs the injected hook and stops there', () async {
      var calls = 0;
      CommsScreenshareAndroid.onTeardown = () async => calls++;
      addTearDown(() => CommsScreenshareAndroid.onTeardown = null);

      await CommsScreenshareAndroid.teardownProjectionService();

      expect(calls, 1);
    });

    test('teardown without a hook is harmless', () async {
      CommsScreenshareAndroid.onTeardown = null;

      await CommsScreenshareAndroid.teardownProjectionService();
    });
  });
}
