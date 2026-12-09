import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;

/// How the running Windows build was installed.
///
/// The desktop updater helper only supports portable installs that it can
/// replace without elevation. MSI installs live under Program Files and are
/// managed by Windows Installer, so they must update through a fresh MSI.
enum WindowsInstallKind { portable, msi, protected }

/// Pure Windows install-kind rule, kept free of I/O for testability.
WindowsInstallKind resolveWindowsInstallKind({
  required bool msiRegistered,
  required bool installInProtectedRoot,
}) {
  if (msiRegistered) return WindowsInstallKind.msi;
  if (installInProtectedRoot) return WindowsInstallKind.protected;
  return WindowsInstallKind.portable;
}

/// One entry of the Windows uninstall registry, as printed by `reg query`.
class WindowsUninstallEntry {
  const WindowsUninstallEntry({
    required this.keyPath,
    this.displayName,
    this.installLocation,
    this.uninstallString,
    this.windowsInstaller,
  });

  final String keyPath;
  final String? displayName;
  final String? installLocation;
  final String? uninstallString;
  final int? windowsInstaller;
}

/// Parses the output of `reg query <uninstall-key> /s`.
///
/// The registry value names (`DisplayName`, `InstallLocation`,
/// `WindowsInstaller`) and types (`REG_SZ`, `REG_DWORD`) are stable across
/// Windows locales; only the surrounding error text is localized.
@visibleForTesting
List<WindowsUninstallEntry> parseWindowsUninstallEntries(String output) {
  final entries = <WindowsUninstallEntry>[];
  String? keyPath;
  String? displayName;
  String? installLocation;
  String? uninstallString;
  int? windowsInstaller;

  void flush() {
    if (keyPath == null) return;
    entries.add(
      WindowsUninstallEntry(
        keyPath: keyPath,
        displayName: displayName,
        installLocation: installLocation,
        uninstallString: uninstallString,
        windowsInstaller: windowsInstaller,
      ),
    );
    displayName = null;
    installLocation = null;
    uninstallString = null;
    windowsInstaller = null;
  }

  final valuePattern = RegExp(r'^\s+(\S+)\s+(REG_[A-Z_]+)\s?(.*)$');
  for (final rawLine in output.split(RegExp(r'\r?\n'))) {
    final line = rawLine.trimRight();
    if (line.startsWith('HKEY_')) {
      flush();
      keyPath = line.trim();
      continue;
    }
    if (line.trim().isEmpty) {
      flush();
      keyPath = null;
      continue;
    }
    final match = valuePattern.firstMatch(line);
    if (match == null || keyPath == null) continue;
    final name = match.group(1)!;
    final type = match.group(2)!;
    final data = match.group(3)!.trim();
    switch (name) {
      case 'DisplayName':
        if (type == 'REG_SZ' || type == 'REG_EXPAND_SZ') {
          displayName = data;
        }
      case 'InstallLocation':
        if (type == 'REG_SZ' || type == 'REG_EXPAND_SZ') {
          installLocation = data;
        }
      case 'UninstallString':
        if (type == 'REG_SZ' || type == 'REG_EXPAND_SZ') {
          uninstallString = data;
        }
      case 'WindowsInstaller':
        if (type == 'REG_DWORD') {
          windowsInstaller = int.tryParse(
            data.startsWith('0x') ? data.substring(2) : data,
            radix: data.startsWith('0x') ? 16 : 10,
          );
        }
    }
  }
  flush();
  return entries;
}

/// Whether [executablePath] is inside a protected Program Files root.
@visibleForTesting
bool isExecutableInProtectedRoot(
  String executablePath, {
  Map<String, String>? environment,
}) {
  final env = environment ?? Platform.environment;
  final roots = <String?>[
    env['ProgramFiles'],
    env['ProgramW6432'],
    env['ProgramFiles(x86)'],
  ].whereType<String>().where((root) => root.trim().isNotEmpty);
  final executable = _normalizeWindowsPath(executablePath);
  for (final root in roots) {
    final normalized = _normalizeWindowsPath(root);
    if (normalized.isEmpty) continue;
    if (executable == normalized || executable.startsWith('$normalized\\')) {
      return true;
    }
  }
  return false;
}

String _normalizeWindowsPath(String path) => path
    .trim()
    .replaceAll('/', '\\')
    .replaceAll(RegExp(r'\\+$'), '')
    .toLowerCase();

/// Finds an MSI uninstall entry for [productName].
///
/// MSI packages set `WindowsInstaller=1`. The display name is matched as a
/// prefix because WiX may append a version. When the install location is
/// present it must contain the running executable, so a stale entry for a
/// previous installation does not disable updates for a portable copy.
@visibleForTesting
bool hasMsiUninstallEntry(
  List<WindowsUninstallEntry> entries, {
  required String productName,
  String? executablePath,
}) {
  final normalizedProduct = productName.trim().toLowerCase();
  if (normalizedProduct.isEmpty) return false;
  final executable = executablePath == null
      ? null
      : _normalizeWindowsPath(executablePath);
  for (final entry in entries) {
    final displayName = entry.displayName?.trim().toLowerCase();
    if (displayName == null || displayName.isEmpty) continue;
    if (!displayName.startsWith(normalizedProduct)) continue;
    final isMsi =
        entry.windowsInstaller == 1 ||
        (entry.uninstallString?.toLowerCase().contains('msiexec') ?? false);
    if (!isMsi) continue;
    final installLocation = entry.installLocation?.trim();
    if (installLocation != null && installLocation.isNotEmpty) {
      if (executable == null) continue;
      final normalizedLocation = _normalizeWindowsPath(installLocation);
      if (executable != normalizedLocation &&
          !executable.startsWith('$normalizedLocation\\')) {
        continue;
      }
    }
    return true;
  }
  return false;
}

/// Detects whether this Windows install is MSI-managed.
bool detectWindowsMsiInstall({
  required String productName,
  String? executablePath,
}) {
  if (!Platform.isWindows) return false;
  final exe = executablePath ?? Platform.resolvedExecutable;
  const uninstallRoots = [
    r'HKLM\Software\Microsoft\Windows\CurrentVersion\Uninstall',
    r'HKLM\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall',
    r'HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall',
  ];
  for (final root in uninstallRoots) {
    try {
      final result = Process.runSync('reg.exe', ['query', root, '/s']);
      if (result.exitCode != 0) continue;
      final output = result.stdout;
      if (output is! String || output.isEmpty) continue;
      if (hasMsiUninstallEntry(
        parseWindowsUninstallEntries(output),
        productName: productName,
        executablePath: exe,
      )) {
        return true;
      }
    } catch (_) {
      // Registry probing is best-effort; the Program Files fallback still
      // catches the common per-machine install.
    }
  }
  return false;
}

/// Live Windows install-kind detection. Non-Windows hosts are portable.
WindowsInstallKind detectWindowsInstallKind({
  String productName = 'Novyse',
  String? executablePath,
}) {
  if (!Platform.isWindows) return WindowsInstallKind.portable;
  final exe = executablePath ?? Platform.resolvedExecutable;
  return resolveWindowsInstallKind(
    msiRegistered: detectWindowsMsiInstall(
      productName: productName,
      executablePath: exe,
    ),
    installInProtectedRoot: isExecutableInProtectedRoot(exe),
  );
}
