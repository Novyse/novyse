import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/updater/windows_install_kind.dart';

void main() {
  group('resolveWindowsInstallKind', () {
    test('MSI wins over the protected path', () {
      expect(
        resolveWindowsInstallKind(
          msiRegistered: true,
          installInProtectedRoot: true,
        ),
        WindowsInstallKind.msi,
      );
    });

    test('Program Files without MSI is protected', () {
      expect(
        resolveWindowsInstallKind(
          msiRegistered: false,
          installInProtectedRoot: true,
        ),
        WindowsInstallKind.protected,
      );
    });

    test('user-writable location is portable', () {
      expect(
        resolveWindowsInstallKind(
          msiRegistered: false,
          installInProtectedRoot: false,
        ),
        WindowsInstallKind.portable,
      );
    });
  });

  group('isExecutableInProtectedRoot', () {
    const env = {
      'ProgramFiles': r'C:\Program Files',
      'ProgramFiles(x86)': r'C:\Program Files (x86)',
    };

    test('matches Program Files case-insensitively', () {
      expect(
        isExecutableInProtectedRoot(
          r'c:\program files\Novyse\novyse.exe',
          environment: env,
        ),
        isTrue,
      );
    });

    test('matches 32-bit Program Files', () {
      expect(
        isExecutableInProtectedRoot(
          r'C:\Program Files (x86)\Novyse\novyse.exe',
          environment: env,
        ),
        isTrue,
      );
    });

    test('does not match a sibling with a common prefix', () {
      expect(
        isExecutableInProtectedRoot(
          r'C:\Program FilesOld\Novyse\novyse.exe',
          environment: env,
        ),
        isFalse,
      );
    });

    test('matches the protected root itself and ignores blank roots', () {
      expect(
        isExecutableInProtectedRoot(r'C:\Program Files', environment: env),
        isTrue,
      );
      expect(
        isExecutableInProtectedRoot(
          r'C:\Program Files\Novyse\novyse.exe',
          environment: const {'ProgramFiles': '   '},
        ),
        isFalse,
      );
    });

    test('reads the process environment when none is passed', () {
      // The Linux test host has no ProgramFiles variables.
      expect(
        isExecutableInProtectedRoot(r'C:\Program Files\Novyse\novyse.exe'),
        isFalse,
      );
    });
  });

  group('parseWindowsUninstallEntries', () {
    test('reads MSI entries and multiple keys', () {
      const output = r'''
HKEY_LOCAL_MACHINE\Software\Microsoft\Windows\CurrentVersion\Uninstall\{A}
    DisplayName    REG_SZ    Novyse
    InstallLocation    REG_SZ    C:\Program Files\Novyse\
    UninstallString    REG_SZ    MsiExec.exe /I{ABC}
    WindowsInstaller    REG_DWORD    0x1

HKEY_LOCAL_MACHINE\Software\Microsoft\Windows\CurrentVersion\Uninstall\Other
    DisplayName    REG_SZ    Other App
    WindowsInstaller    REG_DWORD    0x0
''';
      final entries = parseWindowsUninstallEntries(output);
      expect(entries, hasLength(2));
      expect(entries.first.displayName, 'Novyse');
      expect(entries.first.installLocation, r'C:\Program Files\Novyse\');
      expect(entries.first.uninstallString, 'MsiExec.exe /I{ABC}');
      expect(entries.first.windowsInstaller, 1);
      expect(entries.last.windowsInstaller, 0);
    });

    test('reads expandable strings, decimal DWORDs and skips noise', () {
      const output = r'''
    DisplayName    REG_SZ    Orphan before any key
HKEY_LOCAL_MACHINE\Software\Microsoft\Windows\CurrentVersion\Uninstall\{B}
    DisplayName    REG_EXPAND_SZ    Novyse Beta
    InstallLocation    REG_EXPAND_SZ    %ProgramFiles%\Novyse\
    UninstallString    REG_EXPAND_SZ    MsiExec.exe /X{B}
    WindowsInstaller    REG_DWORD    1
    DisplayName    REG_DWORD    ignored

not a registry line
HKEY_LOCAL_MACHINE\Software\Microsoft\Windows\CurrentVersion\Uninstall\Empty

''';
      final entries = parseWindowsUninstallEntries(output);
      expect(entries, hasLength(2));
      expect(entries.first.displayName, 'Novyse Beta');
      expect(entries.first.installLocation, r'%ProgramFiles%\Novyse\');
      expect(entries.first.uninstallString, 'MsiExec.exe /X{B}');
      expect(entries.first.windowsInstaller, 1);
      expect(entries.last.displayName, isNull);
      expect(entries.last.installLocation, isNull);
      expect(entries.last.uninstallString, isNull);
      expect(entries.last.windowsInstaller, isNull);
    });
  });

  group('hasMsiUninstallEntry', () {
    const msiEntry = WindowsUninstallEntry(
      keyPath: 'key',
      displayName: 'Novyse',
      installLocation: r'C:\Program Files\Novyse\',
      windowsInstaller: 1,
    );

    test('matches the product and install location', () {
      expect(
        hasMsiUninstallEntry(
          const [msiEntry],
          productName: 'Novyse',
          executablePath: r'C:\Program Files\Novyse\novyse.exe',
        ),
        isTrue,
      );
    });

    test(
      'accepts an MSI entry without WindowsInstaller when msiexec is used',
      () {
        expect(
          hasMsiUninstallEntry(
            const [
              WindowsUninstallEntry(
                keyPath: 'key',
                displayName: 'Novyse',
                uninstallString: r'MsiExec.exe /X{ABC}',
              ),
            ],
            productName: 'Novyse',
            executablePath: r'C:\Users\me\Apps\Novyse\novyse.exe',
          ),
          isTrue,
        );
      },
    );

    test('does not treat an Inno uninstall entry as MSI', () {
      expect(
        hasMsiUninstallEntry(
          const [
            WindowsUninstallEntry(
              keyPath: 'key',
              displayName: 'Novyse',
              installLocation: r'C:\Users\me\Apps\Novyse\',
              uninstallString: r'"C:\Users\me\Apps\Novyse\unins000.exe"',
              windowsInstaller: 0,
            ),
          ],
          productName: 'Novyse',
          executablePath: r'C:\Users\me\Apps\Novyse\novyse.exe',
        ),
        isFalse,
      );
    });

    test('rejects a stale entry for another install location', () {
      expect(
        hasMsiUninstallEntry(
          const [msiEntry],
          productName: 'Novyse',
          executablePath: r'C:\Users\me\Apps\Novyse\novyse.exe',
        ),
        isFalse,
      );
    });

    test('rejects another product', () {
      expect(
        hasMsiUninstallEntry(
          const [msiEntry],
          productName: 'Other',
          executablePath: r'C:\Program Files\Novyse\novyse.exe',
        ),
        isFalse,
      );
    });

    test('rejects an empty product name', () {
      expect(
        hasMsiUninstallEntry(
          const [msiEntry],
          productName: '   ',
          executablePath: r'C:\Program Files\Novyse\novyse.exe',
        ),
        isFalse,
      );
    });

    test('skips entries without a usable display name', () {
      expect(
        hasMsiUninstallEntry(
          const [
            WindowsUninstallEntry(keyPath: 'a', windowsInstaller: 1),
            WindowsUninstallEntry(
              keyPath: 'b',
              displayName: '  ',
              windowsInstaller: 1,
            ),
            WindowsUninstallEntry(
              keyPath: 'c',
              displayName: 'Other App',
              windowsInstaller: 1,
            ),
          ],
          productName: 'Novyse',
          executablePath: r'C:\Program Files\Novyse\novyse.exe',
        ),
        isFalse,
      );
    });

    test('uses the exact install location as a match', () {
      expect(
        hasMsiUninstallEntry(
          const [msiEntry],
          productName: ' novyse ',
          executablePath: r'C:\Program Files\Novyse',
        ),
        isTrue,
      );
    });

    test('an entry with a location needs a known executable path', () {
      expect(
        hasMsiUninstallEntry(const [msiEntry], productName: 'Novyse'),
        isFalse,
      );
    });

    test('an entry without a location or with a blank one matches', () {
      expect(
        hasMsiUninstallEntry(
          const [
            WindowsUninstallEntry(
              keyPath: 'no-location',
              displayName: 'Novyse',
              windowsInstaller: 1,
            ),
          ],
          productName: 'Novyse',
        ),
        isTrue,
      );
      expect(
        hasMsiUninstallEntry(
          const [
            WindowsUninstallEntry(
              keyPath: 'blank-location',
              displayName: 'Novyse 1.2',
              installLocation: '   ',
              windowsInstaller: 1,
            ),
          ],
          productName: 'Novyse',
        ),
        isTrue,
      );
    });
  });

  group('Windows host detection', () {
    test('non-Windows hosts report no MSI and a portable install', () {
      expect(detectWindowsMsiInstall(productName: 'Novyse'), isFalse);
      expect(detectWindowsInstallKind(), WindowsInstallKind.portable);
      expect(
        detectWindowsInstallKind(executablePath: r'C:\Novyse\novyse.exe'),
        WindowsInstallKind.portable,
      );
    });
  });
}
