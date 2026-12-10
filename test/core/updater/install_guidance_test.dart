import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/updater/install_guidance.dart';
import 'package:novyse/core/updater/linux_package_kind.dart';
import 'package:novyse/core/updater/windows_install_kind.dart';
import 'package:novyse/core/utils/platform.dart';

void main() {
  group('resolveInstallGuidance', () {
    InstallGuidance resolve({
      required AppOS os,
      required AppInstallSource source,
      LinuxPackageKind linuxKind = LinuxPackageKind.portable,
      bool installWritable = true,
      WindowsInstallKind windowsKind = WindowsInstallKind.portable,
    }) {
      return resolveInstallGuidance(
        os: os,
        source: source,
        linuxKind: linuxKind,
        installWritable: installWritable,
        windowsKind: windowsKind,
      );
    }

    test('macOS is always reported as uncertified', () {
      for (final source in AppInstallSource.values) {
        expect(
          resolve(os: AppOS.macos, source: source),
          InstallGuidance.macOSUncertified,
          reason: source.name,
        );
      }
    });

    test('store installs map to their store banner', () {
      expect(
        resolve(os: AppOS.linux, source: AppInstallSource.snapStore),
        InstallGuidance.snapStore,
      );
      expect(
        resolve(os: AppOS.linux, source: AppInstallSource.flathub),
        InstallGuidance.flathub,
      );
      // The store banner wins over the Windows install kind.
      expect(
        resolve(
          os: AppOS.windows,
          source: AppInstallSource.flathub,
          windowsKind: WindowsInstallKind.msi,
        ),
        InstallGuidance.flathub,
      );
    });

    test('Windows system packages follow the install kind', () {
      expect(
        resolve(
          os: AppOS.windows,
          source: AppInstallSource.systemPackage,
          windowsKind: WindowsInstallKind.msi,
        ),
        InstallGuidance.windowsMsi,
      );
      expect(
        resolve(
          os: AppOS.windows,
          source: AppInstallSource.systemPackage,
          windowsKind: WindowsInstallKind.protected,
        ),
        InstallGuidance.windowsProtected,
      );
      expect(
        resolve(
          os: AppOS.windows,
          source: AppInstallSource.systemPackage,
          windowsKind: WindowsInstallKind.portable,
        ),
        InstallGuidance.windowsProtected,
      );
    });

    test('Linux system packages follow the package kind', () {
      const cases = {
        LinuxPackageKind.appimage: InstallGuidance.linuxAppImage,
        LinuxPackageKind.rpm: InstallGuidance.linuxRpm,
        LinuxPackageKind.deb: InstallGuidance.linuxDeb,
        LinuxPackageKind.systemUnknown: InstallGuidance.linuxSystemUnknown,
        LinuxPackageKind.portable: InstallGuidance.linuxSystemUnknown,
        LinuxPackageKind.snap: InstallGuidance.linuxSystemUnknown,
        LinuxPackageKind.flatpak: InstallGuidance.linuxSystemUnknown,
      };
      for (final entry in cases.entries) {
        expect(
          resolve(
            os: AppOS.linux,
            source: AppInstallSource.systemPackage,
            linuxKind: entry.key,
          ),
          entry.value,
          reason: entry.key.name,
        );
      }
    });

    test('system packages on other platforms need no guidance', () {
      expect(
        resolve(os: AppOS.android, source: AppInstallSource.systemPackage),
        InstallGuidance.none,
      );
      expect(
        resolve(os: AppOS.ios, source: AppInstallSource.systemPackage),
        InstallGuidance.none,
      );
      expect(
        resolve(os: AppOS.web, source: AppInstallSource.systemPackage),
        InstallGuidance.none,
      );
    });

    test('Windows direct installs follow the install kind', () {
      expect(
        resolve(
          os: AppOS.windows,
          source: AppInstallSource.direct,
          windowsKind: WindowsInstallKind.msi,
        ),
        InstallGuidance.windowsMsi,
      );
      expect(
        resolve(
          os: AppOS.windows,
          source: AppInstallSource.direct,
          windowsKind: WindowsInstallKind.protected,
        ),
        InstallGuidance.windowsProtected,
      );
      expect(
        resolve(os: AppOS.windows, source: AppInstallSource.direct),
        InstallGuidance.none,
      );
    });

    test('read-only Linux installs cannot self-update', () {
      expect(
        resolve(
          os: AppOS.linux,
          source: AppInstallSource.direct,
          installWritable: false,
        ),
        InstallGuidance.readOnlyInstall,
      );
      expect(
        resolve(
          os: AppOS.linux,
          source: AppInstallSource.playStore,
          installWritable: false,
        ),
        InstallGuidance.readOnlyInstall,
      );
      expect(
        resolve(
          os: AppOS.linux,
          source: AppInstallSource.direct,
          installWritable: true,
        ),
        InstallGuidance.none,
      );
    });

    test('writable mobile installs need no guidance', () {
      expect(
        resolve(os: AppOS.android, source: AppInstallSource.playStore),
        InstallGuidance.none,
      );
      expect(
        resolve(os: AppOS.ios, source: AppInstallSource.direct),
        InstallGuidance.none,
      );
    });
  });

  group('resolveLinuxPackageKind', () {
    LinuxPackageKind resolve(
      AppInstallSource source, {
      bool isAppImage = false,
      Set<String> tokens = const {},
    }) {
      return resolveLinuxPackageKind(
        source: source,
        isAppImage: isAppImage,
        osReleaseTokens: tokens,
      );
    }

    test('store sources win over every other signal', () {
      expect(
        resolve(AppInstallSource.snapStore, isAppImage: true),
        LinuxPackageKind.snap,
      );
      expect(
        resolve(AppInstallSource.flathub, isAppImage: true),
        LinuxPackageKind.flatpak,
      );
    });

    test('direct installs are portable', () {
      expect(resolve(AppInstallSource.direct), LinuxPackageKind.portable);
      expect(resolve(AppInstallSource.playStore), LinuxPackageKind.portable);
    });

    test('AppImage wins over the distro family', () {
      expect(
        resolve(
          AppInstallSource.systemPackage,
          isAppImage: true,
          tokens: {'fedora'},
        ),
        LinuxPackageKind.appimage,
      );
    });

    test('rpm families are detected', () {
      for (final token in ['fedora', 'rhel', 'centos', 'rocky', 'suse']) {
        expect(
          resolve(AppInstallSource.systemPackage, tokens: {token}),
          LinuxPackageKind.rpm,
          reason: token,
        );
      }
      expect(
        resolve(AppInstallSource.systemPackage, tokens: {'arch', 'almalinux'}),
        LinuxPackageKind.rpm,
      );
    });

    test('deb families are detected', () {
      expect(
        resolve(AppInstallSource.systemPackage, tokens: {'debian'}),
        LinuxPackageKind.deb,
      );
      expect(
        resolve(AppInstallSource.systemPackage, tokens: {'arch', 'ubuntu'}),
        LinuxPackageKind.deb,
      );
    });

    test('unknown families fall back to systemUnknown', () {
      expect(
        resolve(AppInstallSource.systemPackage),
        LinuxPackageKind.systemUnknown,
      );
      expect(
        resolve(AppInstallSource.systemPackage, tokens: {'arch'}),
        LinuxPackageKind.systemUnknown,
      );
    });
  });

  group('readOsReleaseTokens', () {
    test('returns lowercase, non-empty tokens', () {
      final tokens = readOsReleaseTokens();

      expect(tokens, isA<Set<String>>());
      for (final token in tokens) {
        expect(token, isNotEmpty);
        expect(token, token.toLowerCase());
      }
    });
  });
}
