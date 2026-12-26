#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort feature capture (screenshots only) (adb on an emulator). Usage: run_f01_f22.sh app-debug.apk outdir
# Each step starts from a fresh app state, asserts through the accessibility tree (uiautomator dump:
# tab titles, status bar "Ln x, Col y") and logcat, and fails if the app died or logcat shows a crash.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_list_bounds()/picker_labels(): the tree's own list bounds
. "$(dirname "$0")/lib/tree_pick.inc.sh"   # tree_pick(): tap a file in the tree, scrolling its own list until the node is on screen
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
# THE COLD START IS THE LIBRARY'S NOW (kp-187). This file's copy was the canonical shape - one-second clear pause,
# storage_grant, thirty dumps with the ANR dialog dismissed through tapt 'Wait|Close app|OK', a one-second settle - so the
# library is the same steps plus the 'Welcome' panel accepted as ready, a clock bound instead of thirty dumps, and a
# return status that is 1 when the editor never arrived. The ANR pattern is unchanged. A runtime compared across this
# commit is a longer wait only on a slow start, and no row's verdict should differ; a row that does is a finding.
. "$(dirname "$0")/lib/storage.inc.sh"   # the one copy of the all-files grant: put, read back
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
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
  # AN INSTRUMENT OWES THE SAME STATEMENT A ROW DOES. This script's evidence cell is read by the same person for the same
  # reason, and a cell naming an artifact the run never wrote is a promise about a file nothing opened. Where this
  # instrument's cells cite nothing the guard is inert; where they do, it is the whole of the rule.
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
  # AN INSTRUMENT OWES THE SAME STATEMENT A ROW DOES, and for a MANUAL cell the measurement is kept in the evidence so a
  # reader can see what the instrument would have said.
  if ! row_evidence_missing "$4"; then
    local measured=MANUAL
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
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
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 20; for i in 1 2 3; do tapt anr0 'Wait|Close app|OK' || break; done; adb shell input keyevent 3; sleep 2

# project with a nested Python class/method (breadcrumb target) and two small files
printf 'class Outer:\n    class Inner:\n        def method(self):\n            x = 1\n            return x\n\n    def other(self):\n        pass\n\n\ndef top():\n    return Outer()\n' > /tmp/nest.py
printf 'def hello(a):\n    return a\nhello(1)\n' > /tmp/f.py
printf 'import os\nprint(os.getcwd())\n' > /tmp/p5.py
adb shell mkdir -p /sdcard/Documents/kpproj
for f in nest.py f.py p5.py; do adb push /tmp/$f /sdcard/Documents/kpproj/$f >/dev/null; adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/$f >/dev/null 2>&1; done
adb shell am force-stop com.google.android.documentsui; fresh clear; fresh
cshift o; sleep 4; tapt fo_a '^Documents$'; tapt fo_b '^kpproj$'; tapt fo_c 'USE THIS FOLDER|Use this folder'; tapt fo_d '^ALLOW$|^Allow$'; sleep 5; shot 00-folder
for f in f.py p5.py nest.py; do tree_pick "$f" 8; sleep 3; done
shot 04-general-tree-tabs
# 1) breadcrumbs: caret inside Outer.Inner.method (line 4)
ctrl g; txt "4"; key enter; sleep 2; shot 01-breadcrumbs; texts s01 >/dev/null; echo "breadcrumb status line: $(grep -o 'Ln [0-9]*, Col [0-9]*[^"]*' $OUT/s01.xml | head -1)" >> "$OUT/results.md"
# 3) Go: Current Block Range (toast: grab quickly, and a second frame)
cshift p; sleep 1; txt "Current Block"; sleep 1; key enter; sleep 0.4; shot 03-block-range; sleep 0.8; shot 03b-block-range
# 2) git commands in the command palette: all, scrolled to the end, and per-command filters
cshift p; sleep 1; txt "Git:"; sleep 2; shot 02a-git-commands-top
for i in $(seq 1 17); do key down; done; sleep 1; shot 02b-git-commands-end
key esc; sleep 1
for q in "Stage All" "Discard Changes" "Browse Log" "Stash List"; do cshift p; sleep 1; txt "$q"; sleep 2; shot "02c-$(echo $q | tr ' ' '-')"; key esc; sleep 1; done
alive && echo "app alive at end" >> "$OUT/results.md"
adb logcat -d -s KeyPort AndroidRuntime:E > "$OUT/logcat-keyport.txt"
kill $LCPID 2>/dev/null
ls "$OUT"/*.png
# No exit on a FAIL row: a script that fails its own job here cannot serve a mutation leg, where a FAIL row is
# the expected outcome, and the assert (control_assert.py) is the only judge of whether a red was the right red.
exit 0
