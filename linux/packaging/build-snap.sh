#!/usr/bin/env bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"

source "$ROOT_DIR/scripts/extract-metadata.sh"

DIST_DIR="$ROOT_DIR/dist"
BUNDLE_DIR="$ROOT_DIR/build/linux/x64/release/bundle"

if [ ! -d "$BUNDLE_DIR" ]; then
  echo "❌ [SNAP ERROR] Flutter Linux release bundle not found at: $BUNDLE_DIR"
  exit 1
fi

if ! command -v snapcraft >/dev/null 2>&1; then
  if [ "${CI:-false}" = "true" ]; then
    echo "❌ [SNAP ERROR] 'snapcraft' not installed in CI." >&2
    exit 1
  fi
  echo "⚠️  [SNAP WARNING] 'snapcraft' not installed. Skipping Snap package."
  exit 0
fi

SNAPCRAFT_BIN="$(command -v snapcraft)"
USE_SUDO=0
if [ "$(id -u)" -ne 0 ] && command -v sudo >/dev/null 2>&1; then
  USE_SUDO=1
fi

mkdir -p "$DIST_DIR"
STAGING_DIR="$(mktemp -d)"
cleanup() {
  if [ -d "$STAGING_DIR" ]; then
    rm -rf "$STAGING_DIR" 2>/dev/null || {
      [ "$USE_SUDO" -eq 1 ] && sudo rm -rf "$STAGING_DIR"
    } || true
  fi
}
trap cleanup EXIT

mkdir -p "$STAGING_DIR/snap/gui"

# Stage binary bundle
cp -R "$BUNDLE_DIR" "$STAGING_DIR/bundle"

# Stage desktop entry and icon for Snapcraft
generate_desktop_entry "$STAGING_DIR/snap/gui/${PKG_NAME}.desktop"
sed -i "s|^Icon=.*|Icon=\${SNAP}/meta/gui/${PKG_NAME}.png|" "$STAGING_DIR/snap/gui/${PKG_NAME}.desktop"
cp "$ROOT_DIR/assets/images/logo-novyse.png" "$STAGING_DIR/snap/gui/${PKG_NAME}.png"

generate_snapcraft_yaml "$STAGING_DIR/snap/snapcraft.yaml" "bundle"

run_snapcraft_pack() {
  local out_name="$1"
  if [ "$USE_SUDO" -eq 1 ]; then
    (cd "$STAGING_DIR" && sudo "$SNAPCRAFT_BIN" pack --destructive-mode --output "$out_name")
  else
    (cd "$STAGING_DIR" && "$SNAPCRAFT_BIN" pack --destructive-mode --output "$out_name")
  fi
}

SNAP_NAME="${PKG_NAME}-${APP_VERSION}-linux.snap"
if run_snapcraft_pack "$SNAP_NAME"; then
  mv "$STAGING_DIR/$SNAP_NAME" "$DIST_DIR/$SNAP_NAME"
  echo "✅ [SNAP] Created: $DIST_DIR/$SNAP_NAME"
elif (sleep 20 && run_snapcraft_pack "$SNAP_NAME"); then
  mv "$STAGING_DIR/$SNAP_NAME" "$DIST_DIR/$SNAP_NAME"
  echo "✅ [SNAP] Created after retry: $DIST_DIR/$SNAP_NAME"
else
  echo "❌ [SNAP ERROR] snapcraft pack failed (see output above)." >&2
  exit 1
fi

if [ "$USE_SUDO" -eq 1 ] && [ -f "$DIST_DIR/$SNAP_NAME" ]; then
  sudo chown "$(id -u):$(id -g)" "$DIST_DIR/$SNAP_NAME"
fi
