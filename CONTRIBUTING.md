# Contributing to Novyse

First off, thank you for considering contributing to Novyse! It's people like you that make Novyse such a great tool for everyone. By participating in this project, you agree to abide by our [Code of Conduct](CODE_OF_CONDUCT.md).

---

## Table of Contents

1. [How Can I Contribute?](#how-can-i-contribute)
   - [Reporting Bugs](#reporting-bugs)
   - [Suggesting Enhancements](#suggesting-enhancements)
   - [Pull Requests](#pull-requests)
2. [Development Guide](#development-guide)
   - [Environment Setup](#environment-setup)
   - [Running the App](#running-the-app)
   - [Testing & Code Coverage](#testing--code-coverage)
3. [Building the App](#building-the-app)
4. [Security & Legal](#security--legal)

---

## How Can I Contribute?

### Reporting Bugs

This section guides you through submitting a bug report for Novyse. Following these guidelines helps maintainers and the community understand your report, reproduce the behavior, and find related bugs.

Before creating bug reports, please check the [existing issues](https://github.com/Novyse/novyse/issues) as you might find out that you don't need to create one. When you are creating a bug report, please include as many details as possible. Fill out the [bug report template](https://github.com/Novyse/novyse/issues/new?template=bug-report.yml) for the best results.

### Suggesting Enhancements

This section guides you through submitting an enhancement suggestion for Novyse, including completely new features and minor improvements to existing functionality.

Before creating enhancement suggestions, please check the [existing issues](https://github.com/Novyse/novyse/issues) and the [roadmap](https://www.novyse.com/roadmap) to see if the enhancement has already been suggested or planned. If it has, add a comment to the existing issue instead of opening a new one.

Describe the problem you are trying to solve before proposing a solution, and keep one feature per request. Use the [feature request template](https://github.com/Novyse/novyse/issues/new?template=feature-request.yml) so the request reaches us with all the details we need.

### Pull Requests

The process which describes how to contribute to the repository:

1. Fork the repository and create your branch from `development`.
2. Make sure your code passes `dart format`, `flutter analyze` and `flutter test`.
3. Ensure your code follows the existing style and architecture.
4. Issue that pull request!

---

## Development Guide

### Environment Setup

To start local development, install the Flutter SDK by following the [official install guide](https://docs.flutter.dev/get-started/install).

```bash
flutter pub get
```

Localizations are generated automatically on `pub get` / build
(`flutter: generate: true` in `pubspec.yaml`).
To regenerate the OSS licenses file run:

```bash
./scripts/sync-licenses.sh
```

### Running the App (Development)

Use the `./scripts/run.sh` script to launch the app during development. It automatically prepares the environment before launching `flutter run`:

```bash
./scripts/run.sh <platform> [optional flutter args...]
```

**Supported platforms:** `web`, `linux`, `windows`, `macos`, `android`, `ios`.

#### What `run.sh` does:
1. **Snapshot of generated files:** Records every file the sync scripts rewrite (`scripts/lib/generated.sh`) so they can be restored when `flutter run` exits — the working tree ends exactly as it started.
2. **Branch Synchronization:** Runs `scripts/sync-branch.sh` to ensure `pubspec.yaml` name and description are in sync.
3. **Platform Runtime Sync:** Runs `scripts/sync-platform.sh <platform>` to ensure runtime configuration files (e.g., Xcode `AppEnvironment.xcconfig` for iOS/macOS, `web/manifest.json` and `web/index.html` for Web) match the active deployment.
4. **Environment Checks:** Validates dependencies and system requirements via `scripts/check/check-dependencies.sh` and `scripts/check/check-platform.sh`.
5. **Target Execution:** Launches `flutter run` with target-optimized flags (e.g. `--web-port 8081` on Web, `--no-enable-impeller` on Linux) and `--dart-define=APP_BRANCH=<resolved branch>`. Any additional arguments passed to `run.sh` are forwarded directly to `flutter run`, so you can still override the define by hand:

```bash
# Examples:
./scripts/run.sh web
./scripts/run.sh linux --dart-define=API_URL=http://localhost:3000
./scripts/run.sh android -d <device_id>
```

#### Deployment identity (`APP_BRANCH`)

The branch is no longer committed in the sources: `lib/core/config/global.dart` reads it from the
`APP_BRANCH` build define, defaulting to `development`. `scripts/platform/common.sh` is the single
resolver (`APP_BRANCH` → `GITHUB_REF_NAME` → the current git branch) and an invalid value aborts
the build instead of silently falling back to `development`. Running from a `production` checkout
therefore produces production metadata; anywhere else produces `Novyse.dev`.

```bash
# Force the production identity from any branch (local verification build):
APP_BRANCH=production ./scripts/build.sh linux --skip-packaging
```

Generated files are restored on exit. To inspect what a build wrote, disable the restore with
`KEEP_GENERATED=1`.

### Testing & Code Coverage

To run all unit and widget tests:

```bash
./scripts/test.sh all
```

Use `./scripts/test.sh affected` to run only the tests that reach files changed on your branch.
In GitHub Actions, a manual **Tests** run always executes the full suite on the selected branch.

To run tests with code coverage:

```bash
flutter test --coverage
```

Before pushing, also check formatting and static analysis:

```bash
dart format lib test
flutter analyze
```

---

## Building the App

For complete release build and packaging instructions across all platforms (Linux, Windows, macOS, Android, iOS, and Web), please refer to the dedicated **[Build Documentation](BUILD.md)**.

For the standardized format of release patch notes, see **[Patch Notes Generation Guide](docs/patch-notes.md)**.

---

## Security & Legal

- **Security Policy**: Please refer to our [SECURITY.md](SECURITY.md) for instructions on how to report vulnerabilities.
- **Code of Conduct**: All contributors are expected to follow our [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).
- **License**: This project is licensed under the GPL-3.0 License. See [LICENSE](LICENSE) for details.
