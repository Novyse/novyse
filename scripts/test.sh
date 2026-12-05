#!/usr/bin/env bash
# Test entrypoint.
#
# Usage:
#   ./scripts/test.sh                     # full suite (default)
#   ./scripts/test.sh all                 # full suite
#   ./scripts/test.sh affected [base]     # only tests touching changed code
#
# "affected" compares the working tree and the branch against <base>
# (default: the upstream branch, then origin/development) and runs only the
# *_test.dart files that reach a changed file through imports, exports and
# parts. `flutter test` arguments can be appended, e.g.
#   ./scripts/test.sh affected --coverage
set -e

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

MODE="${1:-all}"
shift || true

case "$MODE" in
  all)
    exec flutter test "$@"
    ;;
  affected)
    BASE="${1:-}"
    shift || true

    ARGS=(--run)
    if [ -n "$BASE" ]; then
      ARGS+=(--base "$BASE")
    fi

    exec dart run tool/affected_tests.dart "${ARGS[@]}" "$@"
    ;;
  *)
    echo "❌ Unknown mode '$MODE'. Expected: all | affected" >&2
    exit 1
    ;;
esac
