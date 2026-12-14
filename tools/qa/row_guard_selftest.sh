#!/usr/bin/env bash
# The row guard must not report on its subject when it cannot run its own check.
#
# WHY. On 2026-12-14 r07_rows.sh sourced lib/row_cells.inc.sh without defining alive(). bash answered "alive: command not
# found" (status 127), row_guard_fail's `&&` short-circuited, and six rows that had typed into a live editor were published
# FAIL "app not running" over evidence of a responding editor - run 49340527279. A missing helper and a dead app wrote the
# same row, byte for byte, so the ledger could not tell an instrument fault from a product fault.
#
# WHAT THIS RUNS. adb is stubbed on PATH: no device, no emulator, no APK. Each case is a real driver script (not bash -c, so
# $0 is the driver the sentence has to name) and gets its own ledger:
#   missing  the driver never defines alive()   -> NO-SIGNAL naming this driver and alive(), evidence kept
#   dead     alive() returns 1                  -> FAIL "app not running"
#   live     alive() returns 0                  -> PASS
#   post     row_window_close unset             -> the fault is written to harness-faults.txt, not swallowed
set -uo pipefail
cd "$(dirname "$0")" || exit 2
fails=0
say() { printf '  %-5s %s\n' "$1" "$2"; }
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
mkdir -p "$d/bin"
printf '#!/bin/sh\nexit 0\n' > "$d/bin/adb"; chmod +x "$d/bin/adb"
export PATH="$d/bin:$PATH"
QA=$(pwd)

run_case() { # name alive-body
  local name=$1 body=$2
  mkdir -p "$d/$name"
  printf '0\n' > "$d/$name/logcat.txt"
  { printf 'set -uo pipefail\ncd %q\n' "$QA"
    printf '. ./lib/row_cell_text.inc.sh\n. ./lib/anr.inc.sh\n. ./lib/row_cells.inc.sh\n'
    printf 'printf "| Step | Feature | Result | Evidence |\\n| --- | --- | --- | --- |\\n" >> "$OUT/results.md"\n'
    # SABOTAGE=1 PUTS THE PRE-PATCH GUARD BACK (bedd45d1's parent: `alive && return 1`, every failure read as a dead app). The
    # missing-helper case must then read FAIL "app not running" and this self-test must go red; a self-test that stays green
    # with the defect restored proves nothing, which is the rule the gate's self-tests-can-fail job enforces.
    [ "${SABOTAGE:-0}" = 1 ] && printf 'row_guard_fail() { alive && return 1; ROW_GUARD_WHY="app not running"; return 0; }\n'
    printf '%s\n' "$body"
    printf 'res GUARD-1 "a row that measured something" %s "text: onetwothree"\n' "${3:-0}"
  } > "$d/$name/driver.sh"
  OUT="$d/$name" ROWLOG=0 bash "$d/$name/driver.sh" >/dev/null 2>"$d/$name/stderr.txt"
}

run_case missing ''
run_case dead 'alive() { return 1; }'
run_case live 'alive() { return 0; }' 1

missing=$(grep 'GUARD-1' "$d/missing/results.md")
dead=$(grep 'GUARD-1' "$d/dead/results.md")
live=$(grep 'GUARD-1' "$d/live/results.md")

case "$missing" in
  *'| NO-SIGNAL |'*'harness: driver.sh does not define alive()'*) say PASS "missing helper: NO-SIGNAL naming the driver and alive()" ;;
  *) say FAIL "missing helper did not read NO-SIGNAL naming the driver and the helper: $missing"; fails=$((fails+1)) ;;
esac
case "$missing" in
  *'text: onetwothree'*) say PASS "missing helper: the row keeps its evidence" ;;
  *) say FAIL "missing helper dropped the evidence: $missing"; fails=$((fails+1)) ;;
esac
case "$dead" in
  *'| FAIL |'*'app not running'*) say PASS "dead app: FAIL app not running" ;;
  *) say FAIL "a dead app did not read FAIL app not running: $dead"; fails=$((fails+1)) ;;
