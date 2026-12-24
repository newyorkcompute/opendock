#!/usr/bin/env bash
# Launches a built app bundle and checks that it's still running a few seconds later.
#
#   scripts/smoke-test.sh [build/OpenDock.app]
#
# codesign --verify passes on bundles dyld refuses to load, so only launching the app
# catches a framework that's missing, mis-signed, or blocked by library validation.
#
# Runs the binary directly, so it doesn't replace an OpenDock that's already open, but it
# does use the same dock.json. Meant for CI.
#
# Environment:
#   OPENDOCK_SMOKE_SECONDS     how long the app has to stay up (default 10)
#   OPENDOCK_SMOKE_SCREENSHOT  save a screenshot of the running app here (optional; a
#                              failed screenshot is only a warning)

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="${1:-$ROOT/build/OpenDock.app}"
BIN="$APP/Contents/MacOS/OpenDock"
DURATION="${OPENDOCK_SMOKE_SECONDS:-10}"
[[ -x "$BIN" ]] || { echo "no app at $APP (run scripts/build-app.sh first)" >&2; exit 1; }

LOG="$(mktemp)"
PID=""
cleanup() {
    if [[ -n "$PID" ]]; then kill "$PID" 2>/dev/null || true; fi
    rm -f "$LOG"
}
trap cleanup EXIT

echo "▸ launching $APP"
"$BIN" > "$LOG" 2>&1 &
PID=$!

for ((i = 0; i < DURATION; i++)); do
    sleep 1
    if ! kill -0 "$PID" 2>/dev/null; then
        STATUS=0
        wait "$PID" || STATUS=$?
        PID=""
        echo "OpenDock exited with status $STATUS within $((i + 1)) s of launch:" >&2
        cat "$LOG" >&2
        exit 1
    fi
done

if [[ -n "${OPENDOCK_SMOKE_SCREENSHOT:-}" ]]; then
    mkdir -p "$(dirname "$OPENDOCK_SMOKE_SCREENSHOT")"
    screencapture -x "$OPENDOCK_SMOKE_SCREENSHOT" || echo "warning: screencapture failed" >&2
fi

echo "✓ still running after $DURATION s"
