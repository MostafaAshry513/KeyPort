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

# The job's verdict comes from the after side's own rows: RED iff a row's verdict cell is FAIL, and RED if
# the file is missing, because a run that measured nothing must not pass. NO-SIGNAL and INFO stay green.
# The control side never turns the job red; its FAIL count goes on one INFO line. No set -e: a mid-run
# abort would leave a half-written results.md that reads like a clean short run.
fails() { awk -F'|' 'NF>=5 { v=$4; gsub(/^[ \t]+|[ \t]+$/,"",v); if (v=="FAIL") n++ } END { print n+0 }' "$1" 2>/dev/null; }
AF=preview-after/results.md
if [ ! -f "$AF" ]; then
  echo "PAIRVERDICT FAIL: $AF missing, so the after side measured nothing"
  exit 1
fi
NAF=$(fails "$AF"); NBF=$(fails preview-before/results.md)
echo "| PAIRVERDICT | rows with verdict FAIL in the after set (the job is red iff this is not 0); the before side's count is here and never turns the job red | INFO | after_fail=$NAF before_fail=$NBF |" >> "$AF"
if [ "$NAF" -gt 0 ]; then
  echo "PAIRVERDICT FAIL: $NAF FAIL row(s) in the after set"
  exit 1
fi
echo "PAIRVERDICT ok: no FAIL rows in the after set (before side has $NBF)"
