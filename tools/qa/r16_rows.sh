#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort R16a perf rows (cold start, 5000-file folder, lazy themes, soak). Usage: r16_rows.sh app-debug.apk outdir [soak_minutes=30]
# Each step starts from a fresh app state, asserts through the accessibility tree (uiautomator dump:
# tab titles, status bar "Ln x, Col y") and logcat, and fails if the app died or logcat shows a crash.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
. "$(dirname "$0")/lib/storage.inc.sh"   # the one copy of the all-files grant: put, read back
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
. "$(dirname "$0")/lib/fgsnap.inc.sh"   # fgsnap/fg_wait: the foreground probe, one copy, and it never reads a dump it did not just take
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing: a row cannot stand on a file this run never wrote
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
calt()  { adb shell input keycombination $CTRL $ALT ${K[$1]}; sleep 1; }
alt()   { adb shell input keycombination $ALT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }   # single-quoted for the device shell: ( ) & ; < > are literal
line()  { txt "$1"; key enter; }                                  # type and submit
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }    # editor status bar
alive() { adb shell pidof $PKG >/dev/null; }
sha()   { adb exec-out screencap -p | sha1sum | cut -c1-12; }
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
res() { # id feature ok evidence
  local r=PASS; [ "$3" = 1 ] || r=FAIL
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed "${ROWLOG:-}" && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  fi
  # A ROW CANNOT STAND ON A FILE THIS RUN NEVER WROTE. The evidence cell is a literal this script writes, so without this
  # the verdict below is a promise about a file nothing opened: measured on this tree, a local writer of this shape wrote
  # PASS for a row citing gone.xml, gone.raw and gone.txt with none of the three on disk. The shared writer has applied
  # this rule since 2026-12-13; this copy did not, which is the whole of the defect.
  if ! row_evidence_missing "$4"; then
    local measured=$r; [ "$r" = PASS ] && measured="PASS (a row cannot stand on a file that does not exist)"
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resm() { # id feature ok evidence : NOT an assertion. Needs a human/screenshot judgement; only fails on crash/death. Never counts as Verified.
  local r=MANUAL; if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW CANNOT STAND ON A FILE THIS RUN NEVER WROTE. The evidence cell is a literal this script writes, so without this
  # the verdict below is a promise about a file nothing opened: measured on this tree, a local writer of this shape wrote
  # PASS for a row citing gone.xml, gone.raw and gone.txt with none of the three on disk. The shared writer has applied
  # this rule since 2026-12-13; this copy did not, which is the whole of the defect.
  if ! row_evidence_missing "$4"; then
    local measured=$r; [ "$r" = PASS ] && measured=MANUAL
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
resn() { # id feature why : the row could not reach its subject, so it judges nothing. Never a PASS, never a FAIL.
  local r=MANUAL; if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$3"
  if ! row_evidence_missing "$3"; then
    why="$3 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  echo "| $1 | $2 | $r | NO-SIGNAL: $why |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close
}
logwait() { for i in $(seq 1 ${2:-40}); do grep -q "$1" "$OUT/logcat-full.txt" && return 0; sleep 1; done; return 1; }
tap_text() { # tap center of first node whose text/content-desc matches $2 (ERE) in dump $1; echo 1 if tapped
  adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2])
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); d=re.search(r'content-desc="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if b and ((t and pat.search(t.group(1))) or (d and pat.search(d.group(1)))):
        a=list(map(int,b.groups())); print((a[0]+a[2])//2,(a[1]+a[3])//2); sys.exit(0)
sys.exit(1)
PYX
}
# v4.9e: foreground probes retry (a single dumpsys read can land mid focus-transition) and fall back to the UI dump package
# THE DEVICE FILE IS REMOVED BEFORE THE DUMP, BECAUSE uiautomator's FAILURE IS SILENT AND /sdcard/fg.xml KEEPS THE LAST
# SCREEN. The dump's stderr went to /dev/null, so a failed dump left the previous XML in place, cat read it, the package
# list was a screen from an earlier moment, and fg_wait's grep found the app in it: PKOK=1 on a foreground nobody had
# just looked at. With the file gone first, a failed dump yields no package lines and fg_wait returns 1, which is the
# NO-SIGNAL side of the picker question this row asks.
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 20; for i in 1 2 3; do tapt anr0 'Wait|Close app|OK' || break; done; adb shell input keyevent 3; sleep 2

# helpers (keycodes: [ 71, ] 72, Home 122, End 123, Tab 61, Esc 111)
foldk()   { adb shell input keycombination $CTRL $SHIFT 71; sleep 1; }       # Ctrl+Shift+[
unfoldk() { adb shell input keycombination $CTRL $SHIFT 72; sleep 1; }       # Ctrl+Shift+]
goto()    { ctrl g; txt "$1"; key enter; sleep 1; }
ST()      { texts "st$RANDOM" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
LN()      { ST | sed -E 's/Ln ([0-9]+),.*/\1/'; }
unfoldall() { cshift p; sleep 1; txt "Fold: Unfold All"; sleep 1; key enter; sleep 1; }
palcmd()  { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 1; }
homek()   { adb shell input keyevent 122; sleep 0.5; }
endk()    { adb shell input keyevent 123; sleep 0.5; }
SOAK=${3:-30}
meminfo() { adb shell dumpsys meminfo $PKG 2>/dev/null | grep -E "^ *(TOTAL PSS|TOTAL:|Java Heap:|Native Heap:)" | tr -s ' ' | tr '\n' ';'; }
totpss() { adb shell dumpsys meminfo $PKG 2>/dev/null | grep -m1 -E "TOTAL PSS:|^ *TOTAL " | grep -oE '[0-9]+' | head -1; }
now_ms() { date +%s%3N; }

# P1: cold start to first frame, 3 runs (am start -W TotalTime = launch to first frame drawn). Target < 3000 ms.
adb shell input keyevent 3; sleep 1
TT=""; for i in 1 2 3; do adb shell am force-stop $PKG; adb shell am force-stop com.google.android.documentsui; sleep 2
  W=$(adb shell am start -W -n $PKG/.MainActivity 2>&1); echo "$W" >> "$OUT/am-start-W.log"
  T=$(echo "$W" | grep -oE 'TotalTime: [0-9]+' | grep -oE '[0-9]+'); TT="$TT ${T:-0}"; sleep 6; done
# THE TREND IS PRINTED IN THE CELL, NOT REMEMBERED. A previous arm's number that lives in a chat message is not a
# baseline: the next arm has to be able to read it, or the row reports the same absolute figure with no history and the
# reader supplies the comparison from memory. r16_baseline.txt carries the last arm's own numbers, updated from its
# results.md when an arm lands; when it is absent the cell says so instead of inventing a comparison.
R16BASE="$(cd "$(dirname "$0")" && pwd)/r16_baseline.txt"
base_val() { [ -f "$R16BASE" ] && grep -m1 "^$1=" "$R16BASE" 2>/dev/null | cut -d= -f2 | tr -d ' \r'; }
BASEARM=$(base_val arm); BASECOLD=$(base_val cold_median_ms); BASEQO=$(base_val quickopen_ms)
trend() { # $1 this arm's value, $2 the previous arm's -> a percentage, or the reason there is none
  if [ -z "$1" ] || [ -z "$2" ]; then printf 'no previous arm recorded'; return; fi
  case "$1$2" in *[!0-9]*) printf 'no previous arm recorded'; return ;; esac
  [ "$2" -gt 0 ] || { printf 'no previous arm recorded'; return; }
  printf '%+d%% against the previous arm'"'"'s %s ms' "$(( ( $1 - $2 ) * 100 / $2 ))" "$2"
}
SORTED=$(echo $TT | tr ' ' '\n' | sort -n); MED=$(echo "$SORTED" | sed -n 2p)
echo "cold start TotalTime ms (3 runs):$TT, median $MED" >> "$OUT/results.md"
# THE THRESHOLD IS A TRIPWIRE, NOT A VERDICT ABOUT THE PRODUCT. The first arm this family ever ran measured 4162/6359/4934
# ms, a 1.53x spread on a shared runner, so the old < 3000 could never pass there: the fastest sample was 39% over it. A
# ceiling of 9000 ms is 1.42x the slowest honest sample of that arm, so it passes a bad-but-honest run and still fails a
# 2x regression, which is the only claim an absolute number on a shared emulator can support. The trend in the cell is the
# signal; the ceiling only catches gross change.
res R16a-COLD-MEDIAN "cold start to first frame, am start -W TotalTime median ${MED}ms over 3 runs ($TT ); tripwire < 9000 (a shared CI emulator cannot judge startup, the trend can: $(trend "$MED" "$BASECOLD"))" $([ -n "$MED" ] && [ "$MED" -gt 0 ] && [ "$MED" -lt 9000 ] && echo 1 || echo 0) "am-start-W.log: three TotalTime readings $TT, median ${MED:-unread} ms, tripwire 9000 ms, previous arm ${BASEARM:-none} at ${BASECOLD:-no value} ms ($(trend "$MED" "$BASECOLD"))"
# time until the editor status bar is readable after a cold start (first usable UI)
adb shell am force-stop $PKG; sleep 2; T0=$(now_ms); adb shell am start -n $PKG/.MainActivity >/dev/null
for i in $(seq 1 60); do texts boot >/dev/null; grep -qE 'Ln [0-9]+, Col' "$OUT/boot.xml" && break; done; T1=$(now_ms)
res R16a-COLD-STATUSBAR "cold start to a readable status bar (uiautomator polling adds ~1s per poll): $((T1-T0)) ms, target < 6000" $([ $((T1-T0)) -lt 6000 ] && echo 1 || echo 0) "polling includes dump latency"

# P2: generated 5000-file folder (50 dirs x 100 files), made on the device
adb shell 'D=/sdcard/Documents/kp5k; rm -rf $D; mkdir -p $D; i=0; while [ $i -lt 50 ]; do d=$D/dir$(printf %02d $i); mkdir -p $d; j=0; while [ $j -lt 100 ]; do echo "x = $i$j" > $d/f$(printf %02d $i)$(printf %02d $j).py; j=$((j+1)); done; i=$((i+1)); done; echo done' >> "$OUT/gen.log" 2>&1
CNT=$(adb shell 'find /sdcard/Documents/kp5k -type f | wc -l' | tr -d '\r '); echo "generated files: $CNT" >> "$OUT/results.md"
adb shell am force-stop com.google.android.documentsui; fresh clear; fresh
# THE PICKER'S OWN TAPS ARE NOT SCAN TIME. Run 48484315536 reported 22378 ms for "first rows", but that clock started
# before Ctrl+O: four tapt calls cost a whole dump plus a 1.5 s settle each, on top of the 5 s of fixed waits, so most of
# the number was the row's own instrumentation and the app's scan could not be read out of it at all. The clock now starts
# when the folder has been chosen, and the picker's cost is reported beside it as its own figure.
PK0=$(now_ms); cshift o; sleep 4; tapt k_a '^Documents$'; tapt k_b '^kp5k$'; tapt k_c 'USE THIS FOLDER|Use this folder'; tapt k_d '^ALLOW$|^Allow$'
PICK=$(( $(now_ms)-PK0 ))
# A ROW THAT CANNOT PROVE ITS SETUP LANDED JUDGES NOTHING. Rows only exist inside kp5k, so "no rows" is either a scan
# that shows nothing (the app's defect, a FAIL) or a picker that never returned to the app (nothing to judge, NO-SIGNAL),
# and the two must not read the same. The foreground package after the picker separates them.
if PKOKEV=$(fg_wait app.keyport.ide); then PKOK=1; else PKOK=0; fi
T0=$(now_ms); FIRST=0; TP=0; TDMP=0
for i in $(seq 1 40); do TP=$i; D0=$(now_ms); texts k_tree >/dev/null; TDMP=$(( $(now_ms)-D0 )); grep -qE 'dir[0-9][0-9]' "$OUT/k_tree.xml" && { FIRST=$(( $(now_ms)-T0 )); break; }; done
shot 400-5k-tree-first
N1=$(grep -o 'dir[0-9][0-9]' "$OUT/k_tree.xml" | sort -u | wc -l)
echo "picker taps cost ${PICK} ms; first tree rows ${FIRST} ms after the folder was chosen (${TP} dumps at ~${TDMP} ms each)" >> "$OUT/results.md"
# THE ROW ASSERTS THE THING IT IS NAMED FOR. It passed on "rows appeared, app alive", which no slow scan can fail: a
# folder that took a minute and one that took six seconds read exactly the same, so the row was a liveness check wearing a
# performance row's name. It now needs at least two distinct fixture rows (one node is not a published list), the list
# still there after the settle, and a ceiling on the picker-free time. 30000 ms is a hang and 5x-regression tripwire, not a
# phone expectation: a shared emulator cannot judge the product, so the trend carries that judgement and the ceiling only
# catches gross change. Monotonic growth is deliberately not asserted - a completed scan may legitimately re-render the
# visible window - because a false red is the same defect as a row that cannot go red.
r16_tree5000_ok() { # $1 first-rows ms (0 = never), $2 distinct dir rows at the first dump, $3 after the settle, $4 fixture count
  [ "${4:-0}" -ge 5000 ] || { echo 0; return; }
  [ "${1:-0}" -gt 0 ] || { echo 0; return; }
  [ "${1:-0}" -lt 30000 ] || { echo 0; return; }
  [ "${2:-0}" -ge 2 ] || { echo 0; return; }
  [ "${3:-0}" -ge 2 ] || { echo 0; return; }
  echo 1
}
sleep 8
texts k_tree2 >/dev/null; N2=$(grep -o 'dir[0-9][0-9]' "$OUT/k_tree2.xml" | sort -u | wc -l)
BTREE=$(base_val tree5000_picker_inclusive_ms)
if [ "$PKOK" != 1 ]; then
  resn R16a-TREE-5000 "5000-file folder: tree rows appear (partial scan publishing), first rows after ${FIRST} ms, app alive, generated $CNT" "the folder picker never returned to the app (${PKOKEV:-no foreground reading}), so the folder was never chosen and the tree was never asked to scan; picker taps cost ${PICK} ms, ${TP} dumps of the tree saw ${N1} dir rows"
else
  res R16a-TREE-5000 "5000-file folder: tree rows appear (partial scan publishing): first rows ${FIRST} ms after the folder was chosen (the picker's own ${PICK} ms is excluded and reported separately), ${N1} dir rows then ${N2} after 8 s, generated $CNT; tripwire < 30000 ms$([ -n "$BTREE" ] && printf '; the previous arm'"'"'s %s ms was measured from the picker'"'"'s start, so it is not the same measurement and carries no trend' "$BTREE")" "$(r16_tree5000_ok "$FIRST" "$N1" "$N2" "$CNT")" "400-5k-tree-first.png k_tree.xml k_tree2.xml: ${TP} dumps at ~${TDMP} ms each, first-rows clock started after the last picker tap, picker taps ${PICK} ms, dir rows ${N1} -> ${N2}, fixture ${CNT} files"
fi
res R16a-TREE-5000-CTL "the R16a-TREE-5000 verdict refuses a scan that showed nothing, one row, a list gone by the second dump, a slow first-rows and a short fixture" $([ "$(r16_tree5000_ok 6000 13 13 5000)" = 1 ] && [ "$(r16_tree5000_ok 0 0 0 5000)" = 0 ] && [ "$(r16_tree5000_ok 6000 1 1 5000)" = 0 ] && [ "$(r16_tree5000_ok 6000 13 0 5000)" = 0 ] && [ "$(r16_tree5000_ok 40000 13 13 5000)" = 0 ] && [ "$(r16_tree5000_ok 6000 13 13 4999)" = 0 ] && echo 1 || echo 0) "healthy arm -> 1; no rows ever -> 0; a single row -> 0; the list empty at the second dump -> 0; 40 s first-rows -> 0; fixture one file short of 5000 -> 0"
# quick open responds while / after the scan: type a late file name, expect the row, then Enter opens it
# THE ROW TIMES ITS OWN INSTRUMENT, BECAUSE ITS NUMBER IS MOSTLY INSTRUMENT. 5812 ms was never a query time: the row
# spends ~2.2 s before it can look at all (sleep 1 after Ctrl+P, 0.8 s after typing, adb overhead) and then a whole
# uiautomator dump plus a 0.5 s wait per poll. The old < 3000 ms target sat BELOW that floor, so the row was red by
# construction and no amount of app speed could clear it - the exact mirror of a row that cannot fail for being slow. The
# prefix and one dump are timed, the poll that saw the row is counted, and the cell carries the bracket the app's own
# answer falls in. One arm cannot pin anything tighter than one poll, so the ceiling is an 8000 ms hang tripwire and the
# trend against the previous arm is the signal.
Q0=$(now_ms); texts qod >/dev/null; QDMP=$(( $(now_ms)-Q0 ))
T0=$(now_ms); ctrl p; sleep 1; txt "f4999"; QPRE=$(( $(now_ms)-T0 )); HIT=0; QP=0
for i in $(seq 1 15); do QP=$i; texts qo >/dev/null; grep -q 'f4999.py' "$OUT/qo.xml" && { HIT=$(( $(now_ms)-T0 )); break; }; sleep 0.5; done
QPOLL=$(( QDMP + 500 )); QLO=$(( QPRE + (QP-1)*QPOLL )); QHI=$(( QPRE + QP*QPOLL )); [ "$HIT" -eq 0 ] && { QLO=0; QHI=0; }
r16_quickopen_ok() { # $1 ms to list the file (0 = never), $2 tab nodes carrying the file after Enter
  [ "${1:-0}" -gt 0 ] || { echo 0; return; }
  [ "${1:-0}" -lt 8000 ] || { echo 0; return; }
  [ "${2:-0}" -ge 1 ] || { echo 0; return; }
  echo 1
}
shot 401-5k-quickopen; key enter; sleep 3; texts qo2 >/dev/null; OPENED=$(grep -o 'f4999.py' "$OUT/qo2.xml" | wc -l)
# THE THRESHOLD HERE IS STILL THE OLD ONE ON PURPOSE. This query runs while the 5000-file scan is still publishing, so the
# number is scan-bound rather than query-bound, and the first arm's 5812 ms cannot be judged against 3000 without knowing
# what the scan itself cost. Until the ratio against R16a-TREE-5000's first-rows figure is measured, the row reports the
# reading and the trend and keeps failing on the number it has, rather than being given a ceiling that hides a regression.
res R16a-QUICKOPEN "quick open over 5000 files: f4999.py listed after ${HIT} ms (0 = never), Enter opens a tab (nodes $OPENED); of that, ${QPRE} ms is the row's own prefix (sleeps after Ctrl+P and after typing) and the poll that saw it was ${QP} of 15 at ~${QPOLL} ms, so the app's own answer sits in ${QLO}..${QHI} ms and the row cannot resolve finer than one poll; tripwire < 8000 ms, $(trend "$HIT" "$BASEQO")" "$(r16_quickopen_ok "$HIT" "$OPENED")" "401-5k-quickopen.png qo.xml qo2.xml: listed after ${HIT:-0} ms = prefix ${QPRE} ms + ${QP} polls (dump ${QDMP} ms + 0.5 s wait each), app-side bracket ${QLO}..${QHI} ms, tab nodes after Enter ${OPENED}, previous arm ${BASEARM:-none} at ${BASEQO:-no value} ms ($(trend "$HIT" "$BASEQO"))"
res R16a-QUICKOPEN-CTL "the R16a-QUICKOPEN verdict refuses a file that was never listed, a listing past the tripwire and an Enter that opened no tab" $([ "$(r16_quickopen_ok 2000 1)" = 1 ] && [ "$(r16_quickopen_ok 0 1)" = 0 ] && [ "$(r16_quickopen_ok 9000 1)" = 0 ] && [ "$(r16_quickopen_ok 2000 0)" = 0 ] && echo 1 || echo 0) "listed in 2000 ms with a tab -> 1; never listed -> 0; 9000 ms -> 0; listed but Enter opened no tab -> 0"
# ===== R16a-QUICKOPEN-1S: F03's one second, measured instead of assumed =====
# F03's second criterion is "Ctrl+P finds a file by fuzzy name in a 5000-file folder in under 1 s", and until this row no
# row asserted it: R16a-QUICKOPEN's bracket is one uiautomator dump wide (~1 s per poll) and its ceiling is an 8000 ms
# hang tripwire, so that row claims the measurement and not the threshold - a number no instrument of its own can reach.
# This row reads the app's own answer instead. The app logs the match pass it just ran, to the millisecond:
#   perf: quickopen mode=FILES q=<query> paths=<list the filter ran over> rows=<rows the palette got> ms=<elapsed>
# (MainActivity.updateMatches, debug builds only), so the number is the app's, and the verdict below compares it to the
# roadmap's 1000 ms and to nothing else. The scan must be finished before the query: the line carries paths=, and the row
# waits for the full fixture count, because a query over a half-published list measures the scan and not the search.
# WHAT A RUN MUST SHOW: a line for q=f4999 with paths=5000 and ms below 1000, the row on screen, and a tab after Enter.
# A build that carries no perf line writes NO-SIGNAL naming that, never a PASS and never a FAIL.
# IF THIS MEASURES 1000 ms OR MORE, THE ROADMAP'S NUMBER IS WRONG AND THE ROADMAP LINE CHANGES TO THE MEASURED ONE - the
# row is not widened to keep it green, and the correction is the same sentence as the measurement.
QP_SETTLE=0
for i in $(seq 1 30); do
  ctrl p; sleep 1
  QP_SETTLE=$(grep -o 'perf: quickopen mode=FILES q= paths=[0-9]*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1 | sed 's/.*paths=//')
  [ -n "$QP_SETTLE" ] && [ "$QP_SETTLE" -ge 5000 ] 2>/dev/null && break
  key esc; sleep 2
done
ctrl p; sleep 1; txt "f4999"; sleep 1
QPLINE=""
for i in $(seq 1 5); do
  QPLINE=$(grep -o 'perf: quickopen mode=FILES q=f4999 paths=[0-9]* rows=[0-9]* ms=[0-9]*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1)
  [ -n "$QPLINE" ] && break
  sleep 1
done
QP_MS=$(printf '%s' "$QPLINE" | sed -n 's/.*ms=\([0-9]*\)$/\1/p')
QP_ROWS=$(printf '%s' "$QPLINE" | sed -n 's/.*rows=\([0-9]*\).*/\1/p')
QP_PATHS=$(printf '%s' "$QPLINE" | sed -n 's/.*paths=\([0-9]*\).*/\1/p')
shot 404-5k-quickopen-1s; texts qo1s >/dev/null
QP_LISTED=$(grep -o 'f4999.py' "$OUT/qo1s.xml" | wc -l)
key enter; sleep 3; texts qo1s2 >/dev/null
QP_OPENED=$(grep -o 'f4999.py' "$OUT/qo1s2.xml" | wc -l)
BASEQO1S=$(base_val quickopen_app_ms)
r16_quickopen_1s_ok() { # $1 the app's own ms (empty = no line), $2 paths the filter ran over, $3 rows the palette got, $4 nodes carrying the file after Enter
  case "${1:-}" in ''|*[!0-9]*) echo 0; return ;; esac
  [ "$1" -lt 1000 ] || { echo 0; return; }
  [ "${2:-0}" -ge 5000 ] 2>/dev/null || { echo 0; return; }
  [ "${3:-0}" -ge 1 ] 2>/dev/null || { echo 0; return; }
  [ "${4:-0}" -ge 1 ] 2>/dev/null || { echo 0; return; }
  echo 1
}
if [ -z "$QPLINE" ]; then
  resn R16a-QUICKOPEN-1S "the app's own quick-open time over the 5000-file list is under 1000 ms" \
    "no 'perf: quickopen' line for q=f4999 appeared in logcat-full.txt in 5 s after the query was typed, so this build does not carry the debug perf log (perfLog is FLAG_DEBUGGABLE only) and the app's own number was not on the device to read; the query itself did list the file ($QP_LISTED node(s) in qo1s.xml, $QP_OPENED after Enter), and the palette had reported paths=${QP_SETTLE:-unknown} before the query"
else
  res R16a-QUICKOPEN-1S "the app's own quick-open time over the 5000-file list is ${QP_MS:-unread} ms against the roadmap's 1000 ms: the match pass ran over ${QP_PATHS:-?} paths and the palette got ${QP_ROWS:-?} row(s), f4999.py was on the screen ($QP_LISTED node) and Enter opened it ($QP_OPENED node); the scan was settled at ${QP_SETTLE:-?} paths before the query, and no earlier arm carries this number ($(trend "$QP_MS" "$BASEQO1S"))" \
    "$(r16_quickopen_1s_ok "$QP_MS" "$QP_PATHS" "$QP_ROWS" "$QP_OPENED")" \
    "logcat-full.txt: '$QPLINE'; qo1s.xml qo1s2.xml 404-5k-quickopen-1s.png; app-side ms read from the app's own perf line, the external bracket is R16a-QUICKOPEN's and cannot resolve below one dump"
fi
res R16a-QUICKOPEN-1S-CTL "the R16a-QUICKOPEN-1S verdict refuses a run at the threshold, a list short of the fixture, a palette that listed nothing, an Enter that opened no tab, and a missing perf line" $([ "$(r16_quickopen_1s_ok 5 5000 1 1)" = 1 ] && [ "$(r16_quickopen_1s_ok 1000 5000 1 1)" = 0 ] && [ "$(r16_quickopen_1s_ok 999 4999 1 1)" = 0 ] && [ "$(r16_quickopen_1s_ok 12 5000 0 1)" = 0 ] && [ "$(r16_quickopen_1s_ok 12 5000 1 0)" = 0 ] && [ "$(r16_quickopen_1s_ok "" 5000 1 1)" = 0 ] && echo 1 || echo 0) "5 ms over 5000 paths with a row and a tab -> 1; exactly 1000 ms -> 0 (the criterion is under a second, not at it); 999 ms over 4999 paths -> 0; a palette that listed nothing -> 0; no tab after Enter -> 0; no perf line -> 0"

# quick open for a name with several hits, keep the UI responsive: type then clear
ctrl p; sleep 1; txt "f20"; sleep 2; shot 402-5k-quickopen-many; key esc; sleep 1
resm R16a-QUICKOPEN-100 "quick open with 100 matches (f20xx) does not hang or crash (screenshot 402 shows a list)" 1 "402-5k-quickopen-many.png (judge the list)"
# THE TREE-SCROLL VERDICT IS A FUNCTION SO ITS CONTROL CAN FEED IT. 1 = the rows moved, 0 = neither leg moved them,
# 2 = there was no before list, or the drag left it alone and the key leg could not run.
r16_tree_scroll_ok() { # $1 rows before, $2 after the drag, $3 after the keys
  [ -n "$1" ] && [ -n "$2" ] || { echo 2; return; }
  [ "$1" != "$2" ] && { echo 1; return; }
  [ -n "$3" ] || { echo 2; return; }
  [ "$1" != "$3" ] && { echo 1; return; }
  echo 0
}
# tree scroll: open the tree, swipe down twice, rows must change and the app stay alive
ctrl b; sleep 1; texts tr0 >/dev/null; A=$(grep -o 'dir[0-9][0-9]' "$OUT/tr0.xml" | sort -u | tr '\n' ' ')
G0=$(sha)
# THE GESTURE IS AIMED AT THE TREE'S OWN BOUNDS, NOT AT A GUESSED COORDINATE. It was a fixed 200,1500 -> 200,400, and
# run 48484315536 left the screen byte-identical across six of them (b30324013212, dir00..dir12 before and after): with a
# swipe that may never have landed on the tree, the row could not tell a tree that does not scroll from a gesture that
# went somewhere else. The folder rows' own bounds are in the dump, so the drag now runs from the bottom visible row to
# the top one and starts inside the list by construction.
TBP=$(python3 - "$OUT/tr0.xml" <<'PYX'
import re, sys
try: x = open(sys.argv[1], errors="ignore").read()
except OSError: print(""); raise SystemExit(0)
n = [(int(a), int(b), int(c), int(d)) for a, b, c, d in
     re.findall(r'text="dir[0-9][0-9]"[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', x)]
if len(n) < 2: print(""); raise SystemExit(0)
xc = (n[0][0] + n[0][2]) // 2
top = min(v[1] for v in n); bot = max(v[3] for v in n)
print("%d %d %d %d %d %d" % (xc, bot - 20, xc, top + 20, xc, (n[0][1] + n[0][3]) // 2))
PYX
)
TX1=""; TY1=""; TX2=""; TY2=""; TX3=""; TY3=""
if [ -n "$TBP" ]; then read TX1 TY1 TX2 TY2 TX3 TY3 <<< "$TBP"; fi
if [ -n "$TX1" ]; then for i in 1 2 3 4 5 6; do adb shell input swipe "$TX1" "$TY1" "$TX2" "$TY2" 250; sleep 0.4; done; fi
sleep 1; texts tr1 >/dev/null; B=$(grep -o 'dir[0-9][0-9]' "$OUT/tr1.xml" | sort -u | tr '\n' ' '); G1=$(sha); shot 403-5k-tree-scrolled
# THE KEYBOARD IS THE SECOND LEG, AND FOR THIS APP IT IS THE NATIVE ONE. Tapping a folder row focuses the tree
# (MainActivity.kt:1796), and a keyboard-first IDE has to reach the rows below the fold with the keys that are its whole
# point. So a drag that changed nothing is not a verdict yet: the keys get their own attempt, and the row says which leg
# moved the list rather than assuming the gesture was the only way in.
C=""
if [ -n "$A" ] && [ "$A" = "$B" ] && [ -n "$TX1" ]; then
  adb shell input tap "$TX3" "$TY3"; sleep 1
  for i in $(seq 1 25); do adb shell input keyevent 20; sleep 0.15; done; sleep 1
  texts tr2 >/dev/null; C=$(grep -o 'dir[0-9][0-9]' "$OUT/tr2.xml" | sort -u | tr '\n' ' '); shot 403b-5k-tree-keys
fi
TSV=$(r16_tree_scroll_ok "$A" "$B" "$C")
if [ "$TSV" = 2 ]; then
  resn R16a-TREE-SCROLL "tree scrolls: the visible folder rows change" "there was no list to scroll or no way to aim at it (folder rows before '${A:-none}', after the drag '${B:-none}', after the keys '${C:-none}'; the drag is aimed from the bottom visible row to the top one, so an empty reading means the dump carried fewer than two dirNN nodes)"
elif [ "$TSV" = 0 ]; then
  res R16a-TREE-SCROLL "tree scrolls: the visible folder rows change (before: $A / after: $B)" 0 "the same folder rows before and after both legs: six drags inside the tree's own bounds ($G0 -> $G1) and 25 Down keys with the tree focused both left '$A' unchanged (tr0.xml tr1.xml tr2.xml 403-5k-tree-scrolled.png 403b-5k-tree-keys.png)"
else
  if [ "$A" != "$B" ]; then TMOVED="the drag inside the tree's own bounds moved them: '$A' -> '$B' (screen $G0 -> $G1)"; else TMOVED="the drag left them at '$A' (screen $G0 -> $G1, unchanged), and 25 Down keys with the tree focused moved them to '$C'"; fi
  res R16a-TREE-SCROLL "tree scrolls: the visible folder rows change" 1 "$TMOVED (tr0.xml tr1.xml$([ -n "$C" ] && printf ' tr2.xml') 403-5k-tree-scrolled.png$([ -n "$C" ] && printf ' 403b-5k-tree-keys.png'))"
fi
res R16a-TREE-SCROLL-CTL "the R16a-TREE-SCROLL verdict refuses a list neither leg moved and reports nothing to compare without a before list" $([ "$(r16_tree_scroll_ok 'dir00 dir01 ' 'dir00 dir01 ' 'dir00 dir01 ')" = 0 ] && [ "$(r16_tree_scroll_ok 'dir00 dir01 ' 'dir10 dir11 ' '')" = 1 ] && [ "$(r16_tree_scroll_ok 'dir00 dir01 ' 'dir00 dir01 ' 'dir20 dir21 ')" = 1 ] && [ "$(r16_tree_scroll_ok '' 'dir00 ' '')" = 2 ] && [ "$(r16_tree_scroll_ok 'dir00 ' 'dir00 ' '')" = 2 ] && echo 1 || echo 0) "unmoved by both legs -> 0; moved by the drag -> 1; unmoved by the drag and moved by the keys -> 1; no before list -> 2; unmoved with no key leg -> 2"
ctrl b; sleep 1

# P3: theme switch with lazy themes (Ctrl+Alt+T cycles; there is no Ctrl+K Ctrl+T binding in the keymap, the cycle command is View: Cycle Color Theme)
# THE COLOUR THE EDITOR BAND IS MOSTLY MADE OF, FRAME BY FRAME. A whole-screen hash changes when a caret blinks or the
# clock ticks, so a count of distinct hashes is not a count of themes; the editor's background is what a theme switch
# changes and what a blink leaves alone. Both readings are recorded, the colour is the one that answers the claim.
BC="$(cd "$(dirname "$0")" && pwd)/band_colors.py"
DOM() { python3 "$BC" "$OUT/$1.png" --dominant 0 600 1080 800 2>/dev/null | tail -1; }
sleep 1; ctrl n; sleep 1; txt "def f(): return 1"; sleep 1; H0=$(sha); shot 410-theme0
HS="$H0"; DS="$(DOM 410-theme0)"; for i in 1 2 3 4 5; do calt t; sleep 2; HS="$HS $(sha)"; shot 41$i-theme$i; DS="$DS $(DOM 41$i-theme$i)"; done
UNIQ=$(echo $HS | tr ' ' '\n' | sort -u | wc -l)
DREAD=$(printf '%s\n' $DS | grep -c .); DVAL=$(printf '%s\n' $DS | grep . | sort -u | wc -l)
if [ "$DREAD" -lt 6 ]; then
  resn R16a-THEME-CYCLE "theme cycle x5 (Ctrl+Alt+T) with lazy themes: the editor background takes >= 3 distinct colours of 6 frames" "only $DREAD of 6 frames gave a readable band colour ('$DS'), so this row cannot say the palette changed"
else
  res R16a-THEME-CYCLE "theme cycle x5 (Ctrl+Alt+T) with lazy themes: the editor background takes >= 3 distinct colours of 6 frames" $([ "$DVAL" -ge 3 ] && echo 1 || echo 0) "the editor band's dominant colour across 410-theme0 and 411..415-theme1..5: $DS - $DVAL distinct of 6, needs >= 3; whole-screen hashes $UNIQ distinct of 6 as the second reading (410..415 png)"
fi
adb shell am force-stop $PKG; sleep 1; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 8; shot 416-theme-after-restart; S=$(ST)
# THE THEME THAT WAS ON SCREEN BEFORE THE RESTART IS THE ONE AFTER IT. This row used to pass on any non-empty status
# line, which says the editor drew something, not which theme it drew.
DL=$(DOM 415-theme5); [ -n "$DL" ] || DL=$(printf '%s\n' $DS | grep . | tail -1); DR=$(DOM 416-theme-after-restart)
if [ -z "$DL" ] || [ -z "$DR" ]; then
  resn R16a-THEME-SURVIVE "the theme on screen before the restart is the one after it" "no band colour to compare (before the restart '${DL:-none}', after '${DR:-none}'), so this row cannot say the theme survived"
elif [ "$DR" != "$DL" ]; then
  res R16a-THEME-SURVIVE "the theme on screen before the restart is the one after it" 0 "the editor band after the restart is $DR and the theme on screen before it was $DL (415-theme5.png vs 416-theme-after-restart.png), so the app came back on a different theme"
elif [ -z "$S" ]; then
  res R16a-THEME-SURVIVE "the theme on screen before the restart is the one after it" 0 "the band colour matches ($DR) but no editor status line came back, so the editor did not render after the restart (416-theme-after-restart.png)"
else
  res R16a-THEME-SURVIVE "the theme on screen before the restart is the one after it" 1 "the editor band is $DR after the restart, the same colour 415-theme5.png had before it; status '$S' (416-theme-after-restart.png)"
fi

# P4: soak (SOAK minutes, default 30): activity every ~45 s, meminfo start vs end, logcat ANR/crash watch, pid must not change
PID0=$(adb shell pidof $PKG | tr -d '\r'); M0=$(meminfo); P0=$(totpss); echo "soak start pid $PID0 meminfo $M0" >> "$OUT/results.md"
END=$(( $(date +%s) + SOAK*60 )); n=0
while [ $(date +%s) -lt $END ]; do n=$((n+1))
  ctrl n; sleep 1; txt "soak $n"; sleep 1; ctrl p; sleep 1; txt "f1"; sleep 1; key esc; sleep 1; calt t; sleep 1; ctrl w; ctrl w; sleep 1
  [ $((n % 5)) = 0 ] && { echo "soak t=$n totpss=$(totpss)" >> "$OUT/soak-mem.log"; shot soak-$n; }
  alive || break; sleep 25; done
PID1=$(adb shell pidof $PKG | tr -d '\r'); M1=$(meminfo); P1=$(totpss); echo "soak end pid $PID1 meminfo $M1" >> "$OUT/results.md"
GROW=$(( ${P1:-0} - ${P0:-0} ))
# THE CELL CARRIES THE READING, NOT A POINTER TO IT. "soak-mem.log, results.md meminfo lines" told a reader where to look
# and nothing about what was measured, which is the same defect as a row that names no subject: a PASS nobody can check.
res R16a-SOAK "soak ${SOAK} min, $n loops: same process (pid $PID0 -> $PID1), no ANR/crash, PSS $P0 -> $P1 KB (growth $GROW KB; fail if > 150000)" $([ -n "$PID0" ] && [ "$PID0" = "$PID1" ] && [ "$GROW" -lt 150000 ] && echo 1 || echo 0) "PSS ${P0:-unread} KB -> ${P1:-unread} KB, growth ${GROW:-unread} KB over $n loops in ${SOAK} min, pid $PID0 -> $PID1 (meminfo read before and after; soak-mem.log samples every 5th loop, soak-N.png at the same points)"
adb logcat -d -s KeyPort AndroidRuntime:E > "$OUT/logcat-keyport.txt"
kill $LCPID 2>/dev/null
cat "$OUT/results.md"
# No exit on a FAIL row: a script that fails its own job here cannot serve a mutation leg, where a FAIL row is
# the expected outcome, and the assert (control_assert.py) is the only judge of whether a red was the right red.
exit 0
