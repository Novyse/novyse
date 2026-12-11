import 'dart:async' show Future, unawaited;
import 'dart:ffi' as ffi;
import 'dart:io' show Platform, exit;
import 'dart:ui' show AppExitResponse, AppLifecycleState;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:nativeapi_flutter/nativeapi_flutter.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/ui/components/window/desktop_tray_controller.dart';
import 'package:novyse/ui/components/window/window_style.dart';

abstract final class DesktopWindowController {
  static bool closeToTray = true;
  static AppLifecycleListener? _lifecycleListener;

  static bool _forceQuit = false;

  static void _guard(String op, void Function() fn) {
    try {
      fn();
    } catch (e) {
      AppLog.warn(LogEvents.desktop, message: 'window operation failed', data: <String, Object?>{'op': op}, err: e);
    }
  }

  static bool get isCustomChromeEnabled {
    if (kIsWeb) return false;
    try {
      if (Platform.environment.containsKey('FLUTTER_TEST')) return false;
    } catch (_) {}
    try {
      if (!(Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
        return false;
      }
    } catch (_) {
      return false;
    }
    return true;
  }

  static Window? get current {
    try {
      // La main window viene cachata all'init: getCurrent() dopo hide()
      // ritorna null (nessuna finestra a fuoco) e dopo l'apertura del
      // context menu ritorna la finestra del menu, non quella principale.
      if (_mainWindowId != null) {
        final w = WindowManager.instance.get(_mainWindowId!);
        if (w != null) return w;
      }
      return WindowManager.instance.getCurrent();
    } catch (_) {
      return null;
    }
  }

  static int? _mainWindowId;

  static bool _isAppFocused = false;
  static DateTime? _lastFocusLoss;

  static void _setupLifecycleListener() {
    _lifecycleListener?.dispose();
    _lifecycleListener = AppLifecycleListener(
      onStateChange: (state) {
        if (state == AppLifecycleState.resumed) {
          _isAppFocused = true;
        } else if (state == AppLifecycleState.inactive ||
            state == AppLifecycleState.hidden ||
            state == AppLifecycleState.paused) {
          _isAppFocused = false;
          _lastFocusLoss = DateTime.now();
        }
      },
      onExitRequested: () async {
        if (_forceQuit) return AppExitResponse.exit;
        if (!isCustomChromeEnabled) return AppExitResponse.exit;
        if (closeToTray && DesktopTrayController.isInitialized) {
          close(hideToTray: true);
          return AppExitResponse.cancel;
        }
        return AppExitResponse.exit;
      },
    );
  }

  static Future<void> init({bool startHidden = false}) async {
    if (!isCustomChromeEnabled) return;
    try {
      _setupLifecycleListener();
      final window = WindowManager.instance.getCurrent();
      if (window == null) return;
      _mainWindowId = window.id;
      if (!Platform.isLinux) {
        window.titleBarStyle = TitleBarStyle.hidden;
      }
      window.minimumSize = WindowDefaults.minimumSize.toNative();
      window.contentSize = WindowDefaults.initialSize.toNative();
      window.center();
      if (startHidden) {
        _isAppFocused = false;
        window.hide();
      } else {
        _isAppFocused = true;
        window.show();
        window.focus();
      }
    } catch (e) {
      AppLog.error(LogEvents.desktop, message: 'window init failed', err: e);
    }
  }

  static bool get isMaximized {
    try {
      return current?.isMaximized ?? false;
    } catch (_) {
      return false;
    }
  }

  static void minimize() {
    _guard('minimize', () => current?.minimize());
  }

  static void toggleMaximize({bool? maximized}) {
    _guard('toggleMaximize', () {
      final window = current;
      if (window == null) return;
      final isMax = maximized ?? window.isMaximized;
      if (isMax) {
        window.unmaximize();
      } else {
        window.maximize();
      }
    });
  }

  static void close({bool? hideToTray}) {
    _guard('close', () {
      final shouldHide =
          hideToTray ?? (closeToTray && DesktopTrayController.isInitialized);
      if (shouldHide && DesktopTrayController.isInitialized) {
        _isAppFocused = false;
        current?.hide();
        return;
      }
      _quit();
    });
  }

  static void showWindow() {
    _guard('showWindow', () {
      var window = current;
      if (window == null) {
        try {
          final all = WindowManager.instance.getAll();
          if (_mainWindowId != null) {
            for (final w in all) {
              if (w.id == _mainWindowId) {
                window = w;
                break;
              }
            }
          }
          window ??= all.isNotEmpty ? all.first : null;
        } catch (_) {}
      }
      if (window == null) return;
      if (window.isMinimized) {
        window.restore();
      }
      window.show();
      window.focus();
      _isAppFocused = true;
    });
  }

  static void toggleWindow() {
    _guard('toggleWindow', () {
      var window = current;
      if (window == null) {
        try {
          final all = WindowManager.instance.getAll();
          if (_mainWindowId != null) {
            for (final w in all) {
              if (w.id == _mainWindowId) {
                window = w;
                break;
              }
            }
          }
          window ??= all.isNotEmpty ? all.first : null;
        } catch (_) {
          return;
        }
      }
      if (window == null) return;

      final isVis = window.isVisible;
      final isMin = window.isMinimized;
      final isFoc = window.isFocused;

      final wasRecentlyFocused = _isAppFocused ||
          (_lastFocusLoss != null &&
              DateTime.now().difference(_lastFocusLoss!).inMilliseconds < 600);

      final isForeground = isVis && !isMin && (isFoc || wasRecentlyFocused);
      if (isForeground) {
        _isAppFocused = false;
        window.hide();
      } else {
        showWindow();
      }
    });
  }

  static void _quit() {
    _forceQuit = true;
    if (!isCustomChromeEnabled) return;
    _guard('disposeTray', () => unawaited(DesktopTrayController.dispose()));
    if (Platform.isLinux) {
      try {
        ffi.DynamicLibrary.process()
            .lookupFunction<ffi.Void Function(ffi.Int32), void Function(int)>(
              '_exit',
            )(0);
        return;
      } catch (e) {
        AppLog.warn(LogEvents.desktop, message: 'exit unavailable', err: e);
      }
    }
    exit(0);
  }

  static void quitApp() => _quit();

  static void resetForceQuitForTest() {
    _forceQuit = false;
  }

  static void startDragging() {
    _guard('startDragging', () => current?.startDragging());
  }

  static bool get isFullscreen {
    try {
      return current?.isFullScreen ?? false;
    } catch (_) {
      return false;
    }
  }

  static void setFullscreen(bool value) {
    _guard('setFullscreen', () {
      final window = current;
      if (window == null) return;
      if (window.isFullScreen == value) return;
      window.isFullScreen = value;
    });
  }

  static int? addMaximizedListener(void Function(bool isMaximized) onChanged) {
    try {
      final windowId = current?.id;
      return WindowManager.instance.addListener((event) {
        if (windowId != null && event.windowId != windowId) return;
        if (event is WindowMaximizedEvent) {
          onChanged(true);
        } else if (event is WindowRestoredEvent) {
          onChanged(false);
        }
      });
    } catch (_) {
      return null;
    }
  }

  static void removeMaximizedListener(int? listenerId) {
    if (listenerId == null) return;
    _guard(
      'removeMaximizedListener',
      () => WindowManager.instance.removeListener(listenerId),
    );
  }

  static int? addFullscreenListener(void Function(bool isFullscreen) onChanged) {
    try {
      final windowId = current?.id;
      return WindowManager.instance.addListener((event) {
        if (windowId != null && event.windowId != windowId) return;
        if (event is WindowEnteredFullScreenEvent) {
          onChanged(true);
        } else if (event is WindowExitedFullScreenEvent) {
          onChanged(false);
        }
      });
    } catch (_) {
      return null;
    }
  }

  static void removeFullscreenListener(int? listenerId) {
    if (listenerId == null) return;
    _guard(
      'removeFullscreenListener',
      () => WindowManager.instance.removeListener(listenerId),
    );
  }
}
