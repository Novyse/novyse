# Building Novyse

All builds and packaging are executed via `./scripts/build.sh <platform> [options]`.
Outputs are generated in the `dist/` directory.

### Deployment identity (`APP_BRANCH`)

`lib/core/config/global.dart` no longer commits the branch: it reads it from the `APP_BRANCH`
build define, so the same sources produce both deployments.

| Build | Produces |
| :--- | :--- |
| `./scripts/build.sh <platform>` on `development` (or any feature branch) | `Novyse.dev`, `com.novyse.dev`, `*.dev.novyse.com` |
| `./scripts/build.sh <platform>` on a `production` checkout | `Novyse`, `com.novyse`, `*.novyse.com` |
| `APP_BRANCH=production ./scripts/build.sh <platform>` | production, from any branch (explicit override) |
| CI `build.yml` with `ref: production` | production |

- `scripts/platform/common.sh` is the only resolver (`APP_BRANCH` → `GITHUB_REF_NAME` → current git branch). Any other value (`prod`, `Production`, empty) aborts the build before it starts.
- The platform files that Xcode, the browser and the installers must read — `ios/Flutter/AppEnvironment.xcconfig`, `ios/Runner/Runner.entitlements`, `macos/Runner/Configs/AppEnvironment.xcconfig`, `macos/Runner/Configs/AppInfo.xcconfig`, `web/index.html`, `web/manifest.json` — stay **committed with the development values** on both branches. `build.sh` and `run.sh` snapshot and restore them, and `scripts/check/check-generated.sh` fails the build if a tracked file is still modified afterwards. Nothing there is ever edited by hand.
- Invariant: a `production` ref always produces production metadata. Nothing else does. Corollary: reading those files straight from the `production` branch (instead of from a built artifact) shows `.dev` values — only the artifact carries the deployment identity.

### Platforms & Supported Formats

- **Linux:**
  - **Command:** `./scripts/build.sh linux`
  - **Formats:** `tarball` (`novyse-<version>-linux.tar.gz`), `deb` (`novyse-<version>-linux.deb`), `appimage` (`novyse-<version>-linux.AppImage`), `rpm` (`novyse-<version>-linux.rpm`), `snap` (`novyse-<version>-linux.snap`), `flatpak` (`novyse-<version>-linux.flatpak`)
  - Dev: `novyse-dev-<version>-linux.deb`, ...
- **Windows:**
  - **Command:** `./scripts/build.sh windows`
  - **Formats:** `exe` (`novyse-<version>-windows-setup.exe`), `portable` (`novyse-<version>-windows-portable.exe`), `msi` (`novyse-<version>-windows-setup.msi`)
  - Dev: `novyse-dev-<version>-windows-setup.exe`, ...
- **macOS:**
  - **Command:** `./scripts/build.sh macos`
  - **Formats:** `zip` (`novyse-<version>-macos.zip`), `dmg` (`novyse-<version>-macos.dmg`)
  - Dev: `novyse-dev-<version>-macos.zip`, `novyse-dev-<version>-macos.dmg`
- **Android:**
  - **Command:** `./scripts/build.sh android`
  - **Formats:** `apk` (`novyse-<version>-android-universal.apk`, `novyse-<version>-android-<abi>.apk` per split), `aab` (`novyse-<version>-android.aab`)
  - Dev: `novyse-dev-<version>-android-universal.apk`, `novyse-dev-<version>-android.aab`
- **iOS:**
  - **Command:** `./scripts/build.sh ios`
  - **Formats:** `xcarchive` (`novyse-<version>-ios.xcarchive.zip` / `novyse-dev-<version>-ios.xcarchive.zip`)
- **Web:**
  - **Command:** `./scripts/build.sh web`
  - **Formats:** `zip` (`novyse-<version>-web.zip` / `novyse-dev-<version>-web.zip`)
- **All Platforms:**
  - **Command:** `./scripts/build.sh all`

### Format Selection Options

- `--format=<fmt>`: Build only a specific format (e.g., `./scripts/build.sh linux --format=deb`)
- `--formats=<list>`: Comma-separated list of formats (e.g., `./scripts/build.sh linux --formats=deb,appimage,rpm`)

### Platform-Specific Options

- `--apk`: _(Android)_ Shortcut to build APK only
- `--aab`: _(Android)_ Shortcut to build App Bundle only
- `--split-per-abi`: _(Android APK)_ Build split APKs per CPU architecture

