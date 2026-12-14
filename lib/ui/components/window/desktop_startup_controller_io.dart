import 'dart:io' show Directory, File, Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nativeapi_flutter/nativeapi_flutter.dart';
import 'package:novyse/core/config/global.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/settings/settings_controller.dart';
import 'package:novyse/core/utils/platform.dart';

/// Keeps "open on startup" aligned with the operating system.
abstract final class DesktopStartupController {

  static bool get isSupported {
    if (kIsWeb) return false;
    if (!(Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      return false;
    }
    // Linux needs no native plugin: the entry is a plain file.
    if (Platform.isLinux) return true;
    try {
      return LaunchAtLogin.isSupported();
    } catch (_) {
      return false;
    }
  }

  static bool get isEnabled {
    if (!isSupported) return false;
    return Platform.isLinux ? _linuxEntryExists : _nativeIsEnabled();
  }

  static Future<bool> setOpenOnStartup({
    required bool enabled,
    bool openInBackground = false,
  }) async {
    if (!isSupported) return false;
    if (Platform.isLinux) {
      return _setLinux(enabled: enabled, openInBackground: openInBackground);
    }
    return _setNative(enabled: enabled, openInBackground: openInBackground);
  }

  static Future<void> syncWithSettings({
    required bool openOnStartup,
    required bool openInBackground,
  }) async {
    if (!isSupported) return;
    try {
      await setOpenOnStartup(
        enabled: openOnStartup,
        openInBackground: openInBackground,
      );
    } catch (e) {
      AppLog.warn(
        LogEvents.desktop,
        message: 'startup sync with settings failed',
        err: e,
      );
    }
  }

  /// Applies the saved settings to the system.
  static Future<void> sync(WidgetRef ref) async {
    if (!isSupported) return;
    try {
      final openOnStartup =
          ref.read(settingValueProvider('system.openOnStartup')) as bool? ??
          false;
      final openInBackground =
          ref.read(settingValueProvider('system.openInBackground')) as bool? ??
          false;
      await syncWithSettings(
        openOnStartup: openOnStartup,
        openInBackground: openInBackground,
      );
    } catch (e) {
      AppLog.warn(LogEvents.desktop, message: 'startup sync failed', err: e);
    }
  }

  static bool _nativeIsEnabled() {
    LaunchAtLogin? launcher;
    try {
      launcher = LaunchAtLogin.createWithIdAndDisplayName(appId, appName);
      return launcher?.isEnabled ?? false;
    } catch (e) {
      AppLog.warn(
        LogEvents.desktop,
        message: 'startup enabled check failed',
        err: e,
      );
      return false;
    } finally {
      launcher?.dispose();
    }
  }

  static bool _setNative({
    required bool enabled,
    required bool openInBackground,
  }) {
    LaunchAtLogin? launcher;
    try {
      launcher = LaunchAtLogin.createWithIdAndDisplayName(appId, appName);
      if (launcher == null) return false;
      if (!enabled) return launcher.disable();
      final command = _launchCommand;
      if (command.isNotEmpty) {
        launcher.setProgram(
          command,
          openInBackground ? const <String>['--hidden'] : const <String>[],
        );
      }
      return launcher.enable();
    } catch (e) {
      AppLog.warn(LogEvents.desktop, message: 'startup toggle failed', err: e);
      return false;
    } finally {
      launcher?.dispose();
    }
  }

  static bool _setLinux({
    required bool enabled,
    required bool openInBackground,
  }) {
    if (enabled) {
      _writeLinuxEntry(openInBackground: openInBackground);
    } else {
      _removeLinuxEntry();
    }
    return _linuxEntryExists == enabled;
  }

  static bool get _linuxEntryExists {
    final file = _linuxEntryFile;
    if (file == null) return false;
    try {
      if (!file.existsSync()) return false;
      final content = file.readAsStringSync();
      return !content.contains('Hidden=true') &&
          !content.contains('X-GNOME-Autostart-enabled=false');
    } catch (e) {
      AppLog.warn(
        LogEvents.desktop,
        message: 'linux enabled check failed',
        err: e,
      );
      return false;
    }
  }

  static bool _writeLinuxEntry({required bool openInBackground}) {
    final file = _linuxEntryFile;
    if (file == null) {
      AppLog.warn(
        LogEvents.desktop,
        message: 'linux autostart dir unknown',
        data: <String, Object?>{'source': currentInstallSource.name},
      );
      return false;
    }
    try {
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(
        _linuxEntryContent(openInBackground: openInBackground),
        flush: true,
      );
      return true;
    } catch (e) {
      AppLog.warn(
        LogEvents.desktop,
        message: 'linux desktop entry write failed',
        data: <String, Object?>{'path': file.path},
        err: e,
      );
      return false;
    }
  }

  static bool _removeLinuxEntry() {
    final file = _linuxEntryFile;
    if (file == null) return false;
    try {
      if (file.existsSync()) file.deleteSync();
      return true;
    } catch (e) {
      AppLog.warn(
        LogEvents.desktop,
        message: 'linux desktop entry remove failed',
        data: <String, Object?>{'path': file.path},
        err: e,
      );
      return false;
    }
  }

  static String _linuxEntryContent({required bool openInBackground}) {
    final exec = _launchCommand;
    final quoted = exec.contains(' ') ? '"$exec"' : exec;
    return <String>[
      '[Desktop Entry]',
      'Type=Application',
      'Name=$appName',
      'GenericName=Chat & VoIP Client',
      'Comment=$appDescription',
      'Exec=$quoted${openInBackground ? ' --hidden' : ''}',
      'Icon=$appId',
      'Terminal=false',
      'Categories=$linuxCategories',
      'StartupWMClass=novyse',
      'X-GNOME-Autostart-enabled=true',
      'Hidden=false',
      'X-KDE-autostart-after=panel',
      '',
    ].join('\n');
  }

  static File? get _linuxEntryFile {
    final dir = _linuxAutostartDir;
    return dir == null ? null : File('$dir/$appId.desktop');
  }

  /// Folder the desktop session reads autostart entries from.
  static String? get _linuxAutostartDir {
    final configHome = _configHome;
    return configHome == null ? null : '$configHome/autostart';
  }

  static String? get _configHome {
    // A snap replaces HOME and XDG_CONFIG_HOME with paths inside its own
    // sandbox, and the session never reads those. Use the real config folder
    // in that case.
    final isolated = currentInstallSource == AppInstallSource.snapStore ||
        currentInstallSource == AppInstallSource.flathub;
    if (!isolated) return _xdgConfigHome ?? _defaultConfigHome;
    final realHome = _realHome;
    return realHome == null ? null : '$realHome/.config';
  }

  static String? get _defaultConfigHome {
    final home = _home;
    return home == null ? null : '$home/.config';
  }

  /// Real home of the user, also when the app runs inside a Snap.
  static String? get _realHome {
    if (currentInstallSource != AppInstallSource.snapStore) return _home;
    final realHome = Platform.environment['SNAP_REAL_HOME'];
    if (realHome != null && realHome.isNotEmpty) return realHome;
    final userData = Platform.environment['SNAP_USER_DATA'];
    if (userData == null || userData.isEmpty) return null;
    try {
      return Directory(userData).parent.parent.parent.path;
    } catch (_) {
      return null;
    }
  }

  /// Command the desktop session runs at login.
  static String get _launchCommand {
    if (currentInstallSource == AppInstallSource.snapStore) {
      final snapName = Platform.environment['SNAP_NAME'];
      return '/snap/bin/${snapName ?? packageName}';
    }
    final appImage = Platform.environment['APPIMAGE'];
    if (appImage != null && appImage.isNotEmpty) return appImage;
    return Platform.resolvedExecutable;
  }

  static String? get _xdgConfigHome {
    final xdg = Platform.environment['XDG_CONFIG_HOME'];
    return xdg == null || xdg.isEmpty ? null : xdg;
  }

  static String? get _home {
    final home = Platform.environment['HOME'];
    return home == null || home.isEmpty ? null : home;
  }
}
