#!/usr/bin/env bash
# Fails when a build modified tracked files beyond the starting baseline.
# Usage: check-generated.sh <baseline-status-file>
set -e

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BASELINE="${1:?usage: check-generated.sh <baseline-status-file>}"

CURRENT="$(mktemp)"
trap 'rm -f "$CURRENT"' EXIT

git -C "$ROOT_DIR" status --porcelain --untracked-files=no | sort > "$CURRENT"

if ! diff -u "$BASELINE" "$CURRENT"; then
  echo "" >&2
  echo "❌ [CHECK-GENERATED] The build modified tracked files (see diff above)." >&2
  echo "   Add the new path to GENERATED_FILES in scripts/lib/generated.sh." >&2
  exit 1
fi

echo "✅ [CHECK-GENERATED] No tracked file was modified by the build."
