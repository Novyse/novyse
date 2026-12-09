import 'dart:io' as io;

import '../utils/platform.dart';

/// Linux native package kind, used to tailor the manual-update guidance.
/// Only user-writable portable installs (tar/zip) support in-app updates.
enum LinuxPackageKind {
  portable,
  snap,
  flatpak,
  appimage,
  rpm,
  deb,
  systemUnknown,
}

/// Pure Linux package-kind resolver.
///
/// [osReleaseTokens] are the lowercased `ID_LIKE` (fallback `ID`) tokens
/// from `/etc/os-release`.
LinuxPackageKind resolveLinuxPackageKind({
  required AppInstallSource source,
  required bool isAppImage,
  required Set<String> osReleaseTokens,
}) {
  switch (source) {
    case AppInstallSource.snapStore:
      return LinuxPackageKind.snap;
    case AppInstallSource.flathub:
      return LinuxPackageKind.flatpak;
    case AppInstallSource.playStore:
    case AppInstallSource.direct:
      return LinuxPackageKind.portable;
    case AppInstallSource.systemPackage:
      break;
  }
  if (isAppImage) return LinuxPackageKind.appimage;
  const rpmFamilies = {
    'fedora',
    'rhel',
    'centos',
    'rocky',
    'alma',
    'almalinux',
    'opensuse',
    'suse',
    'sles',
    'nobara',
  };
  const debFamilies = {'debian', 'ubuntu'};
  if (osReleaseTokens.any(rpmFamilies.contains)) return LinuxPackageKind.rpm;
  if (osReleaseTokens.any(debFamilies.contains)) return LinuxPackageKind.deb;
  return LinuxPackageKind.systemUnknown;
}

/// Reads lowercased `ID_LIKE` (fallback `ID`) tokens from `/etc/os-release`.
Set<String> readOsReleaseTokens() {
  try {
    final file = io.File('/etc/os-release');
    if (!file.existsSync()) return const {};
    var like = <String>[];
    String? id;
    for (final line in file.readAsLinesSync()) {
      if (line.startsWith('ID_LIKE=')) {
        like = _unquote(line.substring('ID_LIKE='.length))
            .split(RegExp(r'\s+'))
            .where((s) => s.isNotEmpty)
            .toList();
      } else if (line.startsWith('ID=')) {
        id = _unquote(line.substring('ID='.length));
      }
    }
    final tokens = like.isNotEmpty
        ? like
        : (id != null && id.isNotEmpty ? [id] : const <String>[]);
    return tokens.map((t) => t.toLowerCase()).toSet();
  } catch (_) {
    return const {};
  }
}

String _unquote(String value) {
  final v = value.trim();
  if (v.length >= 2 &&
      ((v.startsWith('"') && v.endsWith('"')) ||
          (v.startsWith("'") && v.endsWith("'")))) {
    return v.substring(1, v.length - 1);
  }
  return v;
}

/// Live Linux package-kind detection (reads env + `/etc/os-release`).
LinuxPackageKind detectLinuxPackageKind() {
  if (currentOS != AppOS.linux) return LinuxPackageKind.portable;
  return resolveLinuxPackageKind(
    source: currentInstallSource,
    isAppImage: io.Platform.environment.containsKey('APPIMAGE'),
    osReleaseTokens: readOsReleaseTokens(),
  );
}
