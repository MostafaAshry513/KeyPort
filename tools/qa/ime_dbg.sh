#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort completion-popup contrast frames: one popup frame per theme (selected + unselected rows) for QA
# to judge the selected-row contrast (kp-popup-contrast). Usage: popup_themes.sh app-debug.apk outdir
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_list_bounds()/picker_labels(): the tree's own list bounds, not a fixed swipe
. "$(dirname "$0")/lib/tree_pick.inc.sh"   # tree_pick(): tap a file in the tree, scrolling its own list until the node is on screen
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
# THE COLD START IS THE LIBRARY'S NOW (kp-197). Canonical shape: one-second clear pause, storage_grant, thirty dumps with
# the ANR dialog dismissed through tapt 'Wait|Close app|OK', a one-second settle. The library adds the 'Welcome' panel as a
# readiness signal and bounds the wait by the clock, returning 1 when the editor never arrived so the rows after it read
# NO-SIGNAL instead of a verdict about a screen that never appeared. Runtimes either side of this commit are not
# comparable; no row's verdict should differ.
. "$(dirname "$0")/lib/storage.inc.sh"   # the one copy of the all-files grant: put, read back
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
# THE RULE HAS TO EXIST IN THIS FILE TOO. This script writes its own rows and never sourced the file that
# defines row_evidence_missing, so the gate in its writers below would be a command not found rather than a
# refusal. row_evidence.inc.sh defines no writer and no flatten, so nothing it brings can shadow this file.
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing(): the names in a cell this run did not write
declare -F row_evidence_missing >/dev/null || { echo "FATAL: row_evidence_missing is not defined, so a lib was not sourced" >&2; exit 3; }
ctrl(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
calt(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $ALT "$k"; sleep 1; }
alt(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $ALT "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keyevent "$k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }   # single-quoted for the device shell: ( ) & ; < > are literal
line()  { txt "$1"; key enter; }                                  # type and submit
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
tree_open() { texts tq >/dev/null 2>&1; grep -q -E 'text="(kpproj|No folder|Ctrl+Shift+O to open a folder)[^"]*"' "$OUT/tq.xml"; }
# v5: on phone widths a file opened from the tree closes the floating tree by itself, so Ctrl+B is a plain
# toggle and pressing it blindly inverts the state. Press it only when the tree is not in the wanted state.
want_open()  { tree_open || { ctrl b; sleep 1; }; return 0; }
want_close() { tree_open && { ctrl b; sleep 1; }; return 0; }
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
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$4"
  if ! row_evidence_missing "$4"; then
    why="$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  echo "| $1 | $2 | $r | $why |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resm() { # id feature ok evidence : NOT an assertion. Needs a human/screenshot judgement; only fails on crash/death. Never counts as Verified.
  local r=MANUAL; if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$4"
  if ! row_evidence_missing "$4"; then
    why="$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  echo "| $1 | $2 | $r | $why |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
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
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 20; for i in 1 2 3; do tapt anr0 'Wait|Close app|OK' || break; done; adb shell input keyevent 3; sleep 2

# helpers
goto()    { ctrl g; txt "$1"; key enter; sleep 1; }
LN()      { texts "st$RANDOM" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1 | sed -E 's/Ln ([0-9]+),.*/\1/'; }
foldk()   { adb shell input keycombination $CTRL $SHIFT 71; sleep 1; }
unfoldall() { cshift p; sleep 1; txt "Fold: Unfold All"; sleep 1; key enter; sleep 1; }
palcmd()  { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 1; }
wrapk()   { adb shell input keycombination $ALT 54; sleep 1.5; }        # Alt+Z
printf 'import os\n\nclass A:\n    def one(self):\n        item = 1\n        b = 2\n        return item + b\n\n    def two(self):\n        item = 3\n        return item\n\ndef tail():\n    return item\n' > /tmp/sp.py
for i in $(seq 1 16); do echo "# filler $i" >> /tmp/sp.py; done
python3 -c "print('# long line ' + 'word%03d ' % 0 + ' '.join('word%03d' % i for i in range(1, 40)))" >> /tmp/sp.py
python3 -c "print(' '.join(['\u0645\u0631\u062d\u0628\u0627 \u0628\u0643\u0645 \u0641\u064a \u0643\u064a\u0628\u0648\u0631\u062a']*14))" >> /tmp/sp.py
adb shell mkdir -p /sdcard/Documents/kpproj; adb push /tmp/sp.py /sdcard/Documents/kpproj/sp.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/sp.py >/dev/null 2>&1
adb shell am force-stop com.google.android.documentsui; fresh clear; fresh
for try in 1 2 3; do
  cshift o; sleep 12; for k in 1 2 3; do tapt anrw '^Wait$' || break; sleep 4; done; tapt a '^Documents$'; sleep 2; tapt b '^kpproj$'; sleep 2; tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 5
  texts openchk >/dev/null 2>&1; grep -q 'package="app.keyport.ide"' "$OUT/openchk.xml" && grep -q 'kpproj' "$OUT/openchk.xml" && break
done
# ime_dbg: QA evidence rows for the post-Settings completion veto (build with compdbg instrumentation)
# One "A." keystroke in a healthy IME-up session, after an IME hide/show toggle, and after a Settings visit.
# compdbg MARK lines segment logcat-full.txt; judge with the dbg-*.png frames.
mark() { adb shell log -p i -t KeyPort "compdbg: MARK $1"; }
type_adot() { adb shell input keycombination $CTRL 123; sleep 1; key enter; adb shell input keycombination $SHIFT 29; sleep 0.6; adb shell input keyevent 56; }  # capital A (Shift+A): sp.py defines class A; lowercase a is undefined and jedi returns zero items (QA)

# THE FILE IS FOUND BY SCROLLING (lib/tree_pick.inc.sh), NOT BY HOPING sp.py IS ABOVE THE FOLD: on 2026-12-25 the
# tree's dump stopped before the file while it was on the device the whole time. Every row below types into the editor
# and reads a popup, so a missed tap would have written three FAILs about a blank document - res() has no third state,
# which is why the path is resm() here, the emitter this file already defines for a row that is not an assertion.
IMEWHY=""; tree_pick sp.py 8 || IMEWHY="the tree tap never reached sp.py: $TREE_WHY, so no document was open and no key was typed"
sleep 4
if [ -z "$IMEWHY" ]; then

mark HEALTHY-IMEUP
adb shell input tap 400 600; sleep 2; IME0=$(adb shell dumpsys input_method | grep -q 'mInputShown=true' && echo yes || echo no)
type_adot; sleep 4; shot dbg-imeup; S1=$(status ds1)
res DBG-IMEUP "no Settings: fresh start, tap -> IME up ($IME0, expect yes), A. typed -> popup? (status '$S1'; judge dbg-imeup.png + compdbg logcat between MARK HEALTHY-IMEUP and MARK HEALTHY-TOGGLE)" 2 "see dbg-imeup.png"

mark HEALTHY-TOGGLE
key back; sleep 1.5; adb shell input tap 400 600; sleep 2; IME1=$(adb shell dumpsys input_method | grep -q 'mInputShown=true' && echo yes || echo no)
type_adot; sleep 4; shot dbg-toggle; S2=$(status ds2)
res DBG-TOGGLE "no Settings: BACK hides IME, tap shows it again ($IME1, expect yes), A. typed -> popup? (status '$S2'; judge dbg-toggle.png + compdbg logcat between MARK HEALTHY-TOGGLE and MARK POST-SETTINGS)" 2 "see dbg-toggle.png"

mark POST-SETTINGS
palcmd "Settings: Open Settings"; sleep 3; adb shell input keyevent 111; sleep 3
type_adot; sleep 4; shot dbg-settings; S3=$(status ds3)
res DBG-POST-SETTINGS "Settings -> Esc -> A. typed -> popup? (status '$S3'; judge dbg-settings.png + compdbg logcat between MARK POST-SETTINGS and MARK END - expected fail on this instrumented build)" 2 "see dbg-settings.png"
else
  resm DBG-IMEUP "no Settings: fresh start, tap -> IME up, A. typed -> popup?" 0 "not measured: $IMEWHY"
  resm DBG-TOGGLE "no Settings: BACK hides IME, tap shows it again, A. typed -> popup?" 0 "not measured: $IMEWHY"
  resm DBG-POST-SETTINGS "Settings -> Esc -> A. typed -> popup?" 0 "not measured: $IMEWHY"
fi

mark END
kill $LCPID 2>/dev/null; cat "$OUT/results.md"
