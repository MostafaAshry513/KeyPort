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
# the file is missing or carries no data rows, because a run that measured nothing must not pass. NO-SIGNAL and
# INFO stay green. The control side never turns the job red; its FAIL count goes on one INFO line. No set -e: a
# mid-run abort would leave a half-written results.md that reads like a clean short run.
# A row is a table line whose first cell is not the header word Step and not the --- separator, so the count is
# the same one a reader gets by eye: header and separator out, every data row in. The verdict is the third cell,
# which is where res()/resm() write it; evidence comes last and may itself contain a pipe (PV16 and PV17 do), so
# cells past the verdict never shift it.
# The counts fail closed: an awk that cannot read an existing file exits non-zero, and a count that is not a
# number of rows turns the job red, because an empty count read as 0 is the one way this could go green.
rows() { awk -F'|' '/^[ \t]*\|/ { id=$2; gsub(/^[ \t]+|[ \t]+$/,"",id); if (id=="Step" || id ~ /^-+$/) next; n++ } END { print n+0 }' "$1"; }
fails() { awk -F'|' '/^[ \t]*\|/ { id=$2; v=$4; gsub(/^[ \t]+|[ \t]+$/,"",id); gsub(/^[ \t]+|[ \t]+$/,"",v); if (id=="Step" || id ~ /^-+$/) next; if (v=="FAIL") n++ } END { print n+0 }' "$1"; }
num() { case "$2" in ''|*[!0-9]*) echo "PAIRVERDICT FAIL: $1 is not a count of rows ($2)"; exit 1;; esac; }
AF=preview-after/results.md
if [ ! -f "$AF" ]; then
  echo "PAIRVERDICT FAIL: $AF missing, so the after side measured nothing"
  exit 1
fi
NAR=$(rows "$AF") || { echo "PAIRVERDICT FAIL: could not read the rows of $AF"; exit 1; }
num "rows in $AF" "$NAR"
NAF=$(fails "$AF") || { echo "PAIRVERDICT FAIL: could not read the verdicts of $AF"; exit 1; }
num "FAIL rows in $AF" "$NAF"
# The control side never turns the job red, but it is not allowed to be silently absent either.
if [ -f preview-before/results.md ]; then
  NBF=$(fails preview-before/results.md) || { echo "PAIRVERDICT FAIL: could not read the verdicts of preview-before/results.md"; exit 1; }
  num "FAIL rows in preview-before/results.md" "$NBF"
else
  NBF=missing
fi
# The verdict row goes inside the table, right after its last line, because snap() has already written the
# identity lines below it and a reader that stops at the first non-table line must still see this one.
VROW="| PAIRVERDICT | rows in the after set, and the rows with verdict FAIL in each set (the job is red iff after_fail is not 0; the before side is here and never turns the job red) | INFO | after_rows=$NAR after_fail=$NAF before_fail=$NBF |"
awk -v row="$VROW" '/^\|/ { last=NR } { l[NR]=$0 } END { for (i=1;i<=NR;i++) { print l[i]; if (i==last) print row } if (last==0) print row }' "$AF" > "$AF.verdict" && mv "$AF.verdict" "$AF" || { echo "PAIRVERDICT FAIL: could not write the verdict row into $AF"; exit 1; }
if [ "$NAR" -eq 0 ]; then
  echo "PAIRVERDICT FAIL: $AF carries no data rows, so the after side measured nothing"
  exit 1
fi
if [ "$NAF" -gt 0 ]; then
  echo "PAIRVERDICT FAIL: $NAF FAIL row(s) in the after set"
  exit 1
fi
echo "PAIRVERDICT ok: no FAIL rows in the after set (before side has $NBF)"
