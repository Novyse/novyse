import 'dart:io' as io;

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:package_info_plus/package_info_plus.dart';

/// The operating system the app is running on.
enum AppOS { android, ios, macos, linux, windows, fuchsia, web }

/// High-level platform category.
enum AppPlatform { mobile, desktop, web }

/// Distribution source used to install the running app.
enum AppInstallSource { direct, playStore, snapStore, flathub, systemPackage }

final AppOS _detectedOS = _detectOS();

/// Override OS for testing purposes.
@visibleForTesting
AppOS? debugOverrideOS;

/// Detects the current [AppOS].
AppOS get currentOS => debugOverrideOS ?? _detectedOS;

/// Override platform for testing purposes.
@visibleForTesting
AppPlatform? debugOverridePlatform;

/// Detects the current [AppPlatform] category.
AppPlatform get currentPlatform => debugOverridePlatform ?? _detectPlatform();

/// Whether the app runs on a desktop OS (Windows, Linux or macOS).
bool get isDesktop => currentPlatform == AppPlatform.desktop;

/// Whether the app runs on a mobile OS (Android or iOS).
bool get isMobile => currentPlatform == AppPlatform.mobile;

/// Whether the app runs in a browser.
bool get isWeb => currentPlatform == AppPlatform.web;

/// Override install source for testing purposes.
@visibleForTesting
AppInstallSource? debugOverrideInstallSource;

AppInstallSource? _androidInstallSource;

/// Resolves the install source only when asked, then caches it.
Future<AppInstallSource> resolveInstallSource() async {
  final override = debugOverrideInstallSource;
  if (override != null) return override;
  if (currentOS != AppOS.android) return _detectInstallSource();

  final cached = _androidInstallSource;
  if (cached != null) return cached;

  try {
    final installer = (await PackageInfo.fromPlatform()).installerStore;
    return _androidInstallSource =
        installer == 'com.android.vending' ||
            installer == 'com.google.android.finsky'
        ? AppInstallSource.playStore
        : AppInstallSource.direct;
  } catch (_) {
    return _androidInstallSource = AppInstallSource.direct;
  }
}

/// Detects whether this installation is direct or managed by an app store.
AppInstallSource get currentInstallSource =>
    debugOverrideInstallSource ?? _detectInstallSource();

AppOS _detectOS() {
  if (kIsWeb) return AppOS.web;
  if (io.Platform.isAndroid) return AppOS.android;
  if (io.Platform.isIOS) return AppOS.ios;
  if (io.Platform.isMacOS) return AppOS.macos;
  if (io.Platform.isLinux) return AppOS.linux;
  if (io.Platform.isWindows) return AppOS.windows;
  if (io.Platform.isFuchsia) return AppOS.fuchsia;
  return AppOS.web; // fallback
}

AppPlatform _detectPlatform() {
  if (kIsWeb) return AppPlatform.web;
  if (io.Platform.isAndroid || io.Platform.isIOS) return AppPlatform.mobile;
  if (io.Platform.isMacOS || io.Platform.isWindows || io.Platform.isLinux) {
    return AppPlatform.desktop;
  }
  return AppPlatform.web;
}

AppInstallSource _detectInstallSource() {
  if (currentOS == AppOS.android) {
    return _androidInstallSource ?? AppInstallSource.direct;
  }
  if (currentOS == AppOS.linux) {
    final environment = io.Platform.environment;
    if (environment.containsKey('SNAP') ||
        environment.containsKey('SNAP_NAME')) {
      return AppInstallSource.snapStore;
    }
    if (environment.containsKey('FLATPAK_ID') ||
        io.File('/.flatpak-info').existsSync()) {
      return AppInstallSource.flathub;
    }
    if (environment.containsKey('APPIMAGE')) {
      return AppInstallSource.systemPackage;
    }
    final resolved = io.Platform.resolvedExecutable;
    if (resolved.startsWith('/opt/') ||
        resolved.startsWith('/usr/') ||
        resolved.startsWith('/var/') ||
        resolved.startsWith('/etc/')) {
      return AppInstallSource.systemPackage;
    }
  }
  return AppInstallSource.direct;
}

/// Friendly name of the current app distribution source, if store-managed.
String? get currentStoreName => switch (currentInstallSource) {
  AppInstallSource.direct || AppInstallSource.systemPackage => null,
  AppInstallSource.playStore => 'Google Play',
  AppInstallSource.snapStore => 'Snap Store',
  AppInstallSource.flathub => 'Flathub',
};
