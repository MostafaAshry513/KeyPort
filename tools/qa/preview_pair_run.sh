#!/usr/bin/env bash
# Runs the preview rows on both APKs of a pair, in one job, and stamps each side's results.md with the
# build it came from and the APK that side actually installed.
#
# Usage: preview_pair_run.sh <after-apk> <before-apk> <after-build-run-id> <before-build-run-id>
#
# This exists as a file because the emulator action runs each LINE of its `script:` block as its own
# sh -c, so a multi-line function written inline there dies on its own first line. Keep the workflow's
# script one line: bash tools/qa/preview_pair_run.sh ... and the work lives here.
set -u
AFTER=$1; BEFORE=$2; AFTER_RUN=$3; BEFORE_RUN=$4

snap() { # results-dir apk label
  f=$1/results.md; [ -f "$f" ] || return 0
  { echo; echo "Tested build: $3"
    echo "Tested APK: $(basename "$2") $(stat -c%s "$2") bytes sha256 $(sha256sum "$2" | cut -d' ' -f1)"
    adb shell dumpsys package app.keyport.ide 2>/dev/null | grep -m1 versionCode | tr -d '\r' | sed 's/^ */Installed on the device: /'
  } >> "$f"
}

nproc > /tmp/kp-nproc; cat /proc/loadavg > /tmp/kp-la-0
bash tools/qa/preview_rows.sh "$AFTER" preview-after; echo "AFTER_RC=$?" >> "${GITHUB_ENV:-/dev/null}"
cat /proc/loadavg > /tmp/kp-la-1
snap preview-after "$AFTER" "run $AFTER_RUN"
adb uninstall app.keyport.ide >/dev/null 2>&1
bash tools/qa/preview_rows.sh "$BEFORE" preview-before; echo "BEFORE_RC=$?" >> "${GITHUB_ENV:-/dev/null}"
cat /proc/loadavg > /tmp/kp-la-2
snap preview-before "$BEFORE" "run $BEFORE_RUN"
mkdir -p split-out-load; cp /tmp/kp-la-0 /tmp/kp-la-1 /tmp/kp-la-2 /tmp/kp-nproc split-out-load/