### General Options

- `--release`: Build in release mode (default)
- `--debug`: Build in debug mode
- `--profile`: Build in profile mode
- `--clean`: Run `flutter clean && flutter pub get` before building
- `--skip-packaging`: Compile Flutter binaries only without packaging

---

## Desktop Update Helper Policy

`desktop_updater` checks a "portable helper policy" next to the install helper before applying an update. The upstream `release helper-policy` command only produces the macOS variant, so `scripts/build.sh` generates the Linux/Windows policy itself with `tool/generate_helper_policy.dart` right after `flutter build` and before packaging.

| Platform | Policy file | Location |
| :--- | :--- | :--- |
| Linux | `desktop-updater-helper.policy.json` | `bundle/lib/`, next to `desktop-updater-helper` |
| Windows | `desktop_updater_helper_policy.json` | `Release/`, next to `desktop_updater_install_helper.exe` |

It pins the SHA-256 of that build's application executable and install helper, the app id, and the public release keys from `desktop_updater.keys.json`, so it must be regenerated (never hand-edited) for every build. Generation is mandatory: if the policy cannot be written, `build.sh` aborts the build rather than shipping a client that cannot update itself. Without it, installs fail with `Unable to serialize helper request: packaged helper policy identity rejected` (Linux) or `Windows helper preparation failed: Required install metadata file is unavailable` (Windows).

Existing clients installed before this policy shipped cannot self-update: they need one manual reinstall of a build that contains it.

---

## Verifying Release Artifacts

Every official GitHub Release includes a verification table containing the SHA-256 checksums of all distributed binaries. Use the instructions and matrix below to verify that your downloaded files are authentic, intact, and untampered.

### Verification Matrix

| Platform | Extension | Verification Type | Tool / Command |
| :--- | :--- | :--- | :--- |
| **Windows** | `.exe` (Installer & Portable) | SHA-256 Hash | `Get-FileHash -Algorithm SHA256 .\<filename>.exe` |
| **Windows** | `.msi` (Installer) | SHA-256 Hash | `Get-FileHash -Algorithm SHA256 .\<filename>.msi` |
| **Windows** | `.zip` (Portable Archive) | SHA-256 Hash | `Get-FileHash -Algorithm SHA256 .\<filename>.zip` |
| **Linux** | `.deb`, `.rpm`, `.AppImage`, `.snap`, `.flatpak`, `.tar.gz` | SHA-256 Hash | `sha256sum <filename>` |
| **macOS** | `.dmg` (Disk Image) | SHA-256 Hash | `shasum -a 256 <filename>.dmg` |
| **macOS** | `.zip` (Portable Archive) | SHA-256 Hash | `shasum -a 256 <filename>.zip` |
| **Android** | `.apk` (Direct Signed APK) | Digital Signature & SHA-256 Hash | `apksigner verify --print-certs <filename>.apk` or `sha256sum <filename>.apk` |
| **Android** | `.aab` (Play Store Bundle) | SHA-256 Hash | `sha256sum <filename>.aab` |
| **Web** | `.zip` (Web Bundle) | SHA-256 Hash | `sha256sum <filename>.zip` |

### Step-by-Step Verification Instructions

#### Windows
In PowerShell:
```powershell
Get-FileHash -Algorithm SHA256 .\novyse-<version>-windows-setup.exe
```
Compare the resulting `Hash` with the checksum listed in the release table.

#### Linux
In terminal:
```bash
sha256sum novyse-<version>-linux.deb
```
Compare the resulting hash with the release table checksum.

#### macOS
In Terminal:
```bash
shasum -a 256 novyse-<version>-macos.dmg
```
Compare the resulting hash with the release table checksum.

#### Android (Digital Signature & Checksum Verification)
Official Novyse APKs are digitally signed with the official release key:

1. **Verify Certificate Fingerprint with `apksigner` (Android SDK):**
   ```bash
   apksigner verify --print-certs novyse-<version>-android-arm64-v8a.apk
   ```
   Confirm that the `Signer #1 certificate SHA-256 digest` matches the `Android Official Signing Certificate SHA-256` shown in the release notes.

2. **Verify Certificate with Java `keytool`:**
   ```bash
   keytool -printcert -jarfile novyse-<version>-android-arm64-v8a.apk
   ```

3. **Verify File Hash:**
   ```bash
   sha256sum novyse-<version>-android-arm64-v8a.apk
   ```
