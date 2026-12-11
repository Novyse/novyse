#!/usr/bin/env bash

# Prints the commits of the current version, in the format docs/patch-notes.md
# expects:
#
#   bash scripts/git-print.sh > commit
#
# The version commit is resolved automatically: it is the newest commit
# reachable from HEAD whose message contains the version name from pubspec.yaml
# (release.yml writes it as "chore: bump version to <version name>"). Its
# commits start from the one *after* it, so the version bump is excluded.
# Use -id to override the resolution with an explicit version commit.
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
PUBSPEC="$ROOT_DIR/pubspec.yaml"

usage() {
  echo "Usage: $0 [-id <COMMIT_HASH>]"
  echo "  Without -id, the version commit is resolved from pubspec.yaml."
  echo "  The list starts after it, so the version bump is excluded."
  echo "Example: $0 > commit"
  exit 1
}

# Version name from pubspec.yaml without the +build suffix, so that
# "1.4.1-20261207.0+13" becomes "1.4.1-20261207.0".
read_version_name() {
  local version
  version=$(grep -m 1 '^version:' "$PUBSPEC" \
    | sed -E "s/^version:[[:space:]]*//; s/[[:space:]]*$//; s/^[\"']//; s/[\"']$//")
  version="${version%%+*}"
  if [ -z "$version" ]; then
    echo "Error: no version found in $PUBSPEC." >&2
    exit 1
  fi
  printf '%s' "$version"
}

# Newest commit whose message contains the version name (the version bump).
resolve_commit_by_version() {
  local version="$1" commit
  commit=$(git -C "$ROOT_DIR" log -n 1 --format=%H --fixed-strings --grep="$version")
  if [ -z "$commit" ]; then
    echo "Error: no commit mentions version '$version' (from pubspec.yaml)." >&2
    echo "Pass the base commit explicitly with -id <COMMIT_HASH>." >&2
    exit 1
  fi
  printf '%s' "$commit"
}

# Parse options
COMMIT_ID=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -id)
      if [[ -n "$2" && "$2" != -* ]]; then
        COMMIT_ID="$2"
        shift 2
      else
        echo "Error: Missing value for -id"
        usage
      fi
      ;;
    -h|--help)
      usage
      ;;
    *)
      # Fallback to positional argument if -id is not specified
      if [[ -z "$COMMIT_ID" ]]; then
        COMMIT_ID="$1"
        shift
      else
        echo "Error: Unknown argument '$1'"
        usage
      fi
      ;;
  esac
done

if [ ! -f "$PUBSPEC" ]; then
  echo "Error: pubspec.yaml not found at: $PUBSPEC" >&2
  exit 1
fi

if [[ -z "$COMMIT_ID" ]]; then
  VERSION_NAME="$(read_version_name)"
  COMMIT_ID="$(resolve_commit_by_version "$VERSION_NAME")"
  echo "Resolved '$VERSION_NAME' to commit $COMMIT_ID" >&2
fi

# Check if the commit exists in the repo
if ! git -C "$ROOT_DIR" rev-parse --verify "$COMMIT_ID" &>/dev/null; then
  echo "Error: Commit '$COMMIT_ID' not found in this repository."
  exit 1
fi

# Version commit excluded: the range starts at the commit after it.
git -C "$ROOT_DIR" log "${COMMIT_ID}..HEAD" --reverse --pretty="%s%n%b%n"
