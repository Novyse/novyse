library;

import 'dart:io' as io;

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;

import '../utils/platform.dart';
import 'updater_keys.dart';
import 'windows_install_kind.dart';

/// Override can-self-update check for testing purposes.
@visibleForTesting
bool? debugOverrideCanSelfUpdate;

/// Pure self-update rule, kept free of I/O for testability.
///
/// - macOS: always false (builds are uncertified, no privileged helper).
/// - Linux: only user-writable portable installs.
/// - Windows: only direct portable installs (MSI / Program Files excluded).
/// - Anything store/system managed, non-desktop, or without trusted keys:
///   always false.
bool canSelfUpdate({
  required AppPlatform platform,
  required AppOS os,
  required AppInstallSource source,
  required bool installWritable,
  required bool hasTrustedKeys,
  WindowsInstallKind windowsKind = WindowsInstallKind.portable,
}) {
  if (platform != AppPlatform.desktop) return false;
  if (!hasTrustedKeys) return false;
  if (source != AppInstallSource.direct) return false;
  if (os == AppOS.macos) return false;
  if (os == AppOS.windows && windowsKind != WindowsInstallKind.portable) {
    return false;
  }
  if (os == AppOS.linux && !installWritable) return false;
  return true;
}

/// Probes whether the directory containing the running executable is
/// writable by creating and deleting a temporary dotfile.
bool isInstallDirectoryWritable() {
  try {
    final exeFile = io.File(io.Platform.resolvedExecutable);
    final installDir = exeFile.parent;
    if (!installDir.existsSync()) return false;
    final probe = io.File(
      '${installDir.path}${io.Platform.pathSeparator}.updater_probe_${io.pid}',
    );
    probe.writeAsStringSync('');
    probe.deleteSync();
    return true;
  } catch (_) {
    return false;
  }
}

WindowsInstallKind? _windowsInstallKindCache;

/// Cached Windows install-kind probe for the running build.
WindowsInstallKind windowsInstallKindForInstallation() {
  if (currentOS != AppOS.windows) return WindowsInstallKind.portable;
  return _windowsInstallKindCache ??= detectWindowsInstallKind();
}

/// Live entry point: do not call the pure [canSelfUpdate] directly from UI.
bool canSelfUpdateInstallation() {
  if (debugOverrideCanSelfUpdate != null) {
    return debugOverrideCanSelfUpdate!;
  }
  if (kIsWeb) return false;
  return canSelfUpdate(
    platform: currentPlatform,
    os: currentOS,
    source: currentInstallSource,
    // The writability gate applies to Linux portable installs only.
    installWritable: currentOS != AppOS.linux || isInstallDirectoryWritable(),
    hasTrustedKeys: trustedReleasePublicKeys.isNotEmpty,
    windowsKind: windowsInstallKindForInstallation(),
  );
}
