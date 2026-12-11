import 'package:nativeapi_flutter/nativeapi_flutter.dart';
import 'package:novyse/core/config/global.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/ui/components/window/desktop_window_controller.dart';
import 'package:novyse/ui/components/window/window_style.dart';

abstract final class DesktopTrayController {
  static TrayIcon? _trayIcon;
  static Menu? _menu;
  static MenuItem? _openItem;
  static MenuItem? _quitItem;
  static int? _listenerId;

  static bool get isInitialized => _trayIcon != null;

  static Future<void> init() async {
    if (!DesktopWindowController.isCustomChromeEnabled) return;
    if (_trayIcon != null) return;
    try {
      if (!TrayManager.instance.isSupported()) return;
    } catch (_) {
      return;
    }
    try {
      final l10n = lookupAppL10n();
      final trayIcon =
          TrayIcon.createWithIdentifier('novyse');
      if (trayIcon == null) return;
      trayIcon.setTooltip(appName);

      final menu = Menu.create();
      if (menu == null) {
        trayIcon.dispose();
        return;
      }
      if (Menu.isBackendSupported(MenuBackend.winUi3)) {
        menu.setBackend(MenuBackend.winUi3);
      }
      final openItem = MenuItem.createWithLabelAndType(
        l10n.trayOpen,
        MenuItemType.normal,
      );
      final quitItem = MenuItem.createWithLabelAndType(
        l10n.trayQuit,
        MenuItemType.normal,
      );
      if (openItem == null || quitItem == null) {
        openItem?.dispose();
        quitItem?.dispose();
        menu.dispose();
        trayIcon.dispose();
        return;
      }
      openItem.addListener((event) {
        if (event is MenuItemClickedEvent) {
          DesktopWindowController.showWindow();
        }
      });
      quitItem.addListener((event) {
        if (event is MenuItemClickedEvent) {
          DesktopWindowController.quitApp();
        }
      });
      menu.addItem(openItem);
      menu.addItem(quitItem);
      trayIcon.setContextMenu(menu);
      trayIcon.setContextMenuTrigger(ContextMenuTrigger.rightClicked);
      _listenerId = trayIcon.addListener((event) {
        if (event is TrayIconClickedEvent ||
            event is TrayIconDoubleClickedEvent) {
          DesktopWindowController.toggleWindow();
        }
      });
      trayIcon.setVisible(true);
      _trayIcon = trayIcon;
      setIconAsset(WindowDefaults.trayIconAsset);
      _menu = menu;
      _openItem = openItem;
      _quitItem = quitItem;
    } catch (e) {
      AppLog.error(LogEvents.desktop, message: 'tray init failed', err: e);
      await dispose();
    }
  }

  static void refreshLabels() {
    _guard('refreshLabels', () {
      final l10n = lookupAppL10n();
      _openItem?.label = l10n.trayOpen;
      _quitItem?.label = l10n.trayQuit;
      _trayIcon?.setTooltip(appName);
    });
  }

  /// Updates the tray glyph from a Flutter asset path (PNG).
  static void setIconAsset(String asset) {
    _guard('setIconAsset', () {
      final tray = _trayIcon;
      if (tray == null) return;
      final icon = ImageAsset.fromAsset(asset);
      if (icon != null) tray.icon = icon;
    });
  }

  static void _guard(String op, void Function() fn) {
    try {
      fn();
    } catch (e) {
      AppLog.warn(LogEvents.desktop, message: 'tray operation failed', data: <String, Object?>{'op': op}, err: e);
    }
  }

  static Future<void> dispose() async {
    _guard('removeListener', () {
      if (_listenerId != null && _trayIcon != null) {
        _trayIcon!.removeListener(_listenerId!);
      }
    });
    _guard('disposeOpenItem', () => _openItem?.dispose());
    _guard('disposeQuitItem', () => _quitItem?.dispose());
    _guard('disposeMenu', () => _menu?.dispose());
    _guard('disposeTray', () => _trayIcon?.dispose());
    _listenerId = null;
    _openItem = null;
    _quitItem = null;
    _menu = null;
    _trayIcon = null;
  }
}

