import '../utils/platform.dart';
import 'linux_package_kind.dart';
import 'windows_install_kind.dart';

/// What the update page should explain for the running installation.
enum InstallGuidance {
  /// No extra guidance (self-update capable install).
  none,

  /// Snap-managed: store banner plus the copyable refresh command.
  snapStore,

  /// Flatpak-managed: store banner plus the copyable update command.
  flathub,

  /// RPM install: no in-app update, download the .rpm from the website.
  linuxRpm,

  /// DEB install: no in-app update, download the .deb from the website.
  linuxDeb,

  /// AppImage: no in-app update, download and replace the file.
  linuxAppImage,

  /// Other system install: generic manual-download guidance.
  linuxSystemUnknown,

  /// macOS builds are uncertified: no in-app update.
  macOSUncertified,

  /// Install directory is not writable: no in-app update.
  readOnlyInstall,

  /// Windows MSI install: update with a fresh MSI from the website.
  windowsMsi,

  /// Windows per-machine install under Program Files: no in-app update.
  windowsProtected,
}

/// Pure guidance resolver for the update page.
InstallGuidance resolveInstallGuidance({
  required AppOS os,
  required AppInstallSource source,
  LinuxPackageKind linuxKind = LinuxPackageKind.portable,
  required bool installWritable,
  WindowsInstallKind windowsKind = WindowsInstallKind.portable,
}) {
  if (os == AppOS.macos) return InstallGuidance.macOSUncertified;
  switch (source) {
    case AppInstallSource.snapStore:
      return InstallGuidance.snapStore;
    case AppInstallSource.flathub:
      return InstallGuidance.flathub;
    case AppInstallSource.systemPackage:
      if (os == AppOS.windows) {
        return switch (windowsKind) {
          WindowsInstallKind.msi => InstallGuidance.windowsMsi,
          WindowsInstallKind.protected ||
          WindowsInstallKind.portable => InstallGuidance.windowsProtected,
        };
      }
      if (os != AppOS.linux) return InstallGuidance.none;
      return switch (linuxKind) {
        LinuxPackageKind.appimage => InstallGuidance.linuxAppImage,
        LinuxPackageKind.rpm => InstallGuidance.linuxRpm,
        LinuxPackageKind.deb => InstallGuidance.linuxDeb,
        _ => InstallGuidance.linuxSystemUnknown,
      };
    case AppInstallSource.playStore:
    case AppInstallSource.direct:
      break;
  }
  if (os == AppOS.windows) {
    return switch (windowsKind) {
      WindowsInstallKind.msi => InstallGuidance.windowsMsi,
      WindowsInstallKind.protected => InstallGuidance.windowsProtected,
      WindowsInstallKind.portable => InstallGuidance.none,
    };
  }
  if (os == AppOS.linux && !installWritable) {
    return InstallGuidance.readOnlyInstall;
  }
  return InstallGuidance.none;
}
