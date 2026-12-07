#!/usr/bin/env bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

RAW_OS="$1"
OS_TARGET="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')" # Convert to lowercase

show_usage() {
  echo "Usage: $0 <os> [optional flutter args...]"
  echo ""
  echo "Supported platforms:"
  echo "  - web      : flutter run -d chrome --web-port 8081"
  echo "               add --wasm for a WebAssembly dev build (hot restart only, no hot reload)"
  echo "  - linux    : flutter run -d linux --no-enable-impeller"
  echo "  - windows  : flutter run -d windows"
  echo "  - macos    : flutter run -d macos"
  echo "  - android  : flutter run -d android"
  echo "  - ios      : flutter run -d ios"
  echo ""
}

if [ -z "$1" ]; then
  echo "❌ Error: No OS specified."
  echo ""
  show_usage
  exit 1
fi

case "$OS_TARGET" in
  web|linux|windows|macos|mac|android|ios)
    ;;
  *)
    echo "❌ Error: Invalid/unrecognized OS '$RAW_OS'."
    echo ""
    show_usage
    exit 1
    ;;
esac

shift # Remove OS from arguments so subsequent arguments can be passed to flutter

# Restore the generated files when flutter run exits.
source "$SCRIPT_DIR/lib/generated.sh"
if [ "${KEEP_GENERATED:-0}" != "1" ]; then
  snapshot_generated
  trap 'restore_generated' EXIT
fi

# Synchronize branch and target platform configuration
PLATFORM_SYNC_TARGET="$OS_TARGET"
[ "$PLATFORM_SYNC_TARGET" = "mac" ] && PLATFORM_SYNC_TARGET="macos"
bash "$SCRIPT_DIR/sync-branch.sh"
bash "$SCRIPT_DIR/sync-platform.sh" "$PLATFORM_SYNC_TARGET"

# Run checks
bash "$SCRIPT_DIR/check/check-dependencies.sh"
bash "$SCRIPT_DIR/check/check-platform.sh" "$OS_TARGET"

# Compose the launcher icons
bash "$SCRIPT_DIR/sync-icons.sh"

case "$OS_TARGET" in
  web)
    for arg in "$@"; do
      if [ "$arg" = "--wasm" ]; then
        echo "🧪 Wasm dev build: hot reload is not supported, use hot restart (R)."
      fi
    done
    # Regenerate web/sqflite_sw.js and web/sqlite3.wasm when the package changed
    (cd "$ROOT_DIR" && dart run sqflite_common_ffi_web:setup)
    echo "🚀 Launching on Web (Chrome, port 8081)..."
    # No exec: the EXIT trap has to restore the generated files.
    flutter run -d chrome --web-port 8081 \
      --dart-define=APP_BRANCH="$BRANCH" "$@"
    ;;
  linux)
    echo "🚀 Launching on Linux (no-enable-impeller)..."
    flutter run -d linux --no-enable-impeller \
      --dart-define=APP_BRANCH="$BRANCH" "$@"
    ;;
  windows)
    echo "🚀 Launching on Windows..."
    flutter run -d windows --dart-define=APP_BRANCH="$BRANCH" "$@"
    ;;
  macos|mac)
    echo "🚀 Launching on macOS..."
    flutter run -d macos --dart-define=APP_BRANCH="$BRANCH" "$@"
    ;;
  android)
    echo "🚀 Launching on Android..."
    flutter run -d android --dart-define=APP_BRANCH="$BRANCH" "$@"
    ;;
  ios)
    echo "🚀 Launching on iOS..."
    flutter run -d ios --dart-define=APP_BRANCH="$BRANCH" "$@"
    ;;
esac
