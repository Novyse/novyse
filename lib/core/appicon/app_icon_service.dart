import 'package:flutter_dynamic_launcher_icon/flutter_dynamic_launcher_icon.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novyse/core/appicon/app_icon_catalog.dart';
import 'package:novyse/core/appicon/app_icon_desktop.dart';
import 'package:novyse/core/appicon/app_icon_favicon.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/utils/platform.dart';

/// Applies the selected launcher / window icon.
///
/// Platform notes:
/// - Android: request saved by the plugin and applied when the app goes to
///   background (toggling `activity-alias` would otherwise kill the
///   foreground app). Only pre-built aliases can be used.
/// - iOS: alternate icons apply immediately with a system alert.
/// - Windows / Linux / macOS: best-effort window/dock/tray update via
///   nativeapi; Linux also writes a user hicolor override. Not equivalent
///   to a permanent Start-menu / .exe resource change.
/// - Web: swaps the browser favicon with the desktop artwork; the static PWA manifest icons are left untouched.
/// - Others: no-op (preferences are still persisted by the UI).
///
/// The backend is injectable so the draft store stays unit-testable.
class AppIconService {
  final Future<void> Function(String? alias) _changeIcon;
  final Future<String?> Function() _currentIcon;
  final Future<bool> Function() _isSupported;
  final Future<bool> Function(String iconId) _applyDesktop;
  final Future<bool> Function(String iconId) _applyFavicon;

  AppIconService({
    Future<void> Function(String? alias)? changeIcon,
    Future<String?> Function()? currentIcon,
    Future<bool> Function()? isSupported,
    Future<bool> Function(String iconId)? applyDesktop,
    Future<bool> Function(String iconId)? applyFavicon,
  }) : _changeIcon =
           changeIcon ??
           ((alias) => FlutterDynamicLauncherIcon.changeIcon(alias)),
       _currentIcon =
           currentIcon ?? (() => FlutterDynamicLauncherIcon.alternateIconName),
       _isSupported =
           isSupported ?? (() => FlutterDynamicLauncherIcon.isSupported),
       _applyDesktop = applyDesktop ?? AppIconDesktop.applyIconId,
       _applyFavicon =
           applyFavicon ??
           ((iconId) => AppIconFavicon.applyAsset(
             AppIconCatalog.desktopArtwork(iconId),
           ));

  /// Whether the running platform can change the visible app icon.
  Future<bool> get supportsDynamicIcons async {
    if (isDesktop) return true;
    if (isWeb) return true;
    if (!isMobile) return false;
    try {
      return await _isSupported();
    } catch (e) {
      AppLog.warn(LogEvents.appIcon, message: 'support check failed', err: e);
      return false;
    }
  }

  /// Applies [alias] (see `AppIconCatalog.resolveAlias`); `null` resets
  /// to the system default icon. No-op on unsupported platforms; throws
  /// on native failure for mobile.
  Future<void> applyAlias(String? alias) async {
    final iconId =
        AppIconCatalog.selectionForAlias(alias) ?? AppIconCatalog.defaultIconId;
    await applyIconId(iconId);
  }

  /// Applies the catalog glyph [iconId] on the current platform.
  Future<void> applyIconId(String iconId) async {
    if (!await supportsDynamicIcons) {
      AppLog.debug(LogEvents.appIcon, message: 'dynamic icons unsupported', data: <String, Object?>{'slug': iconId});
      return;
    }
    if (isDesktop) {
      await _applyDesktop(iconId);
      return;
    }
    if (isWeb) {
      await _applyFavicon(iconId);
      return;
    }
    final alias = AppIconCatalog.resolveAlias(iconId: iconId);
    await _changeIcon(alias);
  }

  /// Currently active mobile alias, or `null` for the default launcher icon.
  /// Desktop has no OS-reported value; returns `null`.
  Future<String?> currentAlias() async {
    if (!isMobile) return null;
    if (!await supportsDynamicIcons) return null;
    try {
      return await _currentIcon();
    } catch (e) {
      AppLog.warn(LogEvents.appIcon, message: 'alternate icon read failed', err: e);
      return null;
    }
  }
}

final appIconServiceProvider = Provider<AppIconService>((ref) {
  return AppIconService();
});