esac
case "$live" in
  *'| PASS |'*) say PASS "live app: PASS" ;;
  *) say FAIL "a live app did not read PASS: $live"; fails=$((fails+1)) ;;
esac
if [ "$missing" = "$dead" ]; then
  say FAIL "the missing-helper row and the dead-app row are identical, which is the defect this file exists for"; fails=$((fails+1))
else
  say PASS "the missing-helper row and the dead-app row differ"
fi

# A row whose own cell says "HARNESS: not a product finding" is NO-SIGNAL, not FAIL (GAP-TERM-BASIC, gate 49368943197).
mkdir -p "$d/evid"
{ printf 'set -uo pipefail\ncd %q\n' "$QA"
  printf '. ./lib/row_cell_text.inc.sh\n. ./lib/anr.inc.sh\n. ./lib/row_cells.inc.sh\n'
  printf 'printf "| Step | Feature | Result | Evidence |\\n| --- | --- | --- | --- |\\n" >> "$OUT/results.md"\n'
  printf 'alive() { return 0; }\n'
  printf 'res EVID-1 "measured fail, evidence file never written" 0 "echo wrote nothing; kp-sh.txt"\n'
  printf 'res EVID-2 "measured pass, evidence file never written" 1 "all good; kp-ok.txt"\n'
} > "$d/evid/driver.sh"
OUT="$d/evid" ROWLOG=0 bash "$d/evid/driver.sh" >/dev/null 2>&1
e1=$(grep 'EVID-1' "$d/evid/results.md"); e2=$(grep 'EVID-2' "$d/evid/results.md")
case "$e1" in
  *'| NO-SIGNAL |'*'HARNESS:'*'measurement said FAIL'*) say PASS "a harness-tagged missing-evidence row is NO-SIGNAL and keeps its measured FAIL in the cell" ;;
  *) say FAIL "a row that disowns itself as a harness fault was not written NO-SIGNAL: $e1"; fails=$((fails+1)) ;;
esac
case "$e2" in
  *'| NO-SIGNAL |'*'HARNESS:'*) say PASS "a PASS that rests on a missing file is NO-SIGNAL" ;;
  *) say FAIL "a PASS resting on a missing file was not NO-SIGNAL: $e2"; fails=$((fails+1)) ;;
esac

# The shared setup turns phantom-process monitoring off and says so (gate 49368943197: the OS SIGKILLed the app's shell twice).
mkdir -p "$d/setup"; printf '#!/bin/sh\necho "$@" >> %s/setup/adb.calls\nexit 0\n' "$d" > "$d/setup/adb"; chmod +x "$d/setup/adb"
ADB="$d/setup/adb" OUT="$d/setup" bash -c '. ./lib/anr.inc.sh; anr_suppress "$OUT" setup' >/dev/null 2>&1
if grep -q 'settings put global settings_enable_monitor_phantom_procs false' "$d/setup/adb.calls" 2>/dev/null \
   && grep -q 'settings_enable_monitor_phantom_procs' "$d/setup/device-setup.txt" 2>/dev/null; then
  say PASS "shared setup turns phantom-process monitoring off and records it in device-setup.txt"
else
  say FAIL "shared setup did not set phantom-process monitoring or did not record it"; fails=$((fails+1))
fi

mkdir -p "$d/post"
printf '0\n' > "$d/post/logcat.txt"
{ printf 'set -uo pipefail\ncd %q\n' "$QA"
  printf '. ./lib/row_cell_text.inc.sh\n. ./lib/anr.inc.sh\n. ./lib/row_cells.inc.sh\n'
  printf 'unset -f row_window_close\nrow_post_write\n'
} > "$d/post/driver.sh"
OUT="$d/post" ROWLOG=0 bash "$d/post/driver.sh" >/dev/null 2>&1
if grep -q 'does not define row_window_close()' "$d/post/harness-faults.txt" 2>/dev/null; then
  say PASS "missing row_window_close is written to harness-faults.txt"
else
  say FAIL "a missing row_window_close left no trace"; fails=$((fails+1))
fi

echo "row_guard_selftest: $fails case(s) wrong"
[ "$fails" = 0 ]
