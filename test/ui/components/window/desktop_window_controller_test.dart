import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/ui/components/window/desktop_window_controller_io.dart';

void main() {
  test('custom chrome is disabled inside the test runner', () {
    expect(DesktopWindowController.isCustomChromeEnabled, isFalse);
  });

  test('window getters are safe without a window', () {
    expect(DesktopWindowController.current, isNull);
    expect(DesktopWindowController.isMaximized, isFalse);
    expect(DesktopWindowController.isFullscreen, isFalse);
  });

  test('window operations never throw without a window', () {
    DesktopWindowController.minimize();
    DesktopWindowController.toggleMaximize();
    DesktopWindowController.toggleMaximize(maximized: true);
    DesktopWindowController.startDragging();
    DesktopWindowController.setFullscreen(true);
    DesktopWindowController.setFullscreen(false);
    DesktopWindowController.showWindow();
    DesktopWindowController.toggleWindow();
    DesktopWindowController.resetForceQuitForTest();

    expect(DesktopWindowController.isFullscreen, isFalse);
  });

  test('init is a no-op without custom chrome', () async {
    await DesktopWindowController.init();
    await DesktopWindowController.init(startHidden: true);

    expect(DesktopWindowController.current, isNull);
  });

  test('listeners can be added and removed safely', () {
    final maximized = DesktopWindowController.addMaximizedListener((_) {});
    final fullscreen = DesktopWindowController.addFullscreenListener((_) {});

    expect(
      () => DesktopWindowController.removeMaximizedListener(maximized),
      returnsNormally,
    );
    expect(
      () => DesktopWindowController.removeFullscreenListener(fullscreen),
      returnsNormally,
    );
    expect(
      () => DesktopWindowController.removeMaximizedListener(null),
      returnsNormally,
    );
    expect(
      () => DesktopWindowController.removeFullscreenListener(null),
      returnsNormally,
    );
  });

  test('close can be forced to quit without a window', () {
    DesktopWindowController.closeToTray = false;
    DesktopWindowController.close(hideToTray: false);
    DesktopWindowController.resetForceQuitForTest();

    expect(DesktopWindowController.closeToTray, isFalse);
  });
}
