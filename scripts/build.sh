#!/usr/bin/env bash
# Build Respite for day-to-day work.
#
#   scripts/build.sh                 # Debug build
#   scripts/build.sh release         # Release build
#   scripts/build.sh debug --run     # build, then (re)launch the app
#   scripts/build.sh test            # run the unit tests
#
# Everything goes to build/ (git-ignored).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

MODE="${1:-debug}"
RUN=0
[[ "${2:-}" == "--run" || "${1:-}" == "--run" ]] && RUN=1
[[ "$MODE" == "--run" ]] && MODE=debug

DERIVED="$ROOT/build/DerivedData"
COMMON=(-project Respite.xcodeproj -scheme Respite -derivedDataPath "$DERIVED")

quiet() {
  # xcbeautify/xcpretty make the log readable when installed; plain output otherwise.
  if command -v xcbeautify >/dev/null; then "$@" | xcbeautify; else "$@" -quiet; fi
}

case "$MODE" in
  debug)   CONFIG=Debug ;;
  release) CONFIG=Release ;;
  test)
    quiet xcodebuild "${COMMON[@]}" -configuration Debug test
    exit 0 ;;
  *) echo "usage: scripts/build.sh [debug|release|test] [--run]" >&2; exit 2 ;;
esac

quiet xcodebuild "${COMMON[@]}" -configuration "$CONFIG" build
APP="$DERIVED/Build/Products/$CONFIG/Respite.app"
echo "Built: $APP"

if [[ $RUN == 1 ]]; then
  pkill -x Respite 2>/dev/null || true
  open "$APP"
fi
